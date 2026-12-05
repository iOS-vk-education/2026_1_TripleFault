import Foundation
import MemeCore

extension SensitiveKind {
    var title: String {
        switch self {
        case .phone:
            String(localized: "sensitive.phone", defaultValue: "Phone", bundle: .module)
        case .email:
            String(localized: "sensitive.email", defaultValue: "E-mail", bundle: .module)
        case .link:
            String(localized: "sensitive.link", defaultValue: "Link", bundle: .module)
        case .handle:
            String(localized: "sensitive.handle", defaultValue: "Username", bundle: .module)
        case .cardNumber:
            String(localized: "sensitive.card_number", defaultValue: "Card number", bundle: .module)
        case .personName:
            String(localized: "sensitive.person_name", defaultValue: "Name", bundle: .module)
        }
    }
}

extension Provenance {
    var title: String {
        switch self {
        case .localKnowledge:
            String(localized: "provenance.local_knowledge", defaultValue: "From local knowledge base", bundle: .module)
        case .history:
            String(localized: "provenance.history", defaultValue: "From history", bundle: .module)
        case .ai:
            String(localized: "provenance.ai", defaultValue: "From AI", bundle: .module)
        }
    }
}
