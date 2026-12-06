import AuthenticationServices
import Foundation

struct CloudIdentity: Sendable {
    let id: String
    let email: String?
    let hasPassword: Bool
    let hasAppleSignIn: Bool
}

private struct CloudSession: Codable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: String
    var email: String?
    var hasPassword: Bool?
    var recovery: Bool?
    var appleID: String?
    var hasAppleSignIn: Bool?
    var identity: CloudIdentity {
        .init(id: userID, email: email, hasPassword: hasPassword == true,
              hasAppleSignIn: hasAppleSignIn == true || appleID != nil)
    }
}

/// Tokens and pending PKCE verifiers live only in Keychain. Passwords are never saved.
actor CloudAccountAPI {
    private let base = URL(string: "https://jvfeufxbkhisfsnlqzmk.supabase.co")!
    private let publicKey = "sb_publishable_y_DcF1Z9B2w_OM5pz6P9kg_JGKIH-kh"
    private let network: URLSession
    private var session: CloudSession?
    private var refreshTask: Task<CloudSession, Error>?

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 90
        config.urlCache = nil
        network = URLSession(configuration: config)
    }
    func restore() throws -> CloudIdentity? {
        guard let data = try AccountKeychain.read() else { return nil }
        let saved = try JSONDecoder().decode(CloudSession.self, from: data)
        session = saved
        return saved.identity
    }
    func requiresPasswordReset() -> Bool { session?.recovery == true }
    func signInWithApple(_ credential: AppleSignInCredential) async throws -> CloudIdentity {
        let body = ["provider": "apple", "id_token": credential.identityToken, "nonce": credential.rawNonce]
        let data: Data
        do {
            data = try await send("auth/v1/token", query: [.init(name: "grant_type", value: "id_token")],
                                  body: JSONEncoder().encode(body))
        } catch let error as CloudAuthError {
            if error.code == "provider_disabled" || error.code == "oauth_provider_not_supported" {
                throw AppleSignInError.unavailable
            }
            if error.status == 429 { throw error }
            throw AppleSignInError.rejected
        }
        let saved = try decodeSession(data, hasPassword: false, appleID: credential.userID)
        try persist(saved)
        return saved.identity
    }
    func validateAppleCredential() async throws {
        #if !targetEnvironment(simulator)
        guard let appleID = session?.appleID else { return }
        let state = try await ASAuthorizationAppleIDProvider().credentialState(forUserID: appleID)
        switch state {
        case .authorized, .transferred: return
        case .revoked, .notFound: throw AppleSignInError.revoked
        @unknown default: return
        }
        #endif
    }
    func signIn(email: String, password: String) async throws -> CloudIdentity {
        let data = try await send("auth/v1/token", query: [.init(name: "grant_type", value: "password")],
            body: JSONEncoder().encode(["email": email, "password": password]))
        let saved = try decodeSession(data, hasPassword: true)
        try persist(saved)
        return saved.identity
    }
    func signUp(email: String, password: String) async throws -> CloudIdentity? {
        let flow = PendingEmailFlow.make(recovery: false)
        try AccountKeychain.write(JSONEncoder().encode(flow), account: PendingEmailFlow.key)
        let body = ["email": email, "password": password, "code_challenge": flow.challenge, "code_challenge_method": "s256"]
        let data = try await send("auth/v1/signup", query: [.init(name: "redirect_to", value: "elerun://auth/confirmation")], body: JSONEncoder().encode(body))
        struct Response: Decodable { let access_token: String? }
        guard try JSONDecoder().decode(Response.self, from: data).access_token != nil else { return nil }
        let saved = try decodeSession(data, hasPassword: true)
        try persist(saved)
        try AccountKeychain.clear(account: PendingEmailFlow.key)
        return saved.identity
    }
    func requestRecovery(email: String) async throws {
        let flow = PendingEmailFlow.make(recovery: true)
        try AccountKeychain.write(JSONEncoder().encode(flow), account: PendingEmailFlow.key)
        let body = ["email": email, "code_challenge": flow.challenge, "code_challenge_method": "s256"]
        _ = try await send("auth/v1/recover", query: [.init(name: "redirect_to", value: "elerun://auth/recovery")], body: JSONEncoder().encode(body))
    }
    func handleCallback(_ url: URL) async throws -> (CloudIdentity, Bool) {
        guard url.scheme == "elerun", url.host == "auth", ["/confirmation", "/recovery"].contains(url.path),
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value,
              let data = try AccountKeychain.read(account: PendingEmailFlow.key) else {
            throw CloudAuthError(status: 400, code: "flow_state_not_found")
        }
        let flow = try JSONDecoder().decode(PendingEmailFlow.self, from: data)
        guard Date.now.timeIntervalSince(flow.created) < 86_400,
              flow.recovery == (url.path == "/recovery") else { throw CloudAuthError(status: 400, code: "flow_state_expired") }
        let response = try await send("auth/v1/token", query: [.init(name: "grant_type", value: "pkce")],
            body: JSONEncoder().encode(["auth_code": code, "code_verifier": flow.verifier]))
        let saved = try decodeSession(response, hasPassword: true, recovery: flow.recovery)
        try persist(saved)
        try AccountKeychain.clear(account: PendingEmailFlow.key)
        return (saved.identity, flow.recovery)
    }
    func updateCredentials(email: String?, password: String) async throws -> CloudIdentity {
        var body = ["password": password]
        if let email {
            body["email"] = email
            let flow = PendingEmailFlow.make(recovery: false)
            try AccountKeychain.write(JSONEncoder().encode(flow), account: PendingEmailFlow.key)
            body["code_challenge"] = flow.challenge
            body["code_challenge_method"] = "s256"
        }
        let data = try await authorized("auth/v1/user", method: "PUT", query: [.init(name: "redirect_to", value: "elerun://auth/confirmation")], body: JSONEncoder().encode(body))
        struct User: Decodable { let id: String; let email: String?; let new_email: String? }
        let user = try JSONDecoder().decode(User.self, from: data)
        guard var saved = session, saved.userID == user.id else { throw BackupError.signInAgain }
        saved.email = user.email; saved.hasPassword = true; saved.recovery = false
        try persist(saved)
        return saved.identity
    }
    func fetchBackupRevision() async throws -> Int? {
        struct Revision: Decodable { let revision: Int }
        let data = try await authorized("rest/v1/journal_backups", method: "GET", query: [
            URLQueryItem(name: "select", value: "revision"), URLQueryItem(name: "limit", value: "1")])
        return try JSONDecoder().decode([Revision].self, from: data).first?.revision
    }
    func fetchBackup() async throws -> BackupRow? {
        let data = try await authorized("rest/v1/journal_backups", method: "GET", query: [
            URLQueryItem(name: "select", value: "revision,payload"), URLQueryItem(name: "limit", value: "1")])
        return try JSONDecoder().decode([BackupRow].self, from: data).first
    }
    func saveBackup(_ payload: JournalJSON, revision: Int) async throws -> BackupRow? {
        struct Body: Encodable { let expected_revision: Int; let journal: JournalJSON }
        let body = try JSONEncoder().encode(Body(expected_revision: revision, journal: payload))
        let data = try await authorized("rest/v1/rpc/save_journal_backup", body: body)
        return try JSONDecoder().decode([BackupRow].self, from: data).first
    }
    func deleteAccount() async throws {
        let data = try await authorized("functions/v1/delete-account", body: Data("{}".utf8))
        struct Result: Decodable { let deleted: Bool }
        guard try JSONDecoder().decode(Result.self, from: data).deleted else { throw BackupError.requestFailed }
        try clear()
    }
    func signOut() async throws {
        let token = session?.accessToken
        try clear()
        if let token { _ = try? await send("auth/v1/logout", query: [.init(name: "scope", value: "local")], bearer: token, body: Data("{}".utf8)) }
    }
    func clear() throws {
        refreshTask?.cancel(); refreshTask = nil
        try AccountKeychain.clear()
        try AccountKeychain.clear(account: PendingEmailFlow.key)
        session = nil
    }
    private func persist(_ value: CloudSession) throws {
        try AccountKeychain.write(JSONEncoder().encode(value))
        session = value
    }
    private func accessToken(forceRefresh: Bool = false) async throws -> String {
        guard let saved = session else { throw BackupError.signInAgain }
        if !forceRefresh, saved.expiresAt.timeIntervalSinceNow > 60 { return saved.accessToken }
        if let refreshTask { return try await refreshTask.value.accessToken }
        let task = Task { () throws -> CloudSession in
            let body = try JSONEncoder().encode(["refresh_token": saved.refreshToken])
            let data = try await send("auth/v1/token", query: [.init(name: "grant_type", value: "refresh_token")], body: body)
            return try decodeSession(data, hasPassword: saved.hasPassword == true,
                                     recovery: saved.recovery == true, appleID: saved.appleID)
        }
        refreshTask = task
        defer { refreshTask = nil }
        let updated = try await task.value
        try Task.checkCancellation()
        guard session?.refreshToken == saved.refreshToken else { throw CancellationError() }
        try persist(updated)
        return updated.accessToken
    }
    private func authorized(_ path: String, method: String = "POST", query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        let token = try await accessToken()
        do { return try await send(path, method: method, query: query, bearer: token, body: body) }
        catch BackupError.signInAgain {
            let refreshed = try await accessToken(forceRefresh: true)
            return try await send(path, method: method, query: query, bearer: refreshed, body: body)
        }
    }
    private func send(_ path: String, method: String = "POST", query: [URLQueryItem] = [], bearer: String? = nil, body: Data? = nil) async throws -> Data {
        var url = base.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method; request.httpBody = body
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await network.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BackupError.requestFailed }
        if !(200..<300).contains(http.statusCode), path.hasPrefix("auth/") {
            let grant = query.first { $0.name == "grant_type" }?.value
            if grant == "refresh_token", http.statusCode == 400 || http.statusCode == 401 { throw BackupError.signInAgain }
            if bearer != nil, http.statusCode == 401 { throw BackupError.signInAgain }
            struct Failure: Decodable { let error_code: String?; let code: String? }
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw CloudAuthError(status: http.statusCode, code: failure?.error_code ?? failure?.code)
        }
        if http.statusCode == 401 { throw BackupError.signInAgain }
        guard (200..<300).contains(http.statusCode) else { throw BackupError.requestFailed }
        return data
    }
    private func decodeSession(_ data: Data, hasPassword: Bool, recovery: Bool = false, appleID: String? = nil) throws -> CloudSession {
        struct Provider: Decodable { let provider: String }
        struct User: Decodable { let id: String; let email: String?; let identities: [Provider]? }
        struct Response: Decodable {
            let access_token: String; let refresh_token: String
            let expires_in: Double; let user: User
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let providers = response.user.identities?.map(\.provider) ?? []
        return CloudSession(accessToken: response.access_token, refreshToken: response.refresh_token,
            expiresAt: Date().addingTimeInterval(response.expires_in), userID: response.user.id,
            email: response.user.email, hasPassword: hasPassword || providers.contains("email"), recovery: recovery,
            appleID: appleID, hasAppleSignIn: appleID != nil || providers.contains("apple"))
    }
}
