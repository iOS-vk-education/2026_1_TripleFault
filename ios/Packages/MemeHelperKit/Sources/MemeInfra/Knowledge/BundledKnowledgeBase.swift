import Foundation
import MemeCore

public enum KnowledgeError: Error, Sendable {
    case resourceMissing(Language)
}

/// Локальная база знаний из файлов `knowledge.<язык>.json` в ресурсах пакета.
/// Выражения ищутся по нормализованному тексту, шаблоны мемов по отпечатку.
/// Новый язык: добавить файл `knowledge.en.json` и указать язык в `languages`.
public actor BundledKnowledgeBase: KnowledgeLookup {
    private struct Template: Sendable {
        let fingerprint: Fingerprint
        let explanation: Explanation
    }

    private struct Content: Sendable {
        var byPhrase: [String: Explanation] = [:]
        var templates: [Template] = []
        var references: [URL: Explanation] = [:]
    }

    private struct EntryDTO: Decodable {
        let id: String
        let historyID: UUID?
        let kind: String
        let keys: [String]?
        let image: String?
        let fingerprintRevision: Int?
        let fingerprint: [Float]?
        let title: String
        let meaning: String
        let joke: String
        let usage: String
        let origin: String?
        let sourceURL: String?
        let replies: [String]
    }

    private var contents: [Language: Content]
    private let matchThreshold: Float

    /// - Parameters:
    ///   - languages: языки, для которых загружаются файлы базы. Нет файла: ошибка.
    ///   - matchThreshold: максимальное расстояние отпечатков для совпадения шаблона.
    ///     Значение подбирается на контрольной выборке (TODO).
    public init(
        bundle: Bundle? = nil,
        languages: [Language] = [.ru],
        matchThreshold: Float = 0.26
    ) throws {
        let source = bundle ?? Bundle.module
        var loaded: [Language: Content] = [:]
        for language in languages {
            guard let url = source.url(forResource: "knowledge.\(language.code)", withExtension: "json") else {
                throw KnowledgeError.resourceMissing(language)
            }
            loaded[language] = try Self.load(url, bundle: source)
        }
        contents = loaded
        self.matchThreshold = matchThreshold
    }

    public func find(normalizedPhrase: String, language: Language) async -> Explanation? {
        contents[language]?.byPhrase[normalizedPhrase]
    }

    public func find(fingerprint: Fingerprint, language: Language) async -> Explanation? {
        guard !fingerprint.vector.isEmpty, var content = contents[language] else { return nil }
        // Считаем пять эталонов при первом выборе фото, затем используем готовые векторы.
        if !content.references.isEmpty {
            for (url, explanation) in content.references {
                guard let vector = ImageFingerprint.reference(at: url) else { continue }
                content.templates.append(Template(fingerprint: vector, explanation: explanation))
            }
            content.references.removeAll()
            contents[language] = content
        }
        var best: (distance: Float, explanation: Explanation)?
        for template in content.templates {
            guard let distance = template.fingerprint.distance(to: fingerprint),
                  distance <= matchThreshold else { continue }
            if best == nil || distance < best!.distance {
                best = (distance, template.explanation)
            }
        }
        return best?.explanation
    }

    private static func load(_ url: URL, bundle: Bundle) throws -> Content {
        let data = try Data(contentsOf: url)
        let entries = try JSONDecoder().decode([EntryDTO].self, from: data)
        var content = Content()
        for entry in entries {
            let explanation = Explanation(
                id: entry.historyID ?? UUID(),
                title: entry.title,
                meaning: entry.meaning,
                joke: entry.joke,
                usage: entry.usage,
                origin: Origin(
                    text: entry.origin,
                    source: entry.sourceURL.flatMap { SourceLink(urlString: $0) }
                ),
                replies: entry.replies,
                provenance: .localKnowledge
            )
            for key in entry.keys ?? [] {
                content.byPhrase[TextNormalizer.normalize(key)] = explanation
            }
            if let name = entry.image, let file = bundle.url(forResource: name, withExtension: "jpg") {
                content.references[file] = explanation
            } else if let vector = entry.fingerprint {
                let fingerprint = Fingerprint(revision: entry.fingerprintRevision ?? 0, vector: vector)
                content.templates.append(Template(fingerprint: fingerprint, explanation: explanation))
            }
        }
        return content
    }
}

/// Пустая база на случай, если ресурс не загрузился.
public struct EmptyKnowledgeLookup: KnowledgeLookup {
    public init() {}
    public func find(normalizedPhrase _: String, language _: Language) async -> Explanation? {
        nil
    }

    public func find(fingerprint _: Fingerprint, language _: Language) async -> Explanation? {
        nil
    }
}
