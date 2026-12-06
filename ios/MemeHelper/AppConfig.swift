import Foundation

enum AppConfig {
    static var serverURL: URL {
        #if DEBUG
        return URL(string: "http://localhost:8080")!
        #else
        // TODO:
        return URL(string: "https://memehelper.example.com")!
        #endif
    }
}
