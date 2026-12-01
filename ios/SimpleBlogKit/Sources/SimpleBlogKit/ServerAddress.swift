import Foundation

/// 后端地址：只接受 http/https 的根地址（后端所有接口都挂在 `/api/*` 绝对路径下）。
public struct ServerAddress: Hashable, Sendable {
    public let url: URL

    public init?(raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = "https://" + text
        }
        guard var components = URLComponents(string: text) else { return nil }
        components.scheme = components.scheme?.lowercased()

        guard let scheme = components.scheme, scheme == "http" || scheme == "https" else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        guard components.query == nil, components.fragment == nil, components.user == nil, components.password == nil else { return nil }

        // 后端反代必须挂在域名根路径；`/blog` 之类的子路径会破坏 /api、/img 的绝对地址。
        let path = components.path
        guard path.isEmpty || path == "/" else { return nil }

        components.path = ""
        guard let url = components.url else { return nil }
        self.url = url
    }

    /// 不带末尾斜杠的展示形式，例如 `https://blog.example.com`。
    public var display: String {
        var text = url.absoluteString
        if text.hasSuffix("/") {
            text.removeLast()
        }
        return text
    }

    /// 请求头 Origin 使用，例如 `https://blog.example.com`。
    public var origin: String { display }

    public var isSecure: Bool { url.scheme == "https" }
}
