import Foundation

// MARK: - 站点

public struct SiteInfo: Codable, Hashable, Sendable {
    public var name: String?
    public var title: String?
    public var subtitle: String?
    public var avatarText: String?

    public init(name: String? = nil, title: String? = nil, subtitle: String? = nil, avatarText: String? = nil) {
        self.name = name
        self.title = title
        self.subtitle = subtitle
        self.avatarText = avatarText
    }
}

struct SiteEnvelope: Decodable {
    let ok: Bool?
    let site: SiteInfo?
}

// MARK: - 文章

public struct Post: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var date: String?
    public var tag: String?
    public var tags: [String]?
    public var hidden: Bool?
    public var content: String?
    public var mtime: Double?
    public var locked: Bool?
    public var enc: Bool?

    public init(
        id: String,
        title: String,
        date: String? = nil,
        tag: String? = nil,
        tags: [String]? = nil,
        hidden: Bool? = nil,
        content: String? = nil,
        mtime: Double? = nil,
        locked: Bool? = nil,
        enc: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.tag = tag
        self.tags = tags
        self.hidden = hidden
        self.content = content
        self.mtime = mtime
        self.locked = locked
        self.enc = enc
    }

    public var isHidden: Bool { hidden ?? false }

    public var allTags: [String] {
        if let tags, !tags.isEmpty { return tags }
        if let tag, !tag.isEmpty { return [tag] }
        return []
    }

    /// 列表摘要：取正文第一段纯文本。
    public var summary: String {
        guard let content else { return "" }
        let text = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.isEmpty && !trimmed.hasPrefix("#") && !trimmed.hasPrefix("```") && !trimmed.hasPrefix("![")
            } ?? ""
        var plain = String(text)
        plain = plain.replacingOccurrences(of: "**", with: "")
        plain = plain.replacingOccurrences(of: "`", with: "")
        if plain.count > 90 {
            plain = String(plain.prefix(90)) + "…"
        }
        return plain
    }
}

struct SyncEnvelope: Decodable {
    let ok: Bool?
    let version: String?
    let data: [Post]
}

public struct PostDraft: Encodable, Sendable {
    public var id: String?
    public var title: String
    public var content: String
    public var tags: [String]
    public var hidden: Bool
    public var date: String?

    public init(id: String? = nil, title: String, content: String, tags: [String] = [], hidden: Bool = false, date: String? = nil) {
        self.id = id
        self.title = title
        self.content = content
        self.tags = tags
        self.hidden = hidden
        self.date = date
    }
}

struct SaveEnvelope: Decodable {
    let ok: Bool?
    let item: Post?
    let data: [Post]?
    let version: String?
}

struct DeleteEnvelope: Decodable {
    let ok: Bool?
}

// MARK: - 上传

public struct UploadResult: Decodable, Sendable {
    public var ok: Bool?
    public var converted: Bool?
    public var filename: String?
    public var url: String?
    public var relativeUrl: String?
    public var markdown: String?

    public var absoluteURL: URL? {
        guard let url, !url.isEmpty else { return nil }
        return URL(string: url)
    }
}

// MARK: - 认证

public struct AuthStatus: Decodable, Sendable {
    public var ok: Bool?
    public var authed: Bool
    public var setupNeeded: Bool?
    public var dataWritable: Bool?
    public var username: String?
}

public struct LoginResult: Sendable {
    public let username: String
    public let token: String
}

struct LoginEnvelope: Decodable {
    let ok: Bool?
    let username: String?
    let needTotp: Bool?
}

struct AppExchangeEnvelope: Decodable {
    let ok: Bool?
    let username: String?
    let token: String?
}

struct OverviewEnvelope: Decodable {
    let ok: Bool?
    let version: String?
    let username: String?
}

// MARK: - 通用

struct ErrorEnvelope: Decodable {
    let ok: Bool?
    let error: String?
    let needTotp: Bool?
}

struct EmptyEnvelope: Decodable {
    let ok: Bool?
}

/// 编码任意 Encodable（用于把值塞进 `[String: Any]` 风格的请求体）。
struct AnyEncodable: Encodable {
    private let encodeClosure: (Encoder) throws -> Void

    init<T: Encodable>(_ value: T) {
        encodeClosure = { encoder in
            var container = encoder.singleValueContainer()
            try container.encode(value)
        }
    }

    func encode(to encoder: Encoder) throws {
        try encodeClosure(encoder)
    }
}
