import Foundation
import CryptoKit

struct CloudAuthError: LocalizedError {
    let status: Int
    let code: String?
    var errorDescription: String? {
        switch code {
        case "invalid_credentials", "invalid_grant":
            "That email and password weren’t accepted. Check them and try again."
        case "email_not_confirmed":
            "Confirm your email using the message in your inbox, then log in here."
        case "user_already_exists", "email_exists":
            "Try logging in with this email, or use Forgot password."
        case "weak_password", "validation_failed":
            "Use a valid email and a password with at least 8 characters. The account service may require a stronger password."
        case "otp_expired", "flow_state_expired", "flow_state_not_found", "bad_code_verifier":
            "This email link has expired or belongs to another device. Request a new link here and open it on this iPhone."
        case "email_address_not_authorized", "email_provider_disabled", "signup_disabled":
            "Email sign-up or delivery is unavailable. You can keep using EleRun without an account."
        case "same_password": "Choose a different password."
        default:
            status == 429 ? "Too many requests. Wait a few minutes and try again." : "Couldn’t finish the account request. Please try again. Your local progress is unchanged."
        }
    }
}

struct PendingEmailFlow: Codable, Sendable {
    let verifier: String
    let recovery: Bool
    let created: Date
    static let key = "email-flow-v1"
    var challenge: String { Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func make(recovery: Bool) -> PendingEmailFlow {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var random = SystemRandomNumberGenerator()
        let verifier = String((0..<64).map { _ in alphabet.randomElement(using: &random)! })
        return PendingEmailFlow(verifier: verifier, recovery: recovery, created: .now)
    }
}
