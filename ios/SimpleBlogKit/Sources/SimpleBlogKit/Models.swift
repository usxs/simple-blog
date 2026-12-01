import Foundation

// MARK: - 站点

public struct SiteModule: Codable, Hashable, Sendable {
    public var enabled: Bool?
    public var name: String?
    public var icon: String?
    public var route: String?

    public init(enabled: Bool? = nil, name: String? = nil, icon: String? = nil, route: String? = nil) {
        self.enabled = enabled
        self.name = name
        self.icon = icon
        self.route = route
    }
}

public struct SiteFooter: Codable, Hashable, Sendable {
    public var copyright: Bool?
    public var icpText: String?
    public var policeText: String?
    public var moeText: String?
    public var extra: String?

    public init(copyright: Bool? = nil, icpText: String? = nil, policeText: String? = nil, moeText: String? = nil, extra: String? = nil) {
        self.copyright = copyright
        self.icpText = icpText
        self.policeText = policeText
        self.moeText = moeText
        self.extra = extra
    }
}

public struct SiteSocials: Codable, Hashable, Sendable {
    public var github: String?
    public var x: String?
    public var telegram: String?
    public var email: String?

    public init(github: String? = nil, x: String? = nil, telegram: String? = nil, email: String? = nil) {
        self.github = github
        self.x = x
        self.telegram = telegram
        self.email = email
    }
}

public struct SiteInfo: Codable, Hashable, Sendable {
    public var name: String?
    public var title: String?
    public var subtitle: String?
    public var avatarText: String?
    public var modules: [String: SiteModule]?
    public var order: [String]?
    public var footer: SiteFooter?
    public var socials: SiteSocials?
    public var whitelist: [String]?
    public var whitelistEnabled: Bool?
    public var adminPath: String?

    public init(
        name: String? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        avatarText: String? = nil,
        modules: [String: SiteModule]? = nil,
        order: [String]? = nil,
        footer: SiteFooter? = nil,
        socials: SiteSocials? = nil,
        whitelist: [String]? = nil,
        whitelistEnabled: Bool? = nil,
        adminPath: String? = nil
    ) {
        self.name = name
        self.title = title
        self.subtitle = subtitle
        self.avatarText = avatarText
        self.modules = modules
        self.order = order
        self.footer = footer
        self.socials = socials
        self.whitelist = whitelist
        self.whitelistEnabled = whitelistEnabled
        self.adminPath = adminPath
    }

    /// 某个栏目的显示名（回退到默认值）。
    public func moduleName(_ key: String, fallback: String) -> String {
        if let name = modules?[key]?.name, !name.isEmpty { return name }
        return fallback
    }

    public func moduleEnabled(_ key: String, fallback: Bool = true) -> Bool {
        modules?[key]?.enabled ?? fallback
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
    public var pinned: Bool?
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
        pinned: Bool? = nil,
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
        self.pinned = pinned
        self.content = content
        self.mtime = mtime
        self.locked = locked
        self.enc = enc
    }

    public var isHidden: Bool { hidden ?? false }

    public var isPinned: Bool { pinned ?? false }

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
    public var pinned: Bool
    public var date: String?

