// Readr's in-content heading + gear/Import controls (LibraryHeaderButtons).
// VReader's additional commands live in one native menu; their action IDs and
// callbacks are retained. This is not the former separate full-width toolbar.
import SwiftUI

struct LibraryNavBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    @State private var windowBarInsets = ReadrWindowBarInsets.zero
    let viewMode: LibraryViewMode
    let isAIChatAvailable: Bool
    let isSearchEnabled: Bool
    let syncMonitor: SyncStatusMonitor?
    let onSettings: () -> Void
    let onSearchToggle: () -> Void
    let onViewModeToggle: () -> Void
    let onCollections: () -> Void
    let onOPDSCatalogs: () -> Void
    let onAIChat: () -> Void
    let onImport: () -> Void
    var beforeOpeningWindow: () -> Void = {}
    var title = String(localized: "Library")
    var titleIdentifier = "readrLibraryTitle"
    var horizontalInset: CGFloat = 36
    var availableWidth: CGFloat = 800
    var sortOrder: Binding<LibrarySortOrder>?
    var sourceSelection: Binding<HomeSourceSelection>?
    var catalogs: [OPDSSavedCatalog] = []

    private var inlineSort: Bool {
        availableWidth >= 600 && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                heading
                HStack(spacing: 10) {
                    if inlineSort, let sortOrder { ReadrLibrarySortMenu(sortOrder: sortOrder) }
                    Spacer(minLength: 0)
                    headerButtons
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    heading
                    Spacer(minLength: 12)
                    if inlineSort, let sortOrder { ReadrLibrarySortMenu(sortOrder: sortOrder) }
                    headerButtons
                }
            }
            if let syncMonitor {
                SyncStatusView(monitor: syncMonitor)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(windowBarInsets.horizontalPadding(
            minimum: horizontalInset, layoutDirection: layoutDirection
        ))
        .padding(.top, 26)
        .padding(.bottom, 8)
        .background(ReadrDesign.canvas)
        .background {
            // Preserve the tested own-window corner-control exclusion probe.
            ReadrWindowBarProbe { windowBarInsets = $0 }
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrLibraryHeader")
    }

    private var heading: some View {
        Text(title)
            .readrSerif(24, weight: .semibold, relativeTo: .title2)
            .foregroundStyle(ReadrDesign.ink)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(titleIdentifier)
    }

    private var headerButtons: some View {
        HStack(spacing: 10) {
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ReadrDesign.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("settingsToolbarButton")
            importButton
            actionsMenu
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var importButton: some View {
        Button(action: onImport) {
            Text("Import…")
                .readrSans(12, weight: .semibold, relativeTo: .callout)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(ReadrDesign.ink)
                .padding(.horizontal, 13).padding(.vertical, 6)
                .background(ReadrDesign.elevated, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(ReadrDesign.line, lineWidth: 1))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("i", modifiers: .command)
        .accessibilityLabel("Import books")
        .accessibilityIdentifier("importBooksToolbarButton")
    }

    private var actionsMenu: some View {
        Menu {
            if isSearchEnabled {
                Button(action: onSearchToggle) { Label("Search", systemImage: "magnifyingglass") }
                    .accessibilityIdentifier("librarySearchToggleButton")
            }
            Button(action: onViewModeToggle) {
                Label(viewMode == .grid ? "Switch to list view" : "Switch to grid view",
                      systemImage: viewMode == .grid ? "list.bullet" : "square.grid.2x2")
            }
            .accessibilityIdentifier("viewModeToggle")
            if !inlineSort, let sortOrder {
                ReadrLibrarySortMenu(sortOrder: sortOrder, isNestedInActionsMenu: true)
            }
            Divider()
            if let sourceSelection {
                Menu {
                    // A native picker publishes the selected trait. A checkmark
                    // image alone leaves the active source ambiguous to VoiceOver.
                    Picker("Reading source", selection: sourceSelection) {
                        Label("Library", systemImage: "books.vertical").tag(HomeSourceSelection.library)
                        Label("HebrewBooks", systemImage: "book.closed").tag(HomeSourceSelection.hebrewBooks)
                        ForEach(catalogs) { catalog in
                            Label(catalog.name, systemImage: "globe").tag(HomeSourceSelection.catalog(catalog.id))
                        }
                    }
                    Divider()
                    Button("Manage Catalogs…", systemImage: "slider.horizontal.3", action: onOPDSCatalogs)
                } label: {
                    // Nested system menus can omit their accessibility value.
                    Label("Reading source · \(sourceTitle(for: sourceSelection.wrappedValue))",
                          systemImage: "books.vertical")
                }
                .accessibilityLabel("Reading source · \(sourceTitle(for: sourceSelection.wrappedValue))")
                .accessibilityValue(sourceTitle(for: sourceSelection.wrappedValue))
                .accessibilityIdentifier("homeSourceMenu")
            }
            Button(action: onCollections) { Label("Collections", systemImage: "folder") }
                .accessibilityIdentifier("collectionsToolbarButton")
            Button(action: onOPDSCatalogs) { Label("OPDS Catalogs", systemImage: "globe") }
                .accessibilityIdentifier("opdsCatalogsToolbarButton")
            if supportsMultipleWindows {
                Button("New Window", systemImage: "plus.rectangle.on.rectangle") {
                    beforeOpeningWindow()
                    openWindow(id: VReaderApp.libraryWindowGroupID)
                }
                .accessibilityIdentifier("libraryNewWindowButton")
            }
            if isAIChatAvailable {
                Button(action: onAIChat) { Label("AI Chat", systemImage: "sparkles") }
                    .accessibilityIdentifier("aiChatToolbarButton")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(ReadrDesign.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Library actions")
        .accessibilityIdentifier("libraryActionsMenu")
    }

    private func sourceTitle(for source: HomeSourceSelection) -> String {
        switch source {
        case .library: return String(localized: "Library")
        case .hebrewBooks: return String(localized: "HebrewBooks")
        case .catalog(let id): return catalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        }
    }
}

struct ReadrLibrarySortMenu: View {
    @Binding var sortOrder: LibrarySortOrder
    var isNestedInActionsMenu = false

    var body: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(LibrarySortOrder.allCases) { order in Text(order.label).tag(order) }
            }
        } label: {
            HStack(spacing: 4) {
                // Native nested menus use the rendered title for their action label.
                if isNestedInActionsMenu {
                    Text("Sort books").readrSans(12, weight: .medium)
                } else {
                    Text(sortOrder.label).readrSans(12, weight: .medium)
                }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(ReadrDesign.muted)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort books")
        .accessibilityValue(sortOrder.label)
        .accessibilityIdentifier("sortPicker")
    }
}
