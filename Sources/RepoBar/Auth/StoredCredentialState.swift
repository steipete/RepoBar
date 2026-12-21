import Foundation

enum StoredCredentialState: Equatable, Sendable {
    case present
    case missing
    case unavailable
}
