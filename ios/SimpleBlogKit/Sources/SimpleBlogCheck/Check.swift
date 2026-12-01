import Darwin
import Foundation
import SimpleBlogKit

/// 本地冒烟测试：不依赖 XCTest（命令行工具链可能没有），直接对真实后端跑完整流程。
///
///     SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33999 \
///     SIMPLEBLOG_TEST_PASSWORD=test-password-123 \
///     swift run simpleblog-check
@main
struct SimpleBlogCheck {
    static func main() async {
        let environment = ProcessInfo.processInfo.environment
        guard let rawServer = environment["SIMPLEBLOG_TEST_SERVER"],
              let password = environment["SIMPLEBLOG_TEST_PASSWORD"],
              let server = ServerAddress(raw: rawServer)
        else {
            FileHandle.standardError.write(Data("请设置 SIMPLEBLOG_TEST_SERVER 与 SIMPLEBLOG_TEST_PASSWORD\n".utf8))
            exit(2)
        }
        let username = environment["SIMPLEBLOG_TEST_USERNAME"] ?? "admin"
        let totp = environment["SIMPLEBLOG_TEST_TOTP"]

        do {
            let client = APIClient(server: server)
            try await check(client: client, username: username, password: password, totp: totp)
            print("\n全部通过 ✅")
        } catch {
            FileHandle.standardError.write(Data("\n失败 ❌ \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    static func check(client: APIClient, username: String, password: String, totp: String?) async throws {
        func pass(_ text: String) { print("✓ \(text)") }

        let anonymous = try await client.authStatus()
        try expect(!anonymous.authed, "初始状态未登录")
        pass("GET /api/auth/status（未登录）")

        do {
            _ = try await client.login(username: username, password: "wrong-password", totpCode: nil)
            throw CheckError.failed("错误密码居然登录成功")
        } catch let error as APIError {
            try expect(error.status == 401, "错误密码返回 401，实际 \(error.status)")
            pass("错误密码被拒绝（401）")
        }

        let login = try await client.login(username: username, password: password, totpCode: totp)
        try expect(!login.token.isEmpty, "拿到会话 token")
        pass("POST /api/auth/login（token 长度 \(login.token.count)）")

        let status = try await client.authStatus()
        try expect(status.authed, "带 Cookie 的 status.authed == true")
        try expect(status.username == username, "username == \(username)")
        pass("GET /api/auth/status（已登录）")

        let site = try await client.siteInfo()
        pass("GET /api/site（\(site.name ?? site.title ?? "未命名")）")

        let stamp = Int(Date().timeIntervalSince1970)
        let title = "iOS 冒烟-\(stamp)"
        let draft = PostDraft(
            title: title,
            content: "## 你好\n\n来自 `simpleblog-check` 的测试 \(stamp)。",
            tags: ["iOS", "冒烟"],
            hidden: false,
            pinned: true
        )
        let saved = try await client.savePost(draft)
        guard let savedID = saved.item?.id else {
            throw CheckError.failed("保存后没有返回文章 id")
        }
        try expect(saved.item?.title == title, "保存后标题一致")
        try expect(saved.item?.isPinned == true, "置顶字段写入成功")
        pass("POST /api/save（id=\(savedID)，置顶）")

        let page = try await client.fetchPosts()
        try expect(page.posts.contains { $0.id == savedID }, "同步列表包含新文章")
        if let synced = page.posts.first(where: { $0.id == savedID }) {
            try expect(synced.isPinned, "同步返回置顶状态")
        }
        pass("GET /api/sync?module=posts（\(page.posts.count) 篇）")

        var edited = draft
        edited.id = savedID
        edited.title = title + "-改"
        edited.content = "修改后的正文。"
        let updated = try await client.savePost(edited)
        try expect(updated.item?.title == title + "-改", "编辑生效")
        pass("编辑文章")

        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!
        let upload = try await client.uploadImage(data: png, filename: "check-\(stamp).png")
        guard let url = upload.url, !url.isEmpty else {
            throw CheckError.failed("上传后没有返回 url")
        }
        pass("POST /api/upload（\(url)）")

        try await client.deletePost(id: savedID)
        let afterDelete = try await client.fetchPosts()
        try expect(!afterDelete.posts.contains { $0.id == savedID }, "删除后列表不含该文章")
        pass("POST /api/delete")

        let modules = try await client.modules()
        try expect(modules.count >= 6, "模块元数据至少 6 个，实际 \(modules.count)")
        try expect(modules.contains { $0.key == "posts" }, "包含文章模块")
        pass("GET /api/admin/modules（\(modules.map(\.key).joined(separator: ","))）")

        let comments = try await client.comments()
        pass("GET /api/sync?module=comments（\(comments.count) 条）")

        let overview = try await client.adminOverview()
        try expect(overview.username == username, "overview.username 一致")
        pass("GET /api/admin/overview（v\(overview.version ?? "?")）")

        let sessions = try await client.sessions()
        try expect((sessions.sessions ?? []).contains { $0.isCurrent }, "会话列表包含当前设备")
        pass("GET /api/auth/sessions（\(sessions.sessions?.count ?? 0) 个在线）")

        let passkeyList = try await client.passkeys()
        pass("GET /api/auth/passkeys（\(passkeyList.passkeys?.count ?? 0) 个通行密钥）")

        // 站点设置：改副标题再改回来
        let originalSubtitle = site.subtitle
        var editable = site
        editable.subtitle = "simpleblog-check \(stamp)"
        let savedSite = try await client.saveSite(editable)
        try expect(savedSite.subtitle == editable.subtitle, "站点副标题保存成功")
        editable.subtitle = originalSubtitle
        _ = try await client.saveSite(editable)
        pass("POST /api/admin/site（往返保存）")

        // 配置型模块：新建一条工具再删除
        let tool = JSONValue.object([
            "title": .string("冒烟工具 \(stamp)"),
            "url": .string("https://example.com/\(stamp)"),
            "desc": .string("由 simpleblog-check 创建"),
        ])
        let savedTool = try await client.saveModuleItem(module: "tools", item: tool)
        guard let toolID = savedTool?.itemIdentifier else {
            throw CheckError.failed("配置模块保存后没有返回 id")
        }
        try await client.deleteModuleItem(module: "tools", id: toolID)
        pass("配置模块 CRUD（tools/\(toolID)）")

        try await client.logout()
        let loggedOut = try await client.authStatus()
        try expect(!loggedOut.authed, "退出后 authed == false")
        pass("POST /api/auth/logout")
    }

    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() {
            throw CheckError.failed(message)
        }
    }
}

enum CheckError: LocalizedError {
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .failed(let message): return message
        }
    }
}
