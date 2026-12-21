// Purpose: Feature #91 WI-1 — pin the agentic tool-calling DTOs: the `JSONValue`
// Codable round-trip + Foundation bridge (the load-bearing Sendable JSON type),
// and the tool definition / call / result / content-block / multi-turn carrier
// value semantics. Pure-value tests, no provider/registry/loop yet.
//
// @coordinates-with: AITool.swift,
//   dev-docs/plans/20260603-feature-91-agentic-tool-calling.md (WI-1)

import Testing
import Foundation
@testable import vreader

@Suite("Feature #91 WI-1 — agentic tool DTOs")
struct AIToolDTOTests {

    // MARK: - JSONValue Codable

    /// A mixed object exercising every case (wrapped in an object so the
    /// top-level JSON is never a bare fragment). CJK string included.
    private static let sample = JSONValue.object([
        "s": .string("héllo 世界 — quote ' and \" ok"),
        "whole": .number(8),
        "frac": .number(8.5),
        "neg": .number(-3),
        "b": .bool(true),
        "nada": .null,
        "arr": .array([.number(1), .string("x"), .bool(false), .null]),
        "nested": .object(["k": .string("v"), "deep": .array([.object(["z": .number(0)])])]),
    ])

    @Test("JSONValue round-trips through JSONEncoder/JSONDecoder")
    func jsonValueCodableRoundTrip() throws {
        let data = try JSONEncoder().encode(Self.sample)
        let back = try JSONDecoder().decode(JSONValue.self, from: data)
        #expect(back == Self.sample)
    }

    @Test("a whole-valued number bridges to Int (the load-bearing toFoundation path)")
    func wholeNumberBridgesToInt() throws {
        // Gate-4 Low: exercise toFoundation() (used for provider JSONSerialization
        // body assembly), not just JSONEncoder. Round-trip the bridged object
        // through JSONSerialization to prove the integer emission survives.
        #expect(JSONValue.number(8).toFoundation() as? Int == 8)
        #expect(JSONValue.number(8.5).toFoundation() as? Double == 8.5)
        let bridged = JSONValue.object(["n": .number(8), "f": .number(2.5)]).toFoundation()
        let data = try JSONSerialization.data(withJSONObject: bridged)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"n\":8") && !json.contains("8.0"))
        #expect(json.contains("\"f\":2.5"))
    }

    @Test("non-finite numbers (NaN/Inf) are rejected as malformed and coerced to null")
    func nonFiniteIsWellFormedAndCoerced() throws {
        // Gate-4 Medium: NaN/±Inf are not valid JSON and would crash
        // JSONSerialization — `isWellFormed` flags them; the boundaries coerce to null.
        #expect(JSONValue.number(.nan).isWellFormed == false)
        #expect(JSONValue.object(["x": .number(.infinity)]).isWellFormed == false)
        #expect(Self.sample.isWellFormed == true)
        #expect(JSONValue.number(.nan).toFoundation() is NSNull)
        // toFoundation must not produce a value JSONSerialization rejects.
        let bridged = JSONValue.object(["bad": .number(.infinity)]).toFoundation()
        #expect(throws: Never.self) { _ = try JSONSerialization.data(withJSONObject: bridged) }
    }

    // MARK: - Foundation bridge

    @Test("toFoundation → init(foundation:) round-trips the value")
    func foundationBridgeRoundTrip() {
        let foundation = Self.sample.toFoundation()
        let back = JSONValue(foundation: foundation)
        #expect(back == Self.sample)
    }

    @Test("toFoundation distinguishes Bool from a numeric NSNumber")
    func foundationBoolVsNumber() {
        // A boxed Bool must come back as .bool, NOT .number(1) — the classic
        // NSNumber/Bool bridging trap.
        #expect(JSONValue(foundation: NSNumber(value: true)) == .bool(true))
        #expect(JSONValue(foundation: NSNumber(value: 1)) == .number(1))
        // And the forward direction emits the right Foundation type.
        #expect(JSONValue.bool(true).toFoundation() as? Bool == true)
        #expect(JSONValue.number(8).toFoundation() as? Int == 8)
        #expect(JSONValue.number(8.5).toFoundation() as? Double == 8.5)
        #expect(JSONValue.null.toFoundation() is NSNull)
    }

    @Test("a JSONSerialization parse feeds init(foundation:) cleanly")
    func foundationFromJSONSerialization() throws {
        let raw = #"{"query":"darcy","page":2,"flag":true,"items":["a","b"],"x":null}"#
        let obj = try JSONSerialization.jsonObject(with: Data(raw.utf8))
        let v = JSONValue(foundation: obj)
        #expect(v == .object([
            "query": .string("darcy"),
            "page": .number(2),
            "flag": .bool(true),
            "items": .array([.string("a"), .string("b")]),
            "x": .null,
        ]))
    }

    // MARK: - Tool DTOs

    @Test("ToolResult defaults isError to false")
    func toolResultDefaultsNotError() {
        let r = ToolResult(toolUseID: "t1", content: "ok")
        #expect(r.isError == false)
        #expect(ToolResult(toolUseID: "t2", content: "bad", isError: true).isError)
    }

    @Test("ToolDefinition with a JSON-Schema inputSchema round-trips (Codable)")
    func toolDefinitionRoundTrip() throws {
        let def = ToolDefinition(
            name: "search_current_book",
            description: "Full-text search the open book.",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object(["query": .object(["type": .string("string")])]),
                "required": .array([.string("query")]),
            ]))
        let back = try JSONDecoder().decode(
            ToolDefinition.self, from: try JSONEncoder().encode(def))
        #expect(back == def)
    }

    @Test("JSONValue object subscript + typed accessors")
    func jsonAccessors() {
        let v = JSONValue.object([
            "q": .string("darcy"), "page": .number(2), "ratio": .number(0.5),
            "flag": .bool(true), "nested": .object(["k": .string("x")]),
        ])
        #expect(v["q"]?.stringValue == "darcy")
        #expect(v["page"]?.intValue == 2)
        #expect(v["page"]?.doubleValue == 2)
        #expect(v["ratio"]?.intValue == nil)         // non-integral → not an Int
        #expect(v["ratio"]?.doubleValue == 0.5)
        #expect(v["flag"]?.boolValue == true)
        #expect(v["nested"]?["k"]?.stringValue == "x")
        #expect(v["absent"] == nil)
        // subscript on a non-object is nil.
        #expect(JSONValue.string("s")["q"] == nil)
        // a non-finite number is not an Int/Double-as-int.
        #expect(JSONValue.number(.nan).intValue == nil)
    }

    @Test("intValue is precision-safe: rejects integers beyond 2^53 (lossy)")
    func intValuePrecisionBoundary() {
        // 2^53 - 1 is the largest exactly-representable consecutive integer.
        #expect(JSONValue.number(9_007_199_254_740_991).intValue == 9_007_199_254_740_991)
        // 2^53 and beyond are NOT exactly representable as Double → rejected (nil)
        // rather than silently truncated.
        #expect(JSONValue.number(9_007_199_254_740_992).intValue == nil)
        #expect(JSONValue.number(-9_007_199_254_740_992).intValue == nil)
        #expect(JSONValue.number(.infinity).intValue == nil)
    }
}
