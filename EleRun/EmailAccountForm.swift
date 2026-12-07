import SwiftUI

struct EmailAccountForm: View {
    @Environment(CloudBackupStore.self) private var backup
    var addingCredentials = false
    var requiresBackupConsent = false
    @State private var confirmBackup = false
    @State private var creating = true
    @State private var recovering = false
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var validation: String?
    @State private var validationAttempt = 0
    @State private var invalidField: Field?
    @AccessibilityFocusState(for: .voiceOver) private var accountMessageFocused: Bool
    @FocusState private var focus: Field?
    private enum Field { case email, password, confirmation }
    private var settingPassword: Bool { backup.needsPasswordReset || addingCredentials }
    private var title: String {
        settingPassword ? "Save password" : recovering ? "Send reset link" : creating ? "Create account" : "Log in"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !settingPassword && !recovering {
                Picker("Account", selection: $creating.selectionFeedback()) {
                    Text("Sign up").tag(true)
                    Text("Log in").tag(false)
                }.pickerStyle(.segmented)
            }
            fields
            if let validation { FormErrorMessage(message: validation, attempt: validationAttempt) }
            if let message = backup.message {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityFocused($accountMessageFocused)
            }
            Button { submit() } label: {
                HStack { if backup.busy { ProgressView().tint(RunStyle.actionLabel) }; Text(backup.busy ? "Please wait…" : title) }
            }.buttonStyle(.feedbackProminent).disabled(backup.busy)
                .accessibilityIdentifier("account.submit")
            secondaryActions
        }
        .onChange(of: creating) { _, _ in clearSecrets() }
        .task(id: backup.message) {
            accountMessageFocused = false
            guard backup.message != nil else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            accountMessageFocused = true
        }
        .onChange(of: backup.signedIn) { _, _ in clearSecrets() }
        .onDisappear { password = ""; confirmation = "" }
        .onAppear { if addingCredentials { email = backup.email ?? "" } }
        .alert("Back up your progress?", isPresented: $confirmBackup) {
            Button("Continue") { performSubmit() }
            Button("Cancel", role: .cancel) { clearSecrets() }
        } message: {
            Text("Supabase stores your private backup of workouts, measurements, awards and settings, including saved Health entries and routes. Used only for backup and restore, never advertising.")
        }
    }
    private var fields: some View {
        VStack(spacing: 12) {
            if !backup.needsPasswordReset {
                TextField("Email address", text: $email)
                    .keyboardType(.emailAddress).textContentType(.username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus, equals: .email).submitLabel(.next)
                    .onSubmit { focus = .password }
                    .accessibilityIdentifier("account.email")
                    .formFieldError(invalidField == .email ? validation : nil, value: email)
            }
            if !recovering || settingPassword {
                SecureField(settingPassword ? "New password" : "Password", text: $password)
                    .textContentType(creating || settingPassword ? .newPassword : .password)
                    .focused($focus, equals: .password).submitLabel(creating || settingPassword ? .next : .go)
                    .onSubmit { if creating || settingPassword { focus = .confirmation } else { submit() } }
                    .accessibilityIdentifier("account.password")
                    .formFieldError(invalidField == .password ? validation : nil, value: password.isEmpty ? "Empty" : "Password entered")
                if creating || settingPassword {
                    SecureField("Confirm password", text: $confirmation).textContentType(.newPassword)
                        .focused($focus, equals: .confirmation).submitLabel(.go).onSubmit { submit() }
                        .formFieldError(invalidField == .confirmation ? validation : nil, value: confirmation.isEmpty ? "Empty" : "Password entered")
                    Text("At least 8 characters. Your password is never saved on this phone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }.textFieldStyle(.roundedBorder).disabled(backup.busy)
    }
    @ViewBuilder private var secondaryActions: some View {
        if !settingPassword {
            Button(recovering ? "Back to log in" : "Forgot password?") {
                recovering.toggle(); creating = false; clearSecrets()
            }.font(.subheadline).frame(minHeight: 44).disabled(backup.busy)
        }
        if settingPassword {
            Text(addingCredentials ? "Add email and password to this account. Confirm email changes before signing out. Your progress stays linked." : "Open the reset email on this iPhone. Save a new password to resume backup.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func clearSecrets() {
        password = ""; confirmation = ""; validation = nil; backup.message = nil
    }
    private func submit() {
        guard !backup.busy else { return }
        validation = nil; invalidField = nil; focus = nil
        defer { if validation != nil { validationAttempt += 1 } }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !backup.needsPasswordReset && (!address.contains("@") || !address.contains(".") || address.contains(" ")) {
            invalidField = .email; validation = "Enter your email address."; return
        }
        if !recovering || settingPassword {
            guard !password.isEmpty else { invalidField = .password; validation = "Enter your password."; return }
            if creating || settingPassword {
                guard password.count >= 8 else { invalidField = .password; validation = "Use at least 8 characters."; return }
                guard password == confirmation else { invalidField = .confirmation; validation = "The passwords don’t match."; return }
            }
        }
        validation = nil; focus = nil
        if requiresBackupConsent && !settingPassword && !recovering {
            confirmBackup = true
            return
        }
        performSubmit()
    }
    private func performSubmit() {
        guard !backup.busy else { return }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = password
        password = ""; confirmation = ""
        Task {
            if settingPassword { await backup.saveCredentials(email: addingCredentials ? address : nil, password: secret) }
            else if recovering { await backup.requestRecovery(email: address) }
            else { await backup.authenticate(email: address, password: secret, creating: creating) }
        }
    }
}
