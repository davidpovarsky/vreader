#if DEBUG
/// Set once at launch from `--mock-ai`, before any request, and only read afterwards.
enum AITestOverride {
    nonisolated(unsafe) static var mockTranslator: MockTranslator?
}
#endif
