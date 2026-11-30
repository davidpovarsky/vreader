// Readr AppearancePopover's native PDF display control. This switches only
// the presentation of the existing PDF document; the host remains PDFKit.
import SwiftUI

struct ReadrPDFDisplayControl: View {
    let capabilities: ReadrPDFCapabilities
    let theme: ReaderThemeV2
    @AppStorage(ReadrPDFPreferences.readingModeKey)
    private var storedMode = ReadrPDFReadingMode.originalPages.rawValue

    private var mode: Binding<ReadrPDFReadingMode> {
        Binding(get: { ReadrPDFReadingMode(rawValue: storedMode) ?? .originalPages }, set: {
            guard $0 == .originalPages || capabilities.canReadText else { return }
            storedMode = $0.rawValue
        })
    }

    var body: some View {
        ReadrAppearanceSection {
            Picker("PDF display", selection: mode) {
                ForEach(ReadrPDFReadingMode.allCases, id: \.self) { value in
                    Text(value.title).tag(value)
                        .disabled(value == .readingView && !capabilities.canReadText)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(minHeight: 44)
            .accessibilityIdentifier("readrPDFDisplayMode")
        } header: {
            Text("PDF")
                .readrSans(11, weight: .medium, relativeTo: .caption)
                .tracking(1.5)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
        } footer: {
            if !capabilities.canReadText {
                Text(unavailableMessage)
                    .readrSans(11.5, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
        }
    }

    private var unavailableMessage: String {
        if capabilities.isLocked { return "Unlock this PDF to use reading view." }
        if !capabilities.isAvailable { return "Reading view will be available when this PDF opens." }
        return "This PDF does not allow text extraction. Original pages remain available."
    }
}
