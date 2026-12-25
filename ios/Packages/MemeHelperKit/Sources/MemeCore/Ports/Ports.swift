import Foundation

/// Сервис обращения к ИИ. Возвращает поток событий; отмена потребителя отменяет запрос.
public protocol ExplainService: Sendable {
    func bodySize(for request: ExplainRequest) throws -> Int
    func explain(_ request: ExplainRequest) -> AsyncThrowingStream<ExplainEvent, Error>
}

/// Поиск готовых объяснений в локальной базе знаний.
public protocol KnowledgeLookup: Sendable {
    func find(normalizedPhrase: String, language: Language) async -> Explanation?
    func find(fingerprint: Fingerprint, language: Language) async -> Explanation?
}

/// Обработка изображений на устройстве.
public protocol ImageProcessing: Sendable {
    /// Нормализация (ориентация, метаданные, размер), OCR, автокадрирование, отпечаток.
    func analyze(_ imageData: Data) async throws -> ImageAnalysis
    /// Рисует закрашенные области в пикселях и сжимает изображение для отправки.
    /// Учитывать только регионы с `isEnabled == true`.
    func renderForSending(_ analysis: ImageAnalysis, redactions: [RedactionRegion],
                          crop: NormalizedRect, manualMasks: [NormalizedRect]) async throws -> Data
}

public extension ImageProcessing {
    func renderForSending(_ analysis: ImageAnalysis, redactions: [RedactionRegion]) async throws -> Data {
        try await renderForSending(analysis, redactions: redactions, crop: .full, manualMasks: [])
    }
}

/// Поиск чувствительных фрагментов в строке.
public protocol SensitiveDetecting: Sendable {
    func detect(in text: String) -> [SensitiveMatch]
}

/// Хранилище истории и избранного.
public protocol HistoryRepository: Sendable {
    func save(_ entry: HistoryEntry) async throws
    func entry(id: UUID) async throws -> HistoryEntry?
    func entries() async throws -> [HistoryEntry]
    func find(normalizedKey: String, language: Language) async throws -> HistoryEntry?
    func find(fingerprint: Fingerprint, language: Language) async throws -> HistoryEntry?
    func delete(id: UUID) async throws
    func setFavorite(id: UUID, _ value: Bool) async throws
    func markDisputed(id: UUID) async throws
}

/// Идентификатор установки.
public protocol InstallIdentityProviding: Sendable {
    func installID() -> UUID
}
