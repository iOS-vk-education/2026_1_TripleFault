import Foundation
import MemeCore

/// Идентификатор установки в UserDefaults.
/// TODO: перенести в Keychain
public struct UserDefaultsInstallIdentity: InstallIdentityProviding {
    private static let key = "meme.installID"

    public init() {}

    public func installID() -> UUID {
        let defaults = UserDefaults.standard
        if let stored = defaults.string(forKey: Self.key), let id = UUID(uuidString: stored) {
            return id
        }
        let id = UUID()
        defaults.set(id.uuidString, forKey: Self.key)
        return id
    }
}
