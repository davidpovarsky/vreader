// Purpose: Settings section managing the multilingual-e5-small on-device embedding model and semantic search.

#if canImport(UIKit)
import SwiftUI

struct AISemanticModelSettingsSection: View {
    @Bindable var viewModel: AIAgentSettingsViewModel
    let theme: ReaderThemeV2

    var body: some View {
        Section {
            Toggle("Enable Semantic Search", isOn: Binding(
                get: { viewModel.capabilities.isSemanticSearchEnabled },
                set: { val in Task { await viewModel.setSemanticSearchEnabled(val) } }
            ))
            .disabled(!viewModel.modelState.isInstalled)
            .accessibilityIdentifier("semanticSearchToggle")

            HStack {
                Text("Embedding Model")
                Spacer()
                Text("multilingual-e5-small")
                    .font(.caption)
                    .foregroundStyle(ReadrDesign.muted)
            }

            HStack {
                Text("Model Status")
                Spacer()
                statusLabel
            }

            if case .downloading(let progress) = viewModel.modelState {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            }

            if viewModel.modelDiskUsage > 0 {
                HStack {
                    Text("Disk Usage")
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: viewModel.modelDiskUsage, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(ReadrDesign.muted)
                }
            }

            if !viewModel.modelState.isInstalled {
                Button {
                    Task { await viewModel.downloadSemanticModel() }
                } label: {
                    HStack {
                        Image(systemName: "arrow.down.circle")
                        Text("Download Model (~470 MB)")
                    }
                }
                .accessibilityIdentifier("downloadModelButton")
            } else {
                Button(role: .destructive) {
                    Task { await viewModel.removeSemanticModel() }
                } label: {
                    HStack {
                        Image(systemName: "trash")
                        Text("Remove Downloaded Model")
                    }
                }
                .accessibilityIdentifier("removeModelButton")
            }

            if viewModel.capabilities.isSemanticSearchEnabled && viewModel.modelState.isInstalled {
                HStack {
                    Text("Library Index")
                    Spacer()
                    Text(viewModel.libraryIndexStatusText)
                        .font(.caption)
                        .foregroundStyle(ReadrDesign.muted)
                }

                if viewModel.isLibraryIndexing {
                    Button(role: .cancel) {
                        Task { await viewModel.cancelLibraryIndexing() }
                    } label: {
                        HStack {
                            Image(systemName: "xmark.circle")
                            Text("Cancel Indexing")
                        }
                    }
                    .accessibilityIdentifier("cancelLibraryIndexingButton")
                } else {
                    Button {
                        Task { await viewModel.rebuildLibraryIndex() }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("Rebuild Library Index")
                        }
                    }
                    .accessibilityIdentifier("rebuildLibraryIndexButton")
                }
            }
        } header: {
            SettingsSectionHeader(theme: theme, title: String(localized: "Semantic Search & Embeddings"))
        } footer: {
            Text("Semantic search finds concepts and meaning even when exact words differ. Runs entirely on-device.")
        }
        .listRowBackground(ReadrPalette(theme: theme).elevated)
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch viewModel.modelState {
        case .notInstalled:
            Text("Not Installed").font(.caption).foregroundStyle(ReadrDesign.muted)
        case .downloading(let p):
            Text("Downloading (\(Int(p * 100))%)").font(.caption).foregroundStyle(ReadrDesign.iris)
        case .installed:
            Text("Installed").font(.caption).foregroundStyle(.green)
        case .loading:
            Text("Loading...").font(.caption).foregroundStyle(.orange)
        case .ready:
            Text("Ready").font(.caption).foregroundStyle(.green)
        case .failed(let err):
            Text("Failed: \(err)").font(.caption).foregroundStyle(.red)
        }
    }
}
#endif
