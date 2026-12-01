import Foundation

struct CloudIdentity: Sendable {
    let id: String
    let appleID: String
}

private struct CloudSession: Codable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: String
    let appleID: String
}

/// Serializes token rotation; credentials never enter the journal or logs.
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
        return CloudIdentity(id: saved.userID, appleID: saved.appleID)
    }
    func signIn(token: String, nonce: String, appleID: String) async throws -> CloudIdentity {
        let body: [String: String] = ["provider": "apple", "id_token": token, "nonce": nonce]
        let data = try await send("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "id_token")], body: JSONEncoder().encode(body))
        let saved = try decodeSession(data, appleID: appleID)
        try persist(saved)
        return CloudIdentity(id: saved.userID, appleID: saved.appleID)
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
        // Local sign-out always works offline. Revocation is best-effort and
        // cannot reattach a cleared session when a request returns late.
        let token = session?.accessToken
        try clear()
        if let token { _ = try? await send("auth/v1/logout", query: [URLQueryItem(name: "scope", value: "local")], bearer: token, body: Data("{}".utf8)) }
    }
    func clear() throws {
        refreshTask?.cancel(); refreshTask = nil
        try AccountKeychain.clear()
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
            let data = try await send("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "refresh_token")], body: body)
            return try decodeSession(data, appleID: saved.appleID)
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
        request.httpMethod = method
        request.httpBody = body
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await network.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BackupError.requestFailed }
        if path == "auth/v1/token", !(200..<300).contains(http.statusCode) {
            let grant = query.first { $0.name == "grant_type" }?.value
            if grant == "refresh_token", http.statusCode == 400 || http.statusCode == 401 { throw BackupError.signInAgain }
            struct Failure: Decodable { let error_code: String? }
            let code = (try? JSONDecoder().decode(Failure.self, from: data))?.error_code
            throw AppleTokenExchangeError(status: http.statusCode, code: code)
        }
        if http.statusCode == 401 { throw BackupError.signInAgain }
        guard (200..<300).contains(http.statusCode) else { throw BackupError.requestFailed }
        return data
    }
    private func decodeSession(_ data: Data, appleID: String) throws -> CloudSession {
        struct User: Decodable { let id: String }
        struct Response: Decodable {
            let access_token: String; let refresh_token: String
            let expires_in: Double; let user: User
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        return CloudSession(accessToken: response.access_token, refreshToken: response.refresh_token,
            expiresAt: Date().addingTimeInterval(response.expires_in), userID: response.user.id, appleID: appleID)
    }
}