    public init(id: String? = nil, title: String, content: String, tags: [String] = [], hidden: Bool = false, pinned: Bool = false, date: String? = nil) {
        self.id = id
        self.title = title
        self.content = content
        self.tags = tags
        self.hidden = hidden
        self.pinned = pinned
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

// MARK: - 模块元数据（App 端的管理目录）

public struct ModuleField: Codable, Hashable, Sendable {
    public var key: String
    public var label: String
    public var type: String
    public var required: Bool?
    public var placeholder: String?

    public init(key: String, label: String, type: String, required: Bool? = nil, placeholder: String? = nil) {
        self.key = key
        self.label = label
        self.type = type
        self.required = required
        self.placeholder = placeholder
    }
}

public struct ContentModule: Codable, Hashable, Sendable, Identifiable {
    public var key: String
    public var label: String
    public var kind: String
    public var icon: String?
    public var count: Int?
    public var singleton: Bool?
    public var fields: [ModuleField]?

    public var id: String { key }

    public init(key: String, label: String, kind: String, icon: String? = nil, count: Int? = nil, singleton: Bool? = nil, fields: [ModuleField]? = nil) {
        self.key = key
        self.label = label
        self.kind = kind
        self.icon = icon
        self.count = count
        self.singleton = singleton
        self.fields = fields
    }

    public var isComment: Bool { kind == "comment" }
    public var isPost: Bool { kind == "post" }
    public var isMoment: Bool { kind == "moment" }
    public var isConfig: Bool { kind == "config" }
}

struct ModulesEnvelope: Decodable {
    let ok: Bool?
    let modules: [ContentModule]?
}

struct GenericSyncEnvelope: Decodable {
    let ok: Bool?
    let version: String?
    let data: [JSONValue]?
}

struct GenericItemEnvelope: Decodable {
    let ok: Bool?
    let item: JSONValue?
    let data: [JSONValue]?
    let version: String?
}

// MARK: - 评论

public struct Comment: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var postId: String?
    public var postTitle: String?
    public var targetId: String?
    public var kind: String?
    public var parentId: String?
    public var parentAuthor: String?
    public var author: String?
    public var date: String?
    public var mtime: Double?
    public var content: String?
    public var status: String?
    public var isAdmin: Bool?
    public var replyContent: String?
    public var replyAuthor: String?
    public var replyDate: String?
    public var isAdminReply: Bool?

    public var isPending: Bool { status == "pending" }
    public var isApproved: Bool { status == "approved" }
    public var targetLabel: String {
        if let postTitle, !postTitle.isEmpty { return postTitle }
        return postId ?? ""
    }
}

// MARK: - 会话与安全

public struct SessionDevice: Codable, Hashable, Sendable {
    public var type: String?
    public var typeLabel: String?
    public var os: String?
    public var browser: String?
    public var model: String?
    public var label: String?
}

public struct SessionInfo: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var short: String?
    public var current: Bool?
    public var status: String?
    public var label: String?
    public var ip: String?
    public var ua: String?
    public var device: SessionDevice?
    public var createdAt: Double?
    public var lastSeenAt: Double?
    public var endedAt: Double?
    public var reason: String?
    public var expiresAt: Double?
    public var durationMs: Double?

    public var isCurrent: Bool { current ?? false }
    public var deviceLabel: String {
        if let label = device?.label, !label.isEmpty { return label }
        if let label, !label.isEmpty { return label }
        return device?.typeLabel ?? "未知设备"
    }
}

public struct PasskeyInfo: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String?
    public var createdAt: Double?
    public var lastUsedAt: Double?
    public var counter: Double?

    public var displayName: String { label ?? "通行密钥" }
}

public struct SessionOverview: Decodable, Sendable {
    public var ok: Bool?
    public var sessions: [SessionInfo]?
    public var history: [SessionInfo]?
    public var blocked: [JSONValue]?
    public var dataWritable: Bool?
    public var version: String?
}

public struct PasskeyList: Decodable, Sendable {
    public var ok: Bool?
    public var passkeys: [PasskeyInfo]?
    public var totpEnabled: Bool?
}

public struct TotpState: Decodable, Sendable {
    public var enabled: Bool?
    public var backupCount: Double?
}

public struct AdminOverview: Decodable, Sendable {
    public var ok: Bool?
    public var username: String?
    public var version: String?
    public var dataWritable: Bool?
    public var totp: TotpState?
    public var passkeys: [PasskeyInfo]?
}

public struct TotpSetup: Decodable, Sendable {
    public var ok: Bool?
    public var secret: String?
    public var otpauth: String?
    public var issuer: String?
    public var account: String?
}

public struct BackupCodes: Decodable, Sendable {
    public var ok: Bool?
    public var backupCodes: [String]?
}

public struct ChangePasswordResult: Decodable, Sendable {
    public var ok: Bool?
    public var username: String?
}

// MARK: - 友链

public struct LinkItem: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String?
    public var url: String?
    public var icon: String?
    public var note: String?
    public var initial: String?
    public var email: String?
    public var status: String?
    public var rejectReason: String?
    public var ip: String?
    public var createdAt: Double?
    public var updatedAt: Double?
    public var reviewedAt: Double?

    public var displayName: String {
        if let name, !name.isEmpty { return name }
        if let url, !url.isEmpty { return url }
        return "友链"
    }

    public var statusText: String {
        switch status ?? "pending" {
        case "approved": return "已上线"
        case "rejected": return "已驳回"
        default: return "待审核"
        }
    }

    public var isPending: Bool { (status ?? "pending") == "pending" }
}

public struct LinksOverview: Decodable, Hashable, Sendable {
    public var count: LinksCount?
    public var total: Int?
}

public struct LinksCount: Decodable, Hashable, Sendable {
    public var pending: Int?
    public var approved: Int?
    public var rejected: Int?
}

struct LinksEnvelope: Decodable {
    let ok: Bool?
    let items: [LinkItem]?
    let overview: LinksOverview?
}

// MARK: - 探针

public struct ProbeServers: Decodable, Sendable {
    public var ok: Bool?
    public var enabled: Bool?
    public var provider: String?
    public var label: String?
    public var panelUrl: String?
    public var servers: [JSONValue]?
    public var stats: JSONValue?
    public var probe: JSONValue?
}
