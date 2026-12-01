import Foundation

/// 统一错误类型。`needTotp` 用于登录流程判断是否要展示动态验证码输入框。
public struct APIError: LocalizedError, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case network
        case unauthorized
        case server
        case decoding
        case invalidResponse
    }

    public let kind: Kind
    public let status: Int
    public let message: String
    public let needTotp: Bool

    public init(kind: Kind, status: Int = 0, message: String, needTotp: Bool = false) {
        self.kind = kind
        self.status = status
        self.message = message
        self.needTotp = needTotp
    }

    public var errorDescription: String? { message }

    public var isUnauthorized: Bool { kind == .unauthorized }

    public static func network(_ message: String) -> APIError {
        APIError(kind: .network, message: message)
    }

    public static func decoding(_ message: String) -> APIError {
        APIError(kind: .decoding, message: message)
    }
}
