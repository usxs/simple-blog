import Foundation

/// 简单博客后端 API 客户端。
///
/// - 会话使用后端下发的 `console_session` Cookie；App 不依赖 WebView，手动维护 Cookie 头。
/// - 写请求显式带 `Origin` 头，兼容后端 `assertSameOrigin` 的 CSRF 校验；
///   不发送 `Sec-Fetch-Site`，因此原生请求会被视为同源。
/// - 所有接口都挂在服务器根路径的 `/api/*` 下。
public final class APIClient {
    public let server: ServerAddress
    public private(set) var token: String?

    private let session: URLSession
    private let userAgent: String

    public init(server: ServerAddress, token: String? = nil) {
        self.server = server
        self.token = token

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 120
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        self.session = URLSession(configuration: configuration)
        self.userAgent = "SimpleBlog-iOS/\(Self.appVersion) (iOS; Native)"
    }

    public func updateToken(_ token: String?) {
        self.token = token
    }

    // MARK: - 请求构造

    func makeRequest(
        path: String,
        method: String,
        query: [URLQueryItem] = [],
        body: Data? = nil
    ) throws -> URLRequest {
        var url = server.url.appendingPathComponent(path)
        if !query.isEmpty {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                throw APIError(kind: .invalidResponse, message: "无法构造请求地址")
            }
            components.queryItems = query
            guard let composed = components.url else {
                throw APIError(kind: .invalidResponse, message: "无法构造请求地址")
            }
            url = composed
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if method != "GET" {
            request.setValue(server.origin, forHTTPHeaderField: "Origin")
        }
        if let token, !token.isEmpty {
            request.setValue("console_session=\(token)", forHTTPHeaderField: "Cookie")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    // MARK: - 基础请求

    @discardableResult
    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network(Self.describeNetworkError(error))
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(kind: .invalidResponse, message: "服务器返回了无法识别的响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.serverError(from: data, status: http.statusCode)
        }
        return (data, http)
    }

    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let request = try makeRequest(path: path, method: "GET", query: query)
        let (data, _) = try await perform(request)
        return try Self.decode(data)
    }

    func post<T: Decodable, Body: Encodable>(_ path: String, body: Body) async throws -> T {
        let request = try makeRequest(path: path, method: "POST", body: try JSONEncoder().encode(body))
        let (data, _) = try await perform(request)
        return try Self.decode(data)
    }

    @discardableResult
    func postVoid<Body: Encodable>(_ path: String, body: Body) async throws -> EmptyEnvelope {
        let request = try makeRequest(path: path, method: "POST", body: try JSONEncoder().encode(body))
        let (data, _) = try await perform(request)
        if data.isEmpty { return EmptyEnvelope(ok: true) }
        return (try? Self.decode(data)) ?? EmptyEnvelope(ok: true)
    }

    // MARK: - 解析

    static func decode<T: Decodable>(_ data: Data) throws -> T {
        guard !data.isEmpty else {
            throw APIError.decoding("服务器返回了空响应")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding("响应解析失败：\(error.localizedDescription)")
        }
    }

    static func serverError(from data: Data, status: Int) -> APIError {
        var message = "请求失败（HTTP \(status)）"
        var needTotp = false
        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data) {
            if let text = envelope.error, !text.isEmpty {
                message = text
            }
            needTotp = envelope.needTotp ?? false
        } else if let text = String(data: data, encoding: .utf8), !text.isEmpty, text.count < 300 {
            message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let kind: APIError.Kind = status == 401 || status == 403 ? .unauthorized : .server
        return APIError(kind: kind, status: status, message: message, needTotp: needTotp)
    }

    static func describeNetworkError(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                return "找不到服务器，请检查域名是否正确"
            case .cannotConnectToHost:
                return "无法连接服务器，请确认后端已启动且端口可访问"
            case .timedOut:
                return "连接超时，请检查网络或服务器状态"
            case .notConnectedToInternet, .networkConnectionLost:
                return "网络不可用，请检查网络连接"
            case .secureConnectionFailed, .serverCertificateUntrusted:
                return "HTTPS 证书校验失败，请检查服务器证书"
            case .appTransportSecurityRequiresSecureConnection:
                return "系统阻止了明文 HTTP 请求"
            default:
                break
            }
        }
        return "网络请求失败：\(error.localizedDescription)"
    }

    /// 从 `Set-Cookie` 响应头里取会话 token。
    static func sessionToken(from response: HTTPURLResponse, url: URL) -> String? {
        guard let raw = response.value(forHTTPHeaderField: "Set-Cookie"), !raw.isEmpty else {
            return nil
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": raw], for: url)
        return cookies.first { $0.name == "console_session" }?.value
    }

    public static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
}
