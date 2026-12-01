import AuthenticationServices
import CryptoKit
import SwiftUI
import UIKit

/// Uses the tapped button's own window, including when shown in a sheet.
struct NativeAppleSignIn: UIViewRepresentable {
    let onCredential: @MainActor (String, String, String) -> Void
    let onFailure: @MainActor (String, String) -> Void
    @Binding var authorizing: Bool
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        button.cornerRadius = 12
        button.addTarget(context.coordinator, action: #selector(Coordinator.begin(_:)), for: .touchUpInside)
        button.accessibilityIdentifier = "apple.signIn"
        return button
    }
    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.parent = self
        button.isEnabled = context.environment.isEnabled && !authorizing
        button.alpha = button.isEnabled ? 1 : 0.5
        button.layer.borderWidth = scheme == .dark ? 1 : 0
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
    }
    @MainActor final class Coordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
        var parent: NativeAppleSignIn
        private var controller: ASAuthorizationController?
        private var window: UIWindow?
        private var nonce = ""
        init(_ parent: NativeAppleSignIn) { self.parent = parent }

        @objc func begin(_ button: ASAuthorizationAppleIDButton) {
            guard controller == nil, let window = button.window,
                  window.windowScene?.activationState == .foregroundActive else { return }
            self.window = window
            let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
            var random = SystemRandomNumberGenerator()
            nonce = String((0..<32).map { _ in alphabet.randomElement(using: &random)! })
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            parent.authorizing = true
            controller.performRequests()
        }
        func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
            // begin() retains this exact window until the authorization finishes.
            window!
        }
        func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
            let rawNonce = nonce
            finish()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8), !rawNonce.isEmpty else {
                parent.onFailure("Apple did not return a sign-in credential. Please try again. Your journal is unchanged.", "Apple credential missing")
                return
            }
            parent.onCredential(token, rawNonce, credential.user)
        }
        func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
            finish()
            guard (error as? ASAuthorizationError)?.code != .canceled else { return }
            let ns = error as NSError
            var codes = ["\(ns.domain) · \(ns.code)"]
            var underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError
            for _ in 0..<4 {
                guard let nested = underlying else { break }
                codes.append("\(nested.domain) · \(nested.code)")
                underlying = nested.userInfo[NSUnderlyingErrorKey] as? NSError
            }
            let diagnostic = codes.joined(separator: "\n")
            NSLog("EleRun Apple authorization failed: %@", diagnostic)
            let message: String
            if ns.domain == NSURLErrorDomain {
                message = "Apple couldn’t be reached. Check your connection and try again."
            } else if (error as? ASAuthorizationError)?.code == .notHandled {
                message = "Apple sign-in is unavailable for this app version. A corrected signed build may be needed."
            } else {
                message = "iOS couldn’t authorize Apple sign-in. Check that you’re signed in to your Apple Account in Settings. If it continues, the error details below identify the app authorization issue."
            }
            parent.onFailure(message + " Your journal is still on this phone.", diagnostic)
        }
        private func finish() {
            parent.authorizing = false
            controller = nil; window = nil; nonce = ""
        }
    }
}
