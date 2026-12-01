import Foundation
import SwiftUI
import SimpleBlogKit

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case launching
        case setup
        case login
        case ready
    }

    @Published private(set) var phase: Phase = .launching
    @Published private(set) var server: ServerAddress?
    @Published private(set) var site = SiteInfo()
    @Published private(set) var username = ""
    @Published private(set) var backendVersion: String?
    @Published private(set) var passkeySupported = false
    @Published private(set) var posts: [Post] = []
    @Published private(set) var modules: [ContentModule] = []
    @Published private(set) var moduleItems: [String: [JSONValue]] = [:]
    @Published private(set) var comments: [Comment] = []
    @Published private(set) var links: [LinkItem] = []
    @Published private(set) var linkOverview: LinksOverview?
    @Published private(set) var probeInfo: ProbeServers?
    @Published private(set) var isLoadingLinks = false
    @Published private(set) var isLoadingProbe = false
    @Published private(set) var sessions: SessionOverview?
    @Published private(set) var passkeys: [PasskeyInfo] = []
    @Published private(set) var totpEnabled = false
    @Published private(set) var isLoadingPosts = false
    @Published private(set) var isLoadingModule = false
    @Published var errorMessage: String?
    @Published var toast: String?
    @Published var activeModule: String = "posts"
    @Published var searchText = ""

    private(set) var client: APIClient?
    private let keychain = KeychainSessionStore.shared
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let server = "simpleblog.server"
        static let username = "simpleblog.username"
        static let recentServers = "simpleblog.recentServers"
        static let activeModule = "simpleblog.activeModule"
    }

    var serverDisplay: String { server?.display ?? "" }
    var recentServers: [String] { defaults.stringArray(forKey: Keys.recentServers) ?? [] }

    var activeModuleInfo: ContentModule? {
        modules.first { $0.key == activeModule }
    }

    func module(_ key: String) -> ContentModule? {
        modules.first { $0.key == key }
    }

    // MARK: - 启动

    func bootstrap() async {
        guard phase == .launching else { return }
        guard let raw = defaults.string(forKey: Keys.server), let address = ServerAddress(raw: raw) else {
            phase = .setup
            return
        }
        server = address
        username = defaults.string(forKey: Keys.username) ?? ""

        let api = APIClient(server: address, token: keychain.token(for: address.display))
        client = api

        do {
            let status = try await api.authStatus()
            if status.authed {
                username = status.username ?? username
                await loadAll()
                phase = .ready
            } else {
                phase = .login
                await probePasskey()
            }
        } catch {
            errorMessage = error.localizedDescription
            phase = .setup
        }
    }

    // MARK: - 服务器与登录

    /// 连接服务器：校验地址与站点接口，然后按登录状态进入登录页或首页。
    func connect(rawAddress: String) async throws {
        guard let address = ServerAddress(raw: rawAddress) else {
            throw APIError(kind: .invalidResponse, message: "地址格式不正确，请填写形如 https://blog.example.com 的域名")
        }

        let api = APIClient(server: address, token: keychain.token(for: address.display))
        let info = try await api.siteInfo()
        let status = try await api.authStatus()

        server = address
        client = api
        site = info
        defaults.set(address.display, forKey: Keys.server)
        rememberRecent(address)

        if status.authed {
            username = status.username ?? ""
            defaults.set(username, forKey: Keys.username)
            await loadAll()
            phase = .ready
        } else {
            username = status.username ?? username
            phase = .login
            await probePasskey()
        }
    }

    func login(username: String, password: String, totpCode: String?) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        let result = try await client.login(username: username, password: password, totpCode: totpCode)
        keychain.save(result.token, for: client.server.display)
        defaults.set(result.username, forKey: Keys.username)
        defaults.set(client.server.display, forKey: Keys.server)
        self.username = result.username
        await loadAll()
        phase = .ready
    }

    /// 打开后端中转页，用通行密钥登录后取回一次性 code 并换成本机会话。
    func loginWithPasskey() async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }

        #if os(iOS)
        let state = UUID().uuidString
        guard let url = client.appLoginURL(state: state) else {
            throw APIError(kind: .invalidResponse, message: "无法生成登录地址")
        }
        let callback = try await PasskeyLoginSession.shared.start(url: url, scheme: "simpleblog")
        guard let components = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              let items = components.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value,
              items.first(where: { $0.name == "state" })?.value == state
        else {
            throw APIError(kind: .server, message: "登录回调缺少有效凭证，请重试")
        }
        let result = try await client.exchangeAppLoginCode(code)
        keychain.save(result.token, for: client.server.display)
        defaults.set(result.username, forKey: Keys.username)
        defaults.set(client.server.display, forKey: Keys.server)
        username = result.username
        await loadAll()
        phase = .ready
        #else
        throw APIError(kind: .server, message: "通行密钥登录仅支持 iOS")
        #endif
    }

    func probePasskey() async {
        guard let client else { return }
        passkeySupported = await client.appLoginSupported()
    }

    func logout() async {
        if let client {
            try? await client.logout()
        }
        if let server {
            keychain.delete(for: server.display)
        }
        client?.updateToken(nil)
        resetContent()
        username = ""
        defaults.removeObject(forKey: Keys.username)
        phase = .login
        await probePasskey()
    }

    func changeServer() {
        client = nil
        server = nil
        site = SiteInfo()
        resetContent()
        username = ""
        errorMessage = nil
        defaults.removeObject(forKey: Keys.server)
        phase = .setup
    }

    private func resetContent() {
        posts = []
        modules = []
        moduleItems = [:]
        comments = []
        sessions = nil
        passkeys = []
        totpEnabled = false
        backendVersion = nil
        searchText = ""
    }

    // MARK: - 加载

    func loadAll() async {
        await loadSite()
        await loadModules()
        await loadPosts()
        await loadSecurity()
        await loadLinks()
        await loadProbe()
    }

    func loadSite() async {
        guard let client else { return }
        do {
            site = try await client.siteInfo()
        } catch {
            errorMessage = error.localizedDescription
        }
        backendVersion = await client.serverVersion()
    }

    func loadModules() async {
        guard let client else { return }
        do {
            modules = try await client.modules()
            if modules.contains(where: { $0.key == activeModule }) == false {
                activeModule = modules.first?.key ?? "posts"
            }
            if let stored = defaults.string(forKey: Keys.activeModule),
               modules.contains(where: { $0.key == stored }) {
                activeModule = stored
            }
        } catch {
            // 老版本后端没有 /api/admin/modules 时退回内置目录
            modules = Self.fallbackModules
        }
    }

    func loadPosts() async {
        guard let client else { return }
        isLoadingPosts = true
        defer { isLoadingPosts = false }
        do {
            let page = try await client.fetchPosts()
            posts = page.posts.sorted { lhs, rhs in
                let leftDate = lhs.date ?? ""
                let rightDate = rhs.date ?? ""
                if leftDate != rightDate { return leftDate > rightDate }
                return (lhs.mtime ?? 0) > (rhs.mtime ?? 0)
            }
            errorMessage = nil
        } catch {
            handle(error)
        }
    }

    func loadModule(_ key: String) async {
        guard let client else { return }
        isLoadingModule = true
        defer { isLoadingModule = false }
        do {
            if key == "comments" {
                comments = try await client.comments()
            } else if key == "posts" {
                await loadPosts()
            } else {
                moduleItems[key] = try await client.moduleItems(key)
            }
        } catch {
            handle(error)
        }
    }

    // MARK: - 友链 / 探针

    func loadLinks() async {
        guard let client else { return }
        isLoadingLinks = true
        defer { isLoadingLinks = false }
        do {
            let result = try await client.links()
            links = result.items
            linkOverview = result.overview
        } catch {
            handle(error)
        }
    }

    func createLink(name: String, url: String, icon: String?, note: String?, email: String?) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        let result = try await client.createLink(name: name, url: url, icon: icon, note: note, email: email)
        links = result.0
        linkOverview = result.1
        await refreshCounts()
    }

    func updateLink(id: String, patch: [String: JSONValue]) async throws {
        guard let client else { return }
        let result = try await client.updateLink(id: id, patch: patch)
        links = result.0
        linkOverview = result.1
    }

    func reviewLink(_ link: LinkItem, approve: Bool, rejectReason: String? = nil) async throws {
        guard let client else { return }
        let result = try await client.reviewLink(id: link.id, approve: approve, rejectReason: rejectReason)
        links = result.0
        linkOverview = result.1
        await refreshCounts()
    }

    func deleteLink(_ link: LinkItem) async throws {
        guard let client else { return }
        let result = try await client.deleteLink(id: link.id)
        links = result.0
        linkOverview = result.1
        await refreshCounts()
    }

    func loadProbe() async {
        guard let client else { return }
        isLoadingProbe = true
        defer { isLoadingProbe = false }
        do {
            probeInfo = try await client.probeServers()
        } catch {
            handle(error)
        }
    }

    func runProbe() async throws {
        guard let client else { return }
        try await client.runProbe()
        await loadProbe()
    }

    // MARK: - 模块计数（设置页 / 工作台用）

    func moduleCount(for key: String) -> Int? {
        switch key {
        case "posts": return posts.count
        case "comments": return comments.count
        case "links": return links.count
        case "probe": return probeInfo?.servers?.count
        default:
            if let items = moduleItems[key] { return items.count }
            return modules.first { $0.key == key }?.count
        }
    }

    struct SiteModuleEntry: Identifiable {
        let key: String
        let module: SiteModule
        var id: String { key }
    }

    /// 按站点 order 排序的模块（含 home / links / probe 等非内容模块）。
    var siteModuleEntries: [SiteModuleEntry] {
        let order = site.order ?? ["home", "posts", "moments", "links", "tools", "probe", "status", "quirky"]
        let known = Set(order)
        let extra = (site.modules ?? [:]).keys.filter { !known.contains($0) }.sorted()
        return (order + extra).compactMap { key in
            guard let module = site.modules?[key] else { return nil }
            return SiteModuleEntry(key: key, module: module)
        }
    }

    func siteModuleTitle(_ key: String) -> String {
        if let module = module(key) { return module.label }
        switch key {
        case "home": return "首页"
        case "links": return "友链"
        case "probe": return "探针"
        default: return key
        }
    }

    func siteModuleIcon(_ key: String) -> String {
        if let icon = site.modules?[key]?.icon, !icon.isEmpty { return moduleSymbol(icon) }
        if let icon = module(key)?.icon, !icon.isEmpty { return moduleSymbol(icon) }
        switch key {
        case "home": return "house"
        case "links": return "link"
        case "probe": return "dot.radiowaves.left.and.right"
        default: return "square.grid.2x2"
        }
    }

    func selectModule(_ key: String) {
        guard key != activeModule else { return }
        activeModule = key
        searchText = ""
        defaults.set(key, forKey: Keys.activeModule)
        Task {
            if key == "links" { await loadLinks() }
            else if key == "probe" { await loadProbe() }
            else { await loadModule(key) }
        }
    }

    func refreshActive() async {
        await loadModule(activeModule)
        if let updated = try? await client?.modules() {
            modules = updated
        }
    }

    // MARK: - 内容写入

    func save(_ draft: PostDraft) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        _ = try await client.savePost(draft)
        await loadPosts()
        await refreshCounts()
    }

    /// 按 Web 后台的字段原样保存文章（支持自定义 ID、日期、加密口令）。
    func savePostItem(_ item: [String: JSONValue]) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        _ = try await client.savePostItem(item)
        await loadPosts()
        await refreshCounts()
    }

    /// 解锁整篇加密文章，返回明文正文。
    func unlockPost(id: String, password: String) async throws -> String {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        return try await client.unlockPost(id: id, password: password)
    }

    /// 解除正文里的一个 :::locked 片段，返回明文。
    func unlockFragment(payload: String, password: String) async throws -> String {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        return try await client.unlockFragment(payload: payload, password: password)
    }

    func delete(_ post: Post) async throws {
        guard let client else { return }
        try await client.deletePost(id: post.id)
        await loadPosts()
        await refreshCounts()
    }

    func saveModuleItem(module: String, item: JSONValue) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        _ = try await client.saveModuleItem(module: module, item: item)
        await loadModule(module)
        await refreshCounts()
    }

    func deleteModuleItem(module: String, id: String) async throws {
        guard let client else { return }
        try await client.deleteModuleItem(module: module, id: id)
        await loadModule(module)
        await refreshCounts()
    }

    func moderateComment(_ comment: Comment, status: String, replyAuthor: String?, replyContent: String?) async throws {
        var payload: [String: JSONValue] = [
            "id": .string(comment.id),
            "postId": .string(comment.postId ?? ""),
            "status": .string(status),
        ]
        if let replyAuthor, !replyAuthor.isEmpty {
            payload["replyAuthor"] = .string(replyAuthor)
        }
        if let replyContent {
            payload["replyContent"] = .string(replyContent)
        }
        try await saveModuleItem(module: "comments", item: .object(payload))
    }

    func uploadImage(data: Data, filename: String) async throws -> String {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        let result = try await client.uploadImage(data: data, filename: filename)
        return result.markdown ?? "![](\(result.url ?? ""))"
    }

    private func refreshCounts() async {
        if let updated = try? await client?.modules() {
            modules = updated
        }
    }

    // MARK: - 站点设置

    func saveSite(_ updated: SiteInfo) async throws {
        guard let client else { return }
        site = try await client.saveSite(updated)
        toast = "站点设置已保存"
    }

    // MARK: - 账号与安全

    func loadSecurity() async {
        guard let client else { return }
        if let list = try? await client.passkeys() {
            passkeys = list.passkeys ?? []
            totpEnabled = list.totpEnabled ?? false
        }
        sessions = try? await client.sessions()
    }

    func changePassword(current: String, new: String) async throws {
        guard let client, let server else { return }
        if let token = try await client.changePassword(current: current, new: new) {
            keychain.save(token, for: server.display)
        }
        toast = "密码已更新，其他设备需要重新登录"
    }

    func changeUsername(password: String, newUsername: String) async throws {
        guard let client else { return }
        username = try await client.changeUsername(password: password, username: newUsername)
        defaults.set(username, forKey: Keys.username)
        toast = "用户名已更新"
    }

    func totpSetup(password: String) async throws -> TotpSetup {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        return try await client.totpSetup(password: password)
    }

    func totpEnable(code: String) async throws -> [String] {
        guard let client else { return [] }
        let codes = try await client.totpEnable(code: code)
        totpEnabled = true
        await loadSecurity()
        return codes
    }

    func totpDisable(password: String) async throws {
        guard let client else { return }
        try await client.totpDisable(password: password)
        totpEnabled = false
        await loadSecurity()
        toast = "两步验证已关闭"
    }

    func regenerateBackupCodes(password: String) async throws -> [String] {
        guard let client else { return [] }
        return try await client.regenerateBackupCodes(password: password)
    }

    func deletePasskey(_ passkey: PasskeyInfo, password: String) async throws {
        guard let client else { return }
        try await client.deletePasskey(id: passkey.id, password: password)
        await loadSecurity()
        toast = "通行密钥已删除"
    }

    func revokeSession(_ session: SessionInfo) async throws {
        guard let client else { return }
        sessions = try await client.revokeSession(id: session.id)
        toast = "已下线该设备"
    }

    @discardableResult
    func revokeOtherSessions() async throws -> Int {
        guard let client else { return 0 }
        let count = try await client.revokeOtherSessions()
        await loadSecurity()
        toast = "已下线 \(count) 个其他设备"
        return count
    }

    func renameSession(_ session: SessionInfo, label: String) async throws {
        guard let client else { return }
        sessions = try await client.renameSession(id: session.id, label: label)
    }

    func blockSession(_ session: SessionInfo, scope: String, note: String) async throws {
        guard let client else { return }
        sessions = try await client.blockSession(id: session.id, scope: scope, note: note)
        toast = "已封禁该会话"
    }

    // MARK: - 工具

    func handle(_ error: Error) {
        if let apiError = error as? APIError {
            if apiError.kind == .unauthorized {
                errorMessage = "登录已过期，请重新登录"
                phase = .login
                Task { await probePasskey() }
            } else {
                errorMessage = apiError.message
            }
        } else {
            errorMessage = error.localizedDescription
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func showToast(_ text: String) {
        toast = text
    }

    private func rememberRecent(_ address: ServerAddress) {
        var list = recentServers.filter { $0 != address.display }
        list.insert(address.display, at: 0)
        defaults.set(Array(list.prefix(5)), forKey: Keys.recentServers)
    }

    static let fallbackModules: [ContentModule] = [
        ContentModule(key: "posts", label: "文章", kind: "post", icon: "book", fields: []),
        ContentModule(key: "moments", label: "瞬间", kind: "moment", icon: "message", fields: []),
        ContentModule(key: "comments", label: "评论", kind: "comment", icon: "bubble.left.and.bubble.right", fields: []),
        ContentModule(key: "tools", label: "工具", kind: "config", icon: "wrench", fields: []),
        ContentModule(key: "status", label: "状态", kind: "config", icon: "activity", fields: []),
        ContentModule(key: "quirky", label: "奇奇怪怪", kind: "config", icon: "heart", fields: []),
    ]
}
