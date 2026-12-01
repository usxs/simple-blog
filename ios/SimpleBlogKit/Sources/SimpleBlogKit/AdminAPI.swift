import Foundation

/// 管理端接口：模块元数据、站点设置、会话 / 通行密钥 / 两步验证等。
public extension APIClient {
    // MARK: - 模块

    /// GET /api/admin/modules
    func modules() async throws -> [ContentModule] {
        let envelope: ModulesEnvelope = try await get("api/admin/modules")
        return envelope.modules ?? []
    }

    /// GET /api/sync?module=…（返回原始 JSON 数组，适配任意配置型模块）
    func moduleItems(_ module: String) async throws -> [JSONValue] {
        let envelope: GenericSyncEnvelope = try await get(
            "api/sync",
            query: [URLQueryItem(name: "module", value: module)]
        )
        return envelope.data ?? []
    }

    /// GET /api/sync?module=comments（带登录态时可拿到全部评论）
    func comments() async throws -> [Comment] {
        let request = try makeRequest(
            path: "api/sync",
            method: "GET",
            query: [URLQueryItem(name: "module", value: "comments")]
        )
        let (data, _) = try await perform(request)
        struct Envelope: Decodable {
            let ok: Bool?
            let data: [Comment]?
        }
        let envelope: Envelope = try Self.decode(data)
        return envelope.data ?? []
    }

    /// POST /api/save { module, item }
    func saveModuleItem(module: String, item: JSONValue) async throws -> JSONValue? {
        struct Body: Encodable {
            let module: String
            let item: JSONValue
        }
        let envelope: GenericItemEnvelope = try await post("api/save", body: Body(module: module, item: item))
        return envelope.item
    }

    /// POST /api/delete { module, id }
    func deleteModuleItem(module: String, id: String) async throws {
        struct Body: Encodable {
            let module: String
            let id: String
        }
        let _: EmptyEnvelope = try await post("api/delete", body: Body(module: module, id: id))
    }

    // MARK: - 站点设置

    /// POST /api/admin/site（后端按字段合并，未传字段保持不变）
    func saveSite(_ site: SiteInfo) async throws -> SiteInfo {
        let request = try makeRequest(
            path: "api/admin/site",
            method: "POST",
            body: try JSONEncoder().encode(site)
        )
        let (data, _) = try await perform(request)
        let envelope: SiteEnvelope = try Self.decode(data)
        return envelope.site ?? site
    }

    // MARK: - 账号与安全

    /// GET /api/admin/overview
    func adminOverview() async throws -> AdminOverview {
        try await get("api/admin/overview")
    }

    /// POST /api/auth/change-password
    ///
    /// 成功后后端会轮换会话 token（新的 Set-Cookie），这里同步更新客户端 token 并返回新值。
    func changePassword(current: String, new: String) async throws -> String? {
        struct Body: Encodable {
            let currentPassword: String
            let newPassword: String
        }
        let request = try makeRequest(
            path: "api/auth/change-password",
            method: "POST",
            body: try JSONEncoder().encode(Body(currentPassword: current, newPassword: new))
        )
        let (data, response) = try await perform(request)
        _ = try? JSONDecoder().decode(ChangePasswordResult.self, from: data)
        if let token = Self.sessionToken(from: response, url: server.url) {
            updateToken(token)
            return token
        }
        return nil
    }

    /// POST /api/auth/change-username
    func changeUsername(password: String, username: String) async throws -> String {
        struct Body: Encodable {
            let currentPassword: String
            let username: String
        }
        let request = try makeRequest(
            path: "api/auth/change-username",
            method: "POST",
            body: try JSONEncoder().encode(Body(currentPassword: password, username: username))
        )
        let (data, _) = try await perform(request)
        let result: ChangePasswordResult = try Self.decode(data)
        return result.username ?? username
    }

    /// GET /api/auth/passkeys
    func passkeys() async throws -> PasskeyList {
        try await get("api/auth/passkeys")
    }

    /// POST /api/auth/passkey/delete
    func deletePasskey(id: String, password: String) async throws {
        struct Body: Encodable {
            let id: String
            let currentPassword: String
        }
        let _: EmptyEnvelope = try await post("api/auth/passkey/delete", body: Body(id: id, currentPassword: password))
    }

    /// POST /api/auth/totp/setup
    func totpSetup(password: String) async throws -> TotpSetup {
        struct Body: Encodable {
            let currentPassword: String
        }
        return try await post("api/auth/totp/setup", body: Body(currentPassword: password))
    }

    /// POST /api/auth/totp/enable
    func totpEnable(code: String) async throws -> [String] {
        struct Body: Encodable {
            let code: String
        }
        let envelope: BackupCodes = try await post("api/auth/totp/enable", body: Body(code: code))
        return envelope.backupCodes ?? []
    }

    /// POST /api/auth/totp/disable
    func totpDisable(password: String) async throws {
        struct Body: Encodable {
            let currentPassword: String
        }
        let _: EmptyEnvelope = try await post("api/auth/totp/disable", body: Body(currentPassword: password))
    }

    /// POST /api/auth/backup-codes
    func regenerateBackupCodes(password: String) async throws -> [String] {
        struct Body: Encodable {
            let currentPassword: String
        }
        let envelope: BackupCodes = try await post("api/auth/backup-codes", body: Body(currentPassword: password))
        return envelope.backupCodes ?? []
    }

