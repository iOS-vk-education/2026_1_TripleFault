import Foundation
import SwiftData
import MemeCore

@Model
final class HistoryRecord {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var kindRawValue: String
    var languageRawValue: String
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
        languageRawValue: String,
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
        self.languageRawValue = languageRawValue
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

    public init(modelContainer: ModelContainer, fingerprintThreshold: Float = 0.5) {
        let modelContext = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: modelContext)
        self.modelContainer = modelContainer
        self.fingerprintThreshold = fingerprintThreshold
    }

    public init(fingerprintThreshold: Float = 0.5) throws {
        let schema = Schema([HistoryRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        self.init(modelContainer: container, fingerprintThreshold: fingerprintThreshold)
    }


    public func save(_ entry: HistoryEntry) async throws {
        let entryId = entry.id
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate { $0.id == entryId }
        )

        let explanationData = try JSONEncoder().encode(entry.explanation)
        let fingerprintData = try entry.fingerprint.map { try JSONEncoder().encode($0) }

        if let existing = try modelContext.fetch(descriptor).first {
            existing.createdAt = entry.createdAt
            existing.kindRawValue = entry.kind.rawValue
            existing.languageRawValue = entry.language.rawValue
            existing.normalizedKey = entry.normalizedKey
            existing.fingerprintData = fingerprintData
            existing.thumbnailJPEG = entry.thumbnailJPEG
            existing.explanationData = explanationData
            existing.isFavorite = entry.isFavorite
            existing.isDisputed = entry.isDisputed
        } else {
            let record = HistoryRecord(
                id: entry.id,
                createdAt: entry.createdAt,
                kindRawValue: entry.kind.rawValue,
                languageRawValue: entry.language.rawValue,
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

    public func entries() async throws -> [HistoryEntry] {
        let descriptor = FetchDescriptor<HistoryRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let records = try modelContext.fetch(descriptor)
        return try records.map { try toDomain(record: $0) }
    }

    public func find(normalizedKey: String, language: Language) async throws -> HistoryEntry? {
        guard !normalizedKey.isEmpty else { return nil }
        let langRaw = language.rawValue

        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate {
                $0.normalizedKey == normalizedKey && $0.languageRawValue == langRaw
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try toDomain(record: record)
    }

    public func find(fingerprint: Fingerprint, language: Language) async throws -> HistoryEntry? {
        let langRaw = language.rawValue
        let descriptor = FetchDescriptor<HistoryRecord>(
            predicate: #Predicate {
                $0.languageRawValue == langRaw && $0.fingerprintData != nil
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        let records = try modelContext.fetch(descriptor)
        let threshold = fingerprintThreshold

        for record in records {
            guard let data = record.fingerprintData else { continue }
            let storedFingerprint = try JSONDecoder().decode(Fingerprint.self, from: data)
            if let distance = storedFingerprint.distance(to: fingerprint), distance <= threshold {
                return try toDomain(record: record)
            }
        }

        return nil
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


    private func toDomain(record: HistoryRecord) throws -> HistoryEntry {
        let kind = EntryKind(rawValue: record.kindRawValue) ?? .phrase
        let language = Language(rawValue: record.languageRawValue) ?? .ru
        let explanation = try JSONDecoder().decode(Explanation.self, from: record.explanationData)
        let fingerprint = try record.fingerprintData.map {
            try JSONDecoder().decode(Fingerprint.self, from: $0)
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
