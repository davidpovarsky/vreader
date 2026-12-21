// Purpose: DEBUG-only stand-in for a Hanlin model, so bilingual rendering, progress
// and failure handling can be verified on a simulator that has no model configured.
// Set by `--mock-ai`. It never answers a chat; the Hanlin conversation is not mocked.

#if DEBUG

import Foundation

struct MockTranslator: TranslationRequestSending, NavonTextModelResolving {
    /// Holds each request in flight so the loading state can be captured.
    var requestDelayNanos: UInt64 = 0
    /// Fails every request, to prove that a failed re-translation keeps the cached row.
    var failRequests = false

    static let model = NavonTextModel(id: UUID(uuidString: "00000000-0000-4000-8000-00000000A51F")!, name: "Mock")

    func textModel(_ id: UUID?) async throws -> NavonTextModel { Self.model }

    func sendTranslationRequest(_ request: AIRequest, using model: NavonTextModel) async throws -> AIResponse {
        if requestDelayNanos > 0 { try? await Task.sleep(nanoseconds: requestDelayNanos) }
        if failRequests { throw URLError(.cannotConnectToHost) }
        return AIResponse(content: Self.reply(for: request), actionType: request.actionType,
                          promptVersion: request.promptVersion, createdAt: Date())
    }

    /// Marked `[MOCK]` so a check can never mistake it for a real translation.
    static func reply(for request: AIRequest) -> String {
        let prompt = request.userPrompt ?? ""
        return chunkContractArrayReply(prompt: prompt)
            ?? "[MOCK译] \(prompt.isEmpty ? request.contextText.prefix(40) : prompt.prefix(40))"
    }

    /// If `prompt` is a `TranslationChunkContract.userPrompt` (N numbered source
    /// segments + "JSON array of exactly N string(s)"), return a JSON array of N
    /// `[MOCK译] …` strings in source order so the strict decode passes. Returns
    /// nil for any non-chunk translate prompt (the single-string path handles it).
    static func chunkContractArrayReply(prompt: String) -> String? {
        guard prompt.contains("JSON array of exactly"),
              let range = prompt.range(of: "Source segments:") else { return nil }
        let body = String(prompt[range.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Parse by the numbered headers `[<index>] `, NOT raw blank lines: a
        // segment may itself contain a blank line (Codex audit Medium), so a
        // header only counts when it follows the start or a blank line. Capture
        // each segment's body up to the NEXT such header (or the end), and emit
        // exactly one element per header — including empty bodies (audit Low) so
        // the array length always equals N.
        let pattern = #"(?:\A|\n\n)\[\d+\]\s?([\s\S]*?)(?=\n\n\[\d+\]\s|\z)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = body as NSString
        let matches = regex.matches(in: body, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return nil }
        let translated: [String] = matches.map { match in
            let seg = match.range(at: 1).location != NSNotFound
                ? ns.substring(with: match.range(at: 1)) : ""
            let prefix = seg.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)
            return "[MOCK译] \(prefix)"
        }
        // Strict JSON array of strings — no fence (the decoder tolerates one but
        // doesn't need it).
        guard let data = try? JSONSerialization.data(withJSONObject: translated),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return json
    }
}

#endif
