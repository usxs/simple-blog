import Foundation

public struct PostsPage: Sendable {
    public let posts: [Post]
    public let version: String?
}

public struct SaveResult: Sendable {
    public let item: Post?
    public let posts: [Post]?
    public let version: String?
}

public extension APIClient {
    // MARK: - 会话

    /// GET /api/auth/status
    func authStatus() async throws -> AuthStatus {
        try await get("api/auth/status")
    }

    /// GET /api/site
    func siteInfo() async throws -> SiteInfo {
        let envelope: SiteEnvelope = try await get("api/site")
        return envelope.site ?? SiteInfo()
    }

    /// GET /api/admin/overview（用于设置页展示后端版本）
    func serverVersion() async -> String? {
        guard let envelope: OverviewEnvelope = try? await get("api/admin/overview") else {
            return nil
        }
        return envelope.version
    }

    // MARK: - 账密登录

    /// POST /api/auth/login
    ///
    /// - 需要两步验证时后端返回 401 + `needTotp`，此时抛出带 `needTotp == true` 的 `APIError`。
    func login(username: String, password: String, totpCode: String?) async throws -> LoginResult {
        var body: [String: AnyEncodable] = [
            "username": AnyEncodable(username),
            "password": AnyEncodable(password),
        ]
        if let totpCode, !totpCode.trimmingCharacters(in: .whitespaces).isEmpty {
            body["totpCode"] = AnyEncodable(totpCode.trimmingCharacters(in: .whitespaces))
        }
        let request = try makeRequest(
            path: "api/auth/login",
            method: "POST",
            body: try JSONEncoder().encode(body)
        )
        let (data, response) = try await perform(request)
        let envelope = try? JSONDecoder().decode(LoginEnvelope.self, from: data)
        guard let token = Self.sessionToken(from: response, url: server.url) else {
            throw APIError(
                kind: .invalidResponse,
                status: response.statusCode,
                message: "登录成功但服务器没有返回会话 Cookie，请确认后端版本"
            )
        }
        updateToken(token)
        return LoginResult(username: envelope?.username ?? username, token: token)
    }

    /// POST /api/auth/logout
    func logout() async throws {
        defer { updateToken(nil) }
        try await postVoid("api/auth/logout", body: EmptyBody())
    }

    struct EmptyBody: Encodable {}

    // MARK: - 通行密钥（App 内中转）

    /// 探测后端是否支持 App 登录中转（GET /api/auth/app/status）。
    func appLoginSupported() async -> Bool {
        do {
            let _: EmptyEnvelope = try await get("api/auth/app/status")
            return true
        } catch let error as APIError where error.status == 404 {
            return false
        } catch {
            return false
        }
    }

    /// 构造 ASWebAuthenticationSession 打开的登录页地址。
    func appLoginURL(state: String, redirect: String = "simpleblog://auth") -> URL? {
        guard var components = URLComponents(
            url: server.url.appendingPathComponent("app-login"),
            resolvingAgainstBaseURL: false
        ) else { return nil }
        components.queryItems = [
            URLQueryItem(name: "redirect", value: redirect),
            URLQueryItem(name: "state", value: state),
        ]
        return components.url
    }

    /// POST /api/auth/app/exchange：用一次性 code 换取会话。
    func exchangeAppLoginCode(_ code: String) async throws -> LoginResult {
        struct Body: Encodable { let code: String }
        let request = try makeRequest(
            path: "api/auth/app/exchange",
            method: "POST",
            body: try JSONEncoder().encode(Body(code: code))
        )
        let (data, response) = try await perform(request)
        let envelope = try? JSONDecoder().decode(AppExchangeEnvelope.self, from: data)
        let headerToken = Self.sessionToken(from: response, url: server.url)
        guard let token = envelope?.token ?? headerToken else {
            throw APIError(
                kind: .invalidResponse,
                status: response.statusCode,
                message: "登录码已失效，请重新登录"
            )
        }
        updateToken(token)
        return LoginResult(username: envelope?.username ?? "已登录", token: token)
    }

    // MARK: - 文章

    /// GET /api/sync?module=posts
    func fetchPosts() async throws -> PostsPage {
        let envelope: SyncEnvelope = try await get(
            "api/sync",
            query: [URLQueryItem(name: "module", value: "posts")]
        )
        return PostsPage(posts: envelope.data, version: envelope.version)
    }

    /// POST /api/save
    func savePost(_ draft: PostDraft) async throws -> SaveResult {
        struct Body: Encodable {
            let module: String
            let item: PostDraft
        }
        let envelope: SaveEnvelope = try await post(
            "api/save",
            body: Body(module: "posts", item: draft)
        )
        return SaveResult(item: envelope.item, posts: envelope.data, version: envelope.version)
    }

    /// POST /api/delete
    func deletePost(id: String) async throws {
        struct Body: Encodable {
            let module: String
            let id: String
        }
        try await postVoid("api/delete", body: Body(module: "posts", id: id))
    }

    /// POST /api/upload（图片以 base64 提交，服务端会转 WebP）
    func uploadImage(data: Data, filename: String) async throws -> UploadResult {
        struct Body: Encodable {
            let kind: String
            let filename: String
            let data: String
        }
        let result: UploadResult = try await post(
            "api/upload",
            body: Body(kind: "image", filename: filename, data: data.base64EncodedString())
        )
        return normalizedUpload(result)
    }

    /// 后端在反向代理后会用 `x-forwarded-proto || 'https'` 拼绝对地址，
    /// 纯 HTTP 部署时会返回 https 图片链接；这里按服务器真实 scheme 纠正。
    private func normalizedUpload(_ result: UploadResult) -> UploadResult {
        var output = result
        let serverURL = server.url

        func fixedScheme(for raw: String) -> String? {
            guard let parsed = URL(string: raw),
                  let host = parsed.host,
                  let serverHost = serverURL.host,
                  host.caseInsensitiveCompare(serverHost) == .orderedSame,
                  parsed.scheme != serverURL.scheme
            else { return nil }
            var components = URLComponents(url: parsed, resolvingAgainstBaseURL: false)
            components?.scheme = serverURL.scheme
            return components?.url?.absoluteString
        }

        if let raw = output.url, let fixed = fixedScheme(for: raw) {
            output.url = fixed
            if let markdown = output.markdown {
                output.markdown = markdown.replacingOccurrences(of: raw, with: fixed)
            }
        } else if output.url == nil, let relative = output.relativeUrl {
            output.url = URL(string: relative, relativeTo: serverURL)?.absoluteURL.absoluteString
        }

        if output.markdown == nil, let url = output.url {
            output.markdown = "![](\(url))"
        }
        return output
    }
}
