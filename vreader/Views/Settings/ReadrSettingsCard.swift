// Presentation adapters for Readr's ProviderSettingsView: uppercase section
// labels, 15pt card padding, 12pt corners, and bordered paper fields/actions.
// VReader owns every value and action supplied to these components.

import SwiftUI

struct ReadrSettingsCard<Content: View>: View {
    let title: String?
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(ReadrDesign.faint)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ReadrDesign.elevated, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(ReadrDesign.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct ReadrSettingsFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.callout)
            .foregroundStyle(ReadrDesign.ink)
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(ReadrDesign.paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(ReadrDesign.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

struct ReadrSettingsActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .foregroundStyle(configuration.role == .destructive ? Color.red : (prominent ? ReadrDesign.canvas : ReadrDesign.ink))
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(prominent ? ReadrDesign.ink : ReadrDesign.paper, in: Capsule())
            .overlay {
                if !prominent {
                    Capsule().strokeBorder(ReadrDesign.line, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(!isEnabled ? 0.45 : (configuration.isPressed ? 0.65 : 1))
    }
}
