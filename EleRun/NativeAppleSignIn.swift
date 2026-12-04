import AuthenticationServices
import CryptoKit
import SwiftUI

/// Apple handles authorization; Supabase verifies the identity token and raw nonce.
struct NativeAppleSignIn: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var nonce: String?
    @State private var pendingCredential: AppleSignInCredential?
    @State private var confirmBackup = false

    var body: some View {
        VStack(spacing: 12) {
            appleButton
            #if targetEnvironment(simulator)
            Button("Continue in Simulator") { dismiss() }
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(backup.busy)
                .accessibilityHint("Continue without an account. No backup is connected.")
            #endif
        }
        .alert("Back up your progress?", isPresented: $confirmBackup) {
            Button("Continue") { finish() }
            Button("Cancel", role: .cancel) { cancel() }
        } message: {
            Text("Supabase stores your private backup of workouts, measurements, awards and settings, including saved Health entries and routes. Used only for backup and restore, never advertising.")
        }
        .onDisappear {
            // Leaving the page cannot authorize a later upload.
            if nonce != nil || pendingCredential != nil { cancel(); nonce = nil }
        }
    }

    private var appleButton: some View {
        SignInWithAppleButton(.signIn, onRequest: prepare, onCompletion: complete)
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
            .disabled(backup.busy)
            .accessibilityIdentifier("account.appleSignIn")
    }

    private func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let rawNonce = Self.makeNonce()
        nonce = rawNonce
        request.requestedScopes = [.email]
        request.nonce = SHA256.hash(data: Data(rawNonce.utf8))
            .map { String(format: "%02x", $0) }.joined()
        backup.beginAppleSignIn()
    }

    private func complete(_ result: Result<ASAuthorization, any Error>) {
        defer { nonce = nil }
        switch result {
        case .success(let authorization):
            guard let rawNonce = nonce else {
                backup.cancelAppleSignIn(error: AppleSignInError.expiredRequest); return
            }
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8), !token.isEmpty else {
                backup.cancelAppleSignIn(error: AppleSignInError.missingCredential); return
            }
            pendingCredential = AppleSignInCredential(
                userID: credential.user, identityToken: token, rawNonce: rawNonce)
            confirmBackup = true
        case .failure(let error):
            let cancelled = (error as? ASAuthorizationError)?.code == .canceled
            backup.cancelAppleSignIn(error: cancelled ? nil : AppleSignInError.unavailable)
        }
    }

    private func finish() {
        guard let credential = pendingCredential else { return }
        pendingCredential = nil
        Task { await backup.authenticateWithApple(credential) }
    }

    private func cancel() {
        pendingCredential = nil
        backup.cancelAppleSignIn()
    }

    private static func makeNonce() -> String {
        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<64).map { _ in alphabet.randomElement(using: &generator)! })
    }
}
