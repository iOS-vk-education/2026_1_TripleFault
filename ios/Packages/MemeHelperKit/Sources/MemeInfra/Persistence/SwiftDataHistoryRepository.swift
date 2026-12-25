import Foundation
import MemeCore
import SwiftData

@Model
final class HistoryRecord {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var kindRawValue: String
    var languageCode: String
    var normalizedKey: String
    var fingerprintData: Data?
    @Attribute(.externalStorage) var thumbnailJPEG: Data?
    var explanationData: Data
    var isFavorite: Bool
    var isDisputed: Bool

    init(
        id: UUID,
        createdAt: Date,
        kindRawValue: String,
        languageCode: String,
        normalizedKey: String,
        fingerprintData: Data?,
        thumbnailJPEG: Data?,
        explanationData: Data,
        isFavorite: Bool,
        isDisputed: Bool
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kindRawValue = kindRawValue
        self.languageCode = languageCode
        self.normalizedKey = normalizedKey
        self.fingerprintData = fingerprintData
        self.thumbnailJPEG = thumbnailJPEG
        self.explanationData = explanationData
        self.isFavorite = isFavorite
        self.isDisputed = isDisputed
    }
}

@ModelActor
public actor SwiftDataHistoryRepository: HistoryRepository {
    private var fingerprintThreshold: Float = 0.5
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(modelContainer: ModelContainer, fingerprintThreshold: Float = 0.5) {
        let modelContext = ModelContext(modelContainer)
        modelExecutor = DefaultSerialModelExecutor(modelContext: modelContext)
        self.modelContainer = modelContainer
        self.fingerprintThreshold = fingerprintThreshold
    }

    public init(fingerprintThreshold: Float = 0.5) throws {
        let schema = Schema([HistoryRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        self.init(modelContainer: container, fingerprintThreshold: fingerprintThreshold)
    }

    // MARK: - HistoryRepository

    public func save(_ entry: HistoryEntry) async throws {
        let entryId = entry.id
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate { $0.id == entryId }
        )

        let explanationData = try encoder.encode(StoredExplanation(from: entry.explanation))
        let fingerprintData = try encodeFingerprint(entry.fingerprint)

        if let existing = try modelContext.fetch(descriptor).first {
            existing.createdAt = entry.createdAt
            existing.kindRawValue = entry.kind.rawValue
            existing.languageCode = entry.language.code
            existing.normalizedKey = entry.normalizedKey
            existing.fingerprintData = fingerprintData
            existing.thumbnailJPEG = entry.thumbnailJPEG
            existing.explanationData = explanationData
            // Повторное открытие локальной карточки не меняет отметки пользователя.
        } else {
            let record = HistoryRecord(
                id: entry.id,
                createdAt: entry.createdAt,
                kindRawValue: entry.kind.rawValue,
                languageCode: entry.language.code,
                normalizedKey: entry.normalizedKey,
                fingerprintData: fingerprintData,
                thumbnailJPEG: entry.thumbnailJPEG,
                explanationData: explanationData,
                isFavorite: entry.isFavorite,
                isDisputed: entry.isDisputed
            )
            modelContext.insert(record)
        }

        try modelContext.save()
    }

    public func entry(id: UUID) async throws -> HistoryEntry? {
        let query = FetchDescriptor<HistoryRecord>(predicate: #Predicate { $0.id == id })
        guard let record = try modelContext.fetch(query).first else { return nil }
        return try toDomain(record: record)
    }

    public func entries() async throws -> [HistoryEntry] {
        let descriptor = FetchDescriptor<HistoryRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let records = try modelContext.fetch(descriptor)
        return try records.map { try toDomain(record: $0) }
    }

    public func find(normalizedKey: String, language: Language) async throws -> HistoryEntry? {
        guard !normalizedKey.isEmpty else { return nil }
        let code = language.code

        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate {
                $0.normalizedKey == normalizedKey && $0.languageCode == code
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try toDomain(record: record)
    }

    public func find(fingerprint: Fingerprint, language: Language) async throws -> HistoryEntry? {
        let code = language.code
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate {
                $0.languageCode == code && $0.fingerprintData != nil
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        let records = try modelContext.fetch(descriptor)
        let threshold = fingerprintThreshold
        var best: (record: HistoryRecord, distance: Float)?

        for record in records {
            guard let data = record.fingerprintData else { continue }
            let stored = try decoder.decode(StoredFingerprint.self, from: data).toDomain()
            guard let distance = stored.distance(to: fingerprint), distance <= threshold else { continue }
            if distance < (best?.distance ?? .infinity) {
                best = (record, distance)
            }
        }

        guard let bestRecord = best?.record else { return nil }
        return try toDomain(record: bestRecord)
    }

    public func delete(id: UUID) async throws {
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate { $0.id == id }
        )
        if let record = try modelContext.fetch(descriptor).first {
            modelContext.delete(record)
            try modelContext.save()
        }
    }

    public func setFavorite(id: UUID, _ value: Bool) async throws {
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate { $0.id == id }
        )
        guard let record = try modelContext.fetch(descriptor).first else { return }
        record.isFavorite = value
        try modelContext.save()
    }

    public func markDisputed(id: UUID) async throws {
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate { $0.id == id }
        )
        guard let record = try modelContext.fetch(descriptor).first else { return }
        record.isDisputed = true
        try modelContext.save()
    }

    // MARK: - Mapping

    private func encodeFingerprint(_ fingerprint: Fingerprint?) throws -> Data? {
        guard let fingerprint, !fingerprint.vector.isEmpty else { return nil }
        return try encoder.encode(StoredFingerprint(from: fingerprint))
    }

    private func toDomain(record: HistoryRecord) throws -> HistoryEntry {
        let kind = EntryKind(rawValue: record.kindRawValue) ?? .phrase
        let language = Language(record.languageCode)
        let explanation = try decoder
            .decode(StoredExplanation.self, from: record.explanationData)
            .toDomain()
        let fingerprint = try record.fingerprintData.map {
            try decoder.decode(StoredFingerprint.self, from: $0).toDomain()
        }

        return HistoryEntry(
            createdAt: record.createdAt,
            kind: kind,
            language: language,
            normalizedKey: record.normalizedKey,
            fingerprint: fingerprint,
            thumbnailJPEG: record.thumbnailJPEG,
            explanation: explanation,
            isFavorite: record.isFavorite,
            isDisputed: record.isDisputed
        )
    }
}

// MARK: - Codable DTOs

private struct StoredExplanation: Codable {
    let id: UUID
    let title: String
    let meaning: String
    let joke: String
    let usage: String
    let originText: String?
    let originSourceURL: String?
    let originSourceTitle: String?
    let replies: [String]
    let provenanceRawValue: String

    init(from explanation: Explanation) {
        id = explanation.id
        title = explanation.title
        meaning = explanation.meaning
        joke = explanation.joke
        usage = explanation.usage
        originText = explanation.origin.text
        originSourceURL = explanation.origin.source?.url.absoluteString
        originSourceTitle = explanation.origin.source?.title
        replies = explanation.replies
        provenanceRawValue = explanation.provenance.rawValue
    }

    func toDomain() -> Explanation {
        let sourceLink: SourceLink? = if let urlString = originSourceURL {
            SourceLink(urlString: urlString, title: originSourceTitle)
        } else {
            nil
        }
        let origin = Origin(text: originText, source: sourceLink)
        let provenance = Provenance(rawValue: provenanceRawValue) ?? .history

        return Explanation(
            id: id,
            title: title,
            meaning: meaning,
            joke: joke,
            usage: usage,
            origin: origin,
            replies: replies,
            provenance: provenance
        )
    }
}

private struct StoredFingerprint: Codable {
    let revision: Int
    let vector: [Float]

    init(from fingerprint: Fingerprint) {
        revision = fingerprint.revision
        vector = fingerprint.vector
    }

    func toDomain() -> Fingerprint {
        Fingerprint(revision: revision, vector: vector)
    }
}
