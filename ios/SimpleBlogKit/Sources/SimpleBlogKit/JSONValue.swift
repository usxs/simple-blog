import Foundation

/// 任意 JSON 值：用于配置型模块（工具 / 状态 / 奇奇怪怪）这类后端没有固定结构的数据。
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "无法识别的 JSON 值")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    // MARK: - 读取

    public var stringValue: String? {
        switch self {
        case .string(let value): return value
        case .number(let value):
            return value.rounded() == value ? String(Int(value)) : String(value)
        case .bool(let value): return value ? "true" : "false"
        default: return nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let value): return value
        case .number(let value): return value != 0
        case .string(let value): return ["1", "true", "yes", "on"].contains(value.lowercased())
        default: return nil
        }
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var displayText: String {
        switch self {
        case .string(let value): return value
        case .number(let value):
            return value.rounded() == value ? String(Int(value)) : String(value)
        case .bool(let value): return value ? "是" : "否"
        case .null: return ""
        case .array(let value): return value.compactMap { $0.stringValue }.joined(separator: ", ")
        case .object(let value): return value.keys.sorted().joined(separator: ", ")
        }
    }

    public subscript(key: String) -> JSONValue? {
        objectValue?[key]
    }

    // MARK: - 构造

    public static func make(_ text: String) -> JSONValue { .string(text) }
    public static func make(_ number: Double) -> JSONValue { .number(number) }
    public static func make(_ flag: Bool) -> JSONValue { .bool(flag) }

    /// 生成用于表单展示的字符串（空值返回空串）。
    public func formText() -> String { stringValue ?? "" }
}

public extension JSONValue {
    /// 按后端模块字段顺序挑出「标题」：title / name / content 优先。
    var itemTitle: String {
        for key in ["title", "name", "content"] {
            if let value = self[key]?.stringValue, !value.isEmpty { return value }
        }
        return "未命名"
    }

    var itemIdentifier: String? {
        self["id"]?.stringValue
    }
}
