import SwiftUI

/// Embedded by the bilingual setup navigation stack.
struct ReaderAIReadinessView: View {

    let theme: ReaderThemeV2
    let flow: ReaderAIProvidersFlow

    static let accessibilityIdentifier = "readerAIReadinessView"

    var body: some View {
        NavonSettingsDestination()
            .accessibilityIdentifier(Self.accessibilityIdentifier)
    }
}
