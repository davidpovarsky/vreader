// The bars and panels a book is read with. Both kits work on the same books, highlights, notes
// and settings, so changing it loses nothing. See docs/decisions/0005-two-reading-interfaces.md.
import SwiftUI

enum ReaderInterfaceKit: String, CaseIterable, Identifiable, Sendable {
    case asufot
    case yuedu

    static let storageKey = "readerInterfaceKit"

    var id: Self { self }

    /// Yuedu is the name of the app its interface comes from, so it is not translated.
    var title: String {
        switch self {
        case .asufot: AppBrand.name
        case .yuedu: "Yuedu"
        }
    }
}

private struct ReaderInterfaceKitKey: EnvironmentKey {
    static let defaultValue = ReaderInterfaceKit.asufot
}

extension EnvironmentValues {
    var readerInterfaceKit: ReaderInterfaceKit {
        get { self[ReaderInterfaceKitKey.self] }
        set { self[ReaderInterfaceKitKey.self] = newValue }
    }
}

/// The choice, for a list row in the app's settings and in the reader's.
struct ReaderInterfaceKitPicker<Title: View>: View {
    /// Closes the panel the row is in: a panel of one kit cannot stay open in the other.
    var willChange: (() -> Void)?
    @ViewBuilder var title: Title
    @AppStorage(ReaderInterfaceKit.storageKey) private var kit = ReaderInterfaceKit.asufot

    var body: some View {
        Picker(selection: Binding(get: { kit }, set: { choice in
            guard choice != kit else { return }
            guard let willChange else { return kit = choice }
            willChange()
            Task {
                // The button a panel hangs from leaves with the old bars. Changing them before the
                // panel is gone would take its anchor away in the middle of its animation.
                try? await Task.sleep(for: .milliseconds(600))
                kit = choice
            }
        })) {
            ForEach(ReaderInterfaceKit.allCases) { Text(verbatim: $0.title).tag($0) }
        } label: { title }
        .accessibilityIdentifier("readerInterfaceKitPicker")
    }
}
