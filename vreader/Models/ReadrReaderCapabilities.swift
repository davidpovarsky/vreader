/// Presentation capabilities for the mounted reader. The static format matrix
/// remains the compatibility baseline; PDF narration additionally needs the
/// actual live document's read permission (copying OR accessibility).
enum ReadrReaderCapabilities {
    static func resolve(
        for format: BookFormat,
        base: FormatCapabilities? = nil,
        pdf: ReadrPDFCapabilities = .unavailable
    ) -> FormatCapabilities {
        var result = base ?? format.capabilities
        guard format == .pdf else { return result }
        if pdf.canReadText { result.insert(.tts) }
        else { result.remove(.tts) }
        return result
    }

    /// A permission transition must not remove the only way to cancel a source
    /// load or stop existing audio. It still cannot authorize a new read.
    static func showsNarrationControl(
        capabilities: FormatCapabilities,
        isPreparing: Bool,
        isActive: Bool
    ) -> Bool {
        capabilities.contains(.tts) || isPreparing || isActive
    }
}
