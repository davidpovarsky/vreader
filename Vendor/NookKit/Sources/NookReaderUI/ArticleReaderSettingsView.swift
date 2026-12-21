import NookKit
import SwiftUI

public struct ArticleReaderSettingsView: View {
    @AppStorage(ArticleInterface.storageKey) private var interface: ArticleInterface = .yuedu
    @AppStorage(ArticleExtraction.storageKey) private var extraction: ArticleExtraction = .selected()
    private let store = ReaderStore.shared

    public static var localizedTitle: String { String(localized: "Article reading", bundle: .module) }

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(selection: Binding(
                    get: { interface.presented }, set: { interface = $0 }
                )) {
                    ForEach(ArticleInterface.available) { choice in
                        Text(verbatim: choice.title).tag(choice)
                    }
                } label: { Text("Article interface", bundle: .module) }
                .pickerStyle(.menu)
                .accessibilityIdentifier("articleReader.interface")

                Picker(selection: $extraction) {
                    ForEach(ArticleExtraction.allCases) { choice in
                        extractionTitle(choice).tag(choice)
                    }
                } label: { Text("Article extraction", bundle: .module) }
                .pickerStyle(.menu)
                .accessibilityIdentifier("articleReader.extraction")

                if let settings = ArticleSourceRuleRegistration.settings {
                    NavigationLink { settings(store) } label: { Text("Source rules", bundle: .module) }
                        .pickerStyle(.menu)
                .accessibilityIdentifier("articleReader.sourceRules")
                }
            }
        }
        .navigationTitle(Text("Article reading", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await store.bootstrap()
            await store.configureLocalStorageIfNeeded()
        }
    }

    private func extractionTitle(_ value: ArticleExtraction) -> Text {
        switch value {
        case .automatic: Text("Automatic", bundle: .module)
        case .legibility: Text(verbatim: "Legibility")
        case .readability: Text(verbatim: "Mozilla Readability")
        case .sourceRules: Text("Source rules", bundle: .module)
        case .feedContent: Text("Feed content", bundle: .module)
        }
    }
}