    /// GET /api/auth/sessions
    func sessions() async throws -> SessionOverview {
        try await get("api/auth/sessions")
    }

    /// POST /api/auth/sessions/revoke { id }
    func revokeSession(id: String) async throws -> SessionOverview {
        struct Body: Encodable {
            let id: String
        }
        return try await post("api/auth/sessions/revoke", body: Body(id: id))
    }

    /// POST /api/auth/sessions/revoke-others
    func revokeOtherSessions() async throws -> Int {
        struct Empty: Encodable {}
        let request = try makeRequest(
            path: "api/auth/sessions/revoke-others",
            method: "POST",
            body: try JSONEncoder().encode(Empty())
        )
        let (data, _) = try await perform(request)
        struct Envelope: Decodable {
            let ok: Bool?
            let revoked: Int?
        }
        let envelope: Envelope = try Self.decode(data)
        return envelope.revoked ?? 0
    }

    /// POST /api/auth/sessions/rename { id, label }
    func renameSession(id: String, label: String) async throws -> SessionOverview {
        struct Body: Encodable {
            let id: String
            let label: String
        }
        return try await post("api/auth/sessions/rename", body: Body(id: id, label: label))
    }

    /// POST /api/auth/sessions/block { id, scope, note }
    func blockSession(id: String, scope: String, note: String) async throws -> SessionOverview {
        struct Body: Encodable {
            let id: String
            let scope: String
            let note: String
        }
        return try await post("api/auth/sessions/block", body: Body(id: id, scope: scope, note: note))
    }
}


public extension APIClient {

// MARK: - 友链

/// GET /api/admin/links → 全部友链 + 统计
public func links() async throws -> (items: [LinkItem], overview: LinksOverview?) {
    let envelope: LinksEnvelope = try await get("api/admin/links")
    return (envelope.items ?? [], envelope.overview)
}

/// POST /api/admin/links/{create|update|approve|reject|delete}
public func saveLink(action: String, body: [String: JSONValue]) async throws -> ([LinkItem], LinksOverview?) {
    let envelope: LinksEnvelope = try await post("api/admin/links/\(action)", body: body)
    return (envelope.items ?? [], envelope.overview)
}

/// 新建友链：直接上线
public func createLink(name: String, url: String, icon: String?, note: String?, email: String?) async throws -> ([LinkItem], LinksOverview?) {
    var body: [String: JSONValue] = ["name": .string(name), "url": .string(url)]
    if let icon, !icon.isEmpty { body["icon"] = .string(icon) }
    if let note, !note.isEmpty { body["note"] = .string(note) }
    if let email, !email.isEmpty { body["email"] = .string(email) }
    return try await saveLink(action: "create", body: body)
}

/// 更新友链字段
public func updateLink(id: String, patch: [String: JSONValue]) async throws -> ([LinkItem], LinksOverview?) {
    try await saveLink(action: "update", body: ["id": .string(id), "patch": .object(patch)])
}

/// 审核通过 / 驳回
public func reviewLink(id: String, approve: Bool, rejectReason: String? = nil) async throws -> ([LinkItem], LinksOverview?) {
    var body: [String: JSONValue] = ["id": .string(id)]
    if let rejectReason, !approve { body["rejectReason"] = .string(rejectReason) }
    return try await saveLink(action: approve ? "approve" : "reject", body: body)
}

/// 删除友链
public func deleteLink(id: String) async throws -> ([LinkItem], LinksOverview?) {
    try await saveLink(action: "delete", body: ["id": .string(id)])
}

// MARK: - 探针

/// GET /api/probe-servers
public func probeServers() async throws -> ProbeServers {
    try await get("api/probe-servers")
}

/// POST /api/probe-now（触发一次探测）
public func runProbe() async throws {
    struct Empty: Encodable {}
    let _: EmptyEnvelope = try await post("api/probe-now", body: Empty())
}

// MARK: - 文章编辑器（与 Web 后台一致）

/// POST /api/save { module: "posts", item } —— 按 Web 后台的字段原样提交
public func savePostItem(_ item: [String: JSONValue]) async throws -> SaveResult {
    struct Body: Encodable {
        let module: String
        let item: [String: JSONValue]
    }
    let envelope: SaveEnvelope = try await post("api/save", body: Body(module: "posts", item: item))
    return SaveResult(item: envelope.item, posts: envelope.data, version: envelope.version)
}

/// POST /api/admin/post/unlock { id, password } → 解密后的正文
public func unlockPost(id: String, password: String) async throws -> String {
    struct Body: Encodable {
        let id: String
        let password: String
    }
    struct Envelope: Decodable { let content: String? }
    let envelope: Envelope = try await post("api/admin/post/unlock", body: Body(id: id, password: password))
    return envelope.content ?? ""
}

/// POST /api/admin/unlock-fragment { payload, password } → 解密后的片段
public func unlockFragment(payload: String, password: String) async throws -> String {
    struct Body: Encodable {
        let payload: String
        let password: String
    }
    struct Envelope: Decodable { let content: String? }
    let envelope: Envelope = try await post("api/admin/unlock-fragment", body: Body(payload: payload, password: password))
    return envelope.content ?? ""
}
}
