// Purpose: the contract of the app's own tools and the JSON they take and return.
// `NavonToolRunner` runs them for the Hanlin conversation, which owns the model loop.

import Foundation

// MARK: - JSONValue

/// A `Sendable`, `Codable`, `Equatable` JSON value — the lingua franca for tool
/// input/output and JSON-Schema definitions, so arbitrary JSON crosses the
/// agentic loop's concurrency boundaries without `[String: Any]` Sendable holes.
indirect enum JSONValue: Sendable, Equatable, Codable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    // MARK: Codable

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let a = try? container.decode([JSONValue].self) {
            self = .array(a)
        } else if let o = try? container.decode([String: JSONValue].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .number(let n): n.isFinite ? try container.encode(n) : try container.encodeNil()
        case .bool(let b): try container.encode(b)
        case .object(let o): try container.encode(o)
        case .array(let a): try container.encode(a)
        case .null: try container.encodeNil()
        }
    }

    // MARK: Validation

    /// Whether this value is well-formed JSON throughout — i.e. carries no
    /// non-finite number (NaN / ±Inf), which is NOT representable in JSON and
    /// would crash `JSONSerialization` at the provider boundary. A non-finite
    /// `.number` is coerced to `null` by `toFoundation()` / `encode(to:)` as a
    /// last line of defence; callers that build tool input from untrusted floats
    /// should prefer to check this first.
    var isWellFormed: Bool {
        switch self {
        case .number(let n): return n.isFinite
        case .object(let o): return o.values.allSatisfy { $0.isWellFormed }
        case .array(let a): return a.allSatisfy { $0.isWellFormed }
        case .string, .bool, .null: return true
        }
    }

    // MARK: Foundation bridge (provider HTTP boundary only)

    /// Convert to a Foundation `Any` (`String`/`NSNumber`/`[String: Any]`/`[Any]`/
    /// `NSNull`) for `JSONSerialization` request-body assembly. A whole-valued
    /// `.number` emits an `Int` so a JSON-Schema integer / page index doesn't
    /// serialize as `8.0`.
    func toFoundation() -> Any {
        switch self {
        case .string(let s): return s
        case .bool(let b): return b
        case .number(let n):
            // Non-finite (NaN/±Inf) is not valid JSON and would crash
            // JSONSerialization — degrade to null (last line of defence; see
            // `isWellFormed`).
            guard n.isFinite else { return NSNull() }
            if n.rounded() == n, abs(n) < 9.007e15 { return Int(n) }
            return n
        case .object(let o): return o.mapValues { $0.toFoundation() }
        case .array(let a): return a.map { $0.toFoundation() }
        case .null: return NSNull()
        }
    }

    /// Build a `JSONValue` from a Foundation `Any` (a `JSONSerialization` output) —
    /// used to parse a provider's `tool_use` input back into the Sendable model.
    init(foundation value: Any) {
        switch value {
        case let s as String: self = .string(s)
        case let b as Bool where type(of: value) == type(of: NSNumber(value: true)):
            // Bool must be checked before NSNumber — NSNumber bridges Bool.
            self = .bool(b)
        case let n as NSNumber:
            // Distinguish a boxed Bool (objCType "c") from a numeric NSNumber.
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                self = .bool(n.boolValue)
            } else {
                self = .number(n.doubleValue)
            }
        case let o as [String: Any]: self = .object(o.mapValues { JSONValue(foundation: $0) })
        case let a as [Any]: self = .array(a.map { JSONValue(foundation: $0) })
        case is NSNull: self = .null
        default: self = .null
        }
    }
}

// MARK: - Tool definition / call / result

/// A tool the model may invoke — name + human description + a JSON-Schema for the
/// input (the schema is sent to the provider's `tools` array verbatim).
struct ToolDefinition: Sendable, Equatable, Codable {
    let name: String
    let description: String
    /// JSON-Schema object describing the tool's input (e.g.
    /// `{"type":"object","properties":{...},"required":[...]}`).
    let inputSchema: JSONValue

    init(
        name: String,
        description: String,
        inputSchema: JSONValue = .object(["type": .string("object")])
    ) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

/// The outcome of one tool call.
/// `isError` lets a tool report a recoverable failure (unknown book, unsupported
/// format, bad input) as DATA the model can route around, never a thrown error.
struct ToolResult: Sendable, Equatable, Codable {
    let toolUseID: String
    let content: String
    let isError: Bool

    init(toolUseID: String, content: String, isError: Bool = false) {
        self.toolUseID = toolUseID
        self.content = content
        self.isError = isError
    }

    init(callID: String, content: String, isError: Bool = false) {
        self.init(toolUseID: callID, content: content, isError: isError)
    }
}

/// A read-only tool the agentic loop can run. Implementors (WI-6a/6b/6c) wrap an
/// existing capability (search, book content). `run` NEVER throws — a failure is
/// an `isError` `ToolResult` so the loop continues and the model adapts.
protocol AITool: Sendable {
    var definition: ToolDefinition { get }
    func run(_ input: JSONValue) async -> ToolResult
}

/// An extended tool protocol that receives the runtime execution context
/// (turnID, toolCallID, event sink, readerSessionID, etc.).
protocol AIContextualTool: AITool {
    func run(_ input: JSONValue, context: AIToolExecutionContext) async -> ToolResult
}

extension JSONValue {
    /// Member of an `.object` by key (nil for non-objects / absent keys).
    subscript(key: String) -> JSONValue? {
        if case .object(let dict) = self { return dict[key] }
        return nil
    }

    /// The `.string` payload, or nil.
    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    /// The `.number` as an `Int` when it is finite, integral, AND within the
    /// precision-safe range (`|n| < 2^53`) — beyond that a `Double` can't
    /// represent consecutive integers, so the conversion would be lossy and is
    /// rejected (nil) rather than silently truncated. Tool inputs (page indices,
    /// counts) live far below this bound.
    var intValue: Int? {
        let maxSafe = 9_007_199_254_740_992.0  // 2^53
        if case .number(let n) = self, n.isFinite, n.rounded() == n,
           abs(n) < maxSafe { return Int(n) }
        return nil
    }

    /// The `.number` as a `Double`, or nil.
    var doubleValue: Double? {
        if case .number(let n) = self { return n }
        return nil
    }

    /// The `.bool` payload, or nil.
    var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }
}
