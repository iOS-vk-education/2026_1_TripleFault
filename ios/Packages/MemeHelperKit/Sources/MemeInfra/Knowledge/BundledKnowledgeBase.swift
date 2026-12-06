import Foundation
import MemeCore

public enum KnowledgeError: Error, Sendable {
    case resourceMissing(Language)
}

/// Локальная база знаний из файлов `knowledge.<язык>.json` в ресурсах пакета.
/// Выражения ищутся по нормализованному тексту, шаблоны мемов по отпечатку.
/// Новый язык: добавить файл `knowledge.en.json` и указать язык в `languages`.
public struct BundledKnowledgeBase: KnowledgeLookup {
    private struct Template: Sendable {
        let fingerprint: Fingerprint
        let explanation: Explanation
    }

    private struct Content: Sendable {
        var byPhrase: [String: Explanation] = [:]
        var templates: [Template] = []
    }

    private struct EntryDTO: Decodable {
        let id: String
        let kind: String
        let keys: [String]?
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

    private let contents: [Language: Content]
    private let matchThreshold: Float

    /// - Parameters:
    ///   - languages: языки, для которых загружаются файлы базы. Нет файла: ошибка.
    ///   - matchThreshold: максимальное расстояние отпечатков для совпадения шаблона.
    ///     Значение подбирается на контрольной выборке (TODO).
    public init(
        bundle: Bundle? = nil,
        languages: [Language] = [.ru],
        matchThreshold: Float = 0.5
    ) throws {
        let source = bundle ?? Bundle.module
        var loaded: [Language: Content] = [:]
        for language in languages {
            guard let url = source.url(forResource: "knowledge.\(language.code)", withExtension: "json") else {
                throw KnowledgeError.resourceMissing(language)
            }
            loaded[language] = try Self.load(url)
        }
        contents = loaded
        self.matchThreshold = matchThreshold
    }

    public func find(normalizedPhrase: String, language: Language) async -> Explanation? {
        contents[language]?.byPhrase[normalizedPhrase]
    }

    public func find(fingerprint: Fingerprint, language: Language) async -> Explanation? {
        guard let content = contents[language] else { return nil }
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

    private static func load(_ url: URL) throws -> Content {
        let data = try Data(contentsOf: url)
        let entries = try JSONDecoder().decode([EntryDTO].self, from: data)
        var content = Content()
        for entry in entries {
            let explanation = Explanation(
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
            if let vector = entry.fingerprint {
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
