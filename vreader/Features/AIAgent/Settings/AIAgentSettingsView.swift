// Purpose: Master advanced AI settings view containing tools, permissions, semantic model, Apple AI, and MCP options.

#if canImport(UIKit)
import SwiftUI

struct AIAgentSettingsView: View {
    @State private var viewModel = AIAgentSettingsViewModel()
    @Environment(\.colorScheme) private var colorScheme
    private var theme: ReaderThemeV2 { colorScheme == .dark ? .dark : .paper }

    var body: some View {
        Form {
            Section {
                Toggle("Use AI Agentic Tools", isOn: Binding(
                    get: { viewModel.isAgenticToolsEnabled },
                    set: { viewModel.setAgenticToolsEnabled($0) }
                ))
                .accessibilityIdentifier("agenticToolsToggle")

                Toggle("OCR for Scanned PDFs", isOn: Binding(
                    get: { viewModel.capabilities.isOCREnabled },
                    set: { val in Task { await viewModel.setOCREnabled(val) } }
                ))
                .accessibilityIdentifier("ocrToggle")

                NavigationLink {
                    MCPServerListView(viewModel: viewModel)
                } label: {
                    HStack {
                        Text("MCP External Servers")
                        Spacer()
                        Text("\(viewModel.mcpProfiles.count)")
                            .font(.subheadline)
                            .foregroundStyle(ReadrDesign.muted)
                    }
                }
                .accessibilityIdentifier("mcpServersNavLink")
            } header: {
                SettingsSectionHeader(theme: theme, title: String(localized: "Tools & Capabilities"))
            }
            .listRowBackground(ReadrPalette(theme: theme).elevated)

            AIPermissionSettingsSection(viewModel: viewModel, theme: theme)

            AISemanticModelSettingsSection(viewModel: viewModel, theme: theme)

            AIFoundationModelsSettingsSection(viewModel: viewModel, theme: theme)
        }
        .modifier(ReadrFormStyle())
        .tint(ReadrDesign.iris)
        .navigationTitle("AI Assistant Settings")
        .task {
            await viewModel.load()
        }
    }
}
#endif
