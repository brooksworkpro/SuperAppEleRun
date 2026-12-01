import Foundation

struct AppleTokenExchangeError: LocalizedError {
    let status: Int
    let code: String?
    var errorDescription: String? {
        switch code {
        case "provider_disabled", "validation_failed":
            "Apple authorized sign-in, but EleRun’s backup service could not accept it. Its Apple sign-in configuration needs attention. Your local journal is unchanged."
        case "bad_jwt", "bad_oauth_state", "invalid_credentials":
            "Apple’s sign-in credential was not accepted by the backup service. Try signing in again. Your local journal is unchanged."
        default:
            status == 429 ? "Too many sign-in attempts. Wait a few minutes and try again. Your journal is unchanged." : "Apple sign-in finished, but the backup service could not connect your account (response \(status)). Please try again. Your local journal is unchanged."
        }
    }
}
