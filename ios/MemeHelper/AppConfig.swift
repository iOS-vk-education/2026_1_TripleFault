import Foundation

enum AppConfig {
    static var serverURL: URL {
        #if DEBUG
            URL(string: "http://localhost:8080")!
        #else
            // TODO:
            URL(string: "https://memehelper.example.com")!
        #endif
    }
}
