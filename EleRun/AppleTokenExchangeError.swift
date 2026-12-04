import Foundation

/// Messages never include identity tokens, authorization codes or server responses.
enum AppleSignInError: LocalizedError {
    case missingCredential
    case expiredRequest
    case rejected
    case unavailable
    case revoked

    var errorDescription: String? {
        switch self {
        case .missingCredential:
            "Apple didn’t return sign-in details. Please try again."
        case .expiredRequest:
            "This sign-in request expired. Please try again."
        case .rejected:
            "Apple sign-in wasn’t accepted. Please try again. Your progress is unchanged."
        case .unavailable:
            "Apple sign-in is unavailable right now. Try again or use email."
        case .revoked:
            "Apple access changed. Sign in again to resume backup. Your progress stays on this phone."
        }
    }
}

struct AppleSignInCredential: Sendable {
    let userID: String
    let identityToken: String
    let rawNonce: String
}
