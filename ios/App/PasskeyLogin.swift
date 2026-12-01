#if os(iOS)
import AuthenticationServices
import SimpleBlogKit
import UIKit

/// 用 ASWebAuthenticationSession 打开后端的 `/app-login` 中转页，
/// 在系统浏览器（Safari 内核）里用通行密钥完成登录，再通过 `simpleblog://auth?code=…` 回调拿回一次性 code。
@MainActor
final class PasskeyLoginSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PasskeyLoginSession()

    private var session: ASWebAuthenticationSession?

    func start(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: scheme
            ) { callback, error in
                if let error {
                    if let asError = error as? ASWebAuthenticationSessionError,
                       asError.code == .canceledLogin {
                        continuation.resume(
                            throwing: APIError(kind: .server, message: "已取消通行密钥登录")
                        )
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                guard let callback else {
                    continuation.resume(
                        throwing: APIError(kind: .server, message: "登录没有返回结果，请重试")
                    )
                    return
                }
                continuation.resume(returning: callback)
            }
            session.presentationContextProvider = self
            // 复用系统浏览器里已有的会话，用户只需在页面里确认一次通行密钥。
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(
                    throwing: APIError(kind: .server, message: "无法打开登录页面")
                )
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive }
        let window = (active ?? scenes.first)?.keyWindow
        return window ?? UIWindow(frame: .zero)
    }
}
#endif
