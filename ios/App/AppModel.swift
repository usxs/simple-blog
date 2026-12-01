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
    @Published private(set) var posts: [Post] = []
    @Published private(set) var isLoadingPosts = false
    @Published private(set) var backendVersion: String?
    @Published private(set) var passkeySupported = false
    @Published var errorMessage: String?

    private(set) var client: APIClient?
    private let keychain = KeychainSessionStore.shared
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let server = "simpleblog.server"
        static let username = "simpleblog.username"
        static let recentServers = "simpleblog.recentServers"
    }

    var serverDisplay: String { server?.display ?? "" }
    var recentServers: [String] { defaults.stringArray(forKey: Keys.recentServers) ?? [] }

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
                await loadSite()
                await loadPosts()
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
            await loadSite()
            await loadPosts()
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
        await loadSite()
        await loadPosts()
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
        await loadSite()
        await loadPosts()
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
        posts = []
        username = ""
        defaults.removeObject(forKey: Keys.username)
        phase = .login
        await probePasskey()
    }

    func changeServer() {
        client = nil
        server = nil
        site = SiteInfo()
        posts = []
        username = ""
        errorMessage = nil
        defaults.removeObject(forKey: Keys.server)
        phase = .setup
    }

    // MARK: - 站点与文章

    func loadSite() async {
        guard let client else { return }
        do {
            site = try await client.siteInfo()
        } catch {
            errorMessage = error.localizedDescription
        }
        backendVersion = await client.serverVersion()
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

    func save(_ draft: PostDraft) async throws {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        _ = try await client.savePost(draft)
        await loadPosts()
    }

    func delete(_ post: Post) async throws {
        guard let client else { return }
        try await client.deletePost(id: post.id)
        await loadPosts()
    }

    func uploadImage(data: Data, filename: String) async throws -> String {
        guard let client else {
            throw APIError(kind: .invalidResponse, message: "尚未连接服务器")
        }
        let result = try await client.uploadImage(data: data, filename: filename)
        return result.markdown ?? "![](\(result.url ?? ""))"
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

    private func rememberRecent(_ address: ServerAddress) {
        var list = recentServers.filter { $0 != address.display }
        list.insert(address.display, at: 0)
        defaults.set(Array(list.prefix(5)), forKey: Keys.recentServers)
    }
}
