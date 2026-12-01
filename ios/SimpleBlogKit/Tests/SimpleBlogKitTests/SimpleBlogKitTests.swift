import XCTest
@testable import SimpleBlogKit

final class ServerAddressTests: XCTestCase {
    func testAddsHTTPSWhenSchemeMissing() {
        XCTAssertEqual(ServerAddress(raw: "blog.example.com")?.display, "https://blog.example.com")
        XCTAssertEqual(ServerAddress(raw: " blog.example.com/ ")?.display, "https://blog.example.com")
    }

    func testKeepsHTTPAndPort() {
        XCTAssertEqual(ServerAddress(raw: "http://127.0.0.1:33999")?.display, "http://127.0.0.1:33999")
        XCTAssertEqual(ServerAddress(raw: "https://example.com:8443/")?.display, "https://example.com:8443")
    }

    func testRejectsInvalidInput() {
        XCTAssertNil(ServerAddress(raw: ""))
        XCTAssertNil(ServerAddress(raw: "ftp://example.com"))
        XCTAssertNil(ServerAddress(raw: "https://example.com/blog"))
        XCTAssertNil(ServerAddress(raw: "https://example.com?x=1"))
        XCTAssertNil(ServerAddress(raw: "https://"))
    }

    func testOrigin() {
        XCTAssertEqual(ServerAddress(raw: "https://example.com/")?.origin, "https://example.com")
    }
}

final class CookieParsingTests: XCTestCase {
    func testParsesSessionCookie() throws {
        let url = URL(string: "https://example.com")!
        let response = try XCTUnwrap(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Set-Cookie": "console_session=abc123; Path=/; HttpOnly; SameSite=Strict; Max-Age=604800",
            ]
        ))
        XCTAssertEqual(APIClient.sessionToken(from: response, url: url), "abc123")
    }

    func testMissingCookieReturnsNil() throws {
        let url = URL(string: "https://example.com")!
        let response = try XCTUnwrap(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [:]
        ))
        XCTAssertNil(APIClient.sessionToken(from: response, url: url))
    }
}

/// 针对真实后端的集成测试。设置环境变量后才会执行：
///
///     SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33999 \
///     SIMPLEBLOG_TEST_PASSWORD=test-password-123 \
///     swift test
final class LiveBackendTests: XCTestCase {
    private var server: ServerAddress!
    private var password: String!
    private var username: String!

    override func setUpWithError() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let raw = environment["SIMPLEBLOG_TEST_SERVER"], !raw.isEmpty,
              let password = environment["SIMPLEBLOG_TEST_PASSWORD"], !password.isEmpty
        else {
            throw XCTSkip("未设置 SIMPLEBLOG_TEST_SERVER / SIMPLEBLOG_TEST_PASSWORD，跳过集成测试")
        }
        server = try XCTUnwrap(ServerAddress(raw: raw))
        self.password = password
        username = environment["SIMPLEBLOG_TEST_USERNAME"] ?? "admin"
    }

    func testLoginFlowAndPosts() async throws {
        let client = APIClient(server: server)

        // 1. 未登录
        let anonymous = try await client.authStatus()
        XCTAssertFalse(anonymous.authed)

        // 2. 错误密码
        do {
            _ = try await client.login(username: username, password: "definitely-wrong", totpCode: nil)
            XCTFail("错误密码应当失败")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 401)
        }

        // 3. 登录
        let login = try await client.login(username: username, password: password, totpCode: nil)
        XCTAssertFalse(login.token.isEmpty)
        XCTAssertEqual(login.username, username)

        let status = try await client.authStatus()
        XCTAssertTrue(status.authed)
        XCTAssertEqual(status.username, username)

        // 4. 站点信息
        let site = try await client.siteInfo()
        XCTAssertNotNil(site.name ?? site.title)

        // 5. 新建文章
        let stamp = Int(Date().timeIntervalSince1970)
        let title = "iOS 测试-\(stamp)"
        let draft = PostDraft(
            title: title,
            content: "## 你好\n\n来自 SwiftPM 集成测试 \(stamp)。\n\n![图](https://example.com/a.png)",
            tags: ["iOS", "测试"],
            hidden: false
        )
        let saved = try await client.savePost(draft)
        let savedID = try XCTUnwrap(saved.item?.id)
        XCTAssertEqual(saved.item?.title, title)
        XCTAssertEqual(Set(saved.item?.allTags ?? []), Set(["iOS", "测试"]))

        // 6. 列表里能看到
        let page = try await client.fetchPosts()
        XCTAssertTrue(page.posts.contains { $0.id == savedID })

        // 7. 编辑
        var edited = draft
        edited.id = savedID
        edited.title = title + "-改"
        edited.content = "修改后的正文。"
        let updated = try await client.savePost(edited)
        XCTAssertEqual(updated.item?.title, title + "-改")

        // 8. 删除
        try await client.deletePost(id: savedID)
        let afterDelete = try await client.fetchPosts()
        XCTAssertFalse(afterDelete.posts.contains { $0.id == savedID })

        // 9. 退出
        try await client.logout()
        let loggedOut = try await client.authStatus()
        XCTAssertFalse(loggedOut.authed)
    }

    func testUploadImage() async throws {
        let client = APIClient(server: server)
        _ = try await client.login(username: username, password: password, totpCode: nil)

        // 1x1 PNG
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!
        let result = try await client.uploadImage(data: png, filename: "ios-test.png")
        XCTAssertEqual(result.ok, true)
        XCTAssertNotNil(result.url)
        XCTAssertTrue(result.url?.contains("/img/") ?? false)
        XCTAssertTrue(result.markdown?.contains("![") ?? false)
    }
}
