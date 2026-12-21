// Purpose: Inline chat card presenting AI tool action confirmation requests.
// Connects directly to AIActionConfirmationBroker and enforces "Always ask" on destructive actions.

#if canImport(UIKit)
import SwiftUI

struct ChatActionConfirmationCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let request: AIActionConfirmationRequest
    let theme: ReaderThemeV2
    let onResolve: (AIActionConfirmationResponse) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .readrSans(16, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
                Text(titleText)
                    .readrSans(14, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Spacer()
                if request.isDestructive {
                    Text("Requires Confirmation")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.15))
                        .foregroundStyle(.red)
                        .clipShape(Capsule())
                }
            }

            Text(request.actionDescription)
                .readrSans(13)
                .foregroundStyle(ReadrPalette(theme: theme).ink.opacity(0.85))

            if let server = request.externalServerName {
                HStack(spacing: 4) {
                    Image(systemName: "network")
                        .font(.caption2)
                    Text("Server: \(server)")
                        .font(.caption2)
                }
                .foregroundStyle(ReadrPalette(theme: theme).muted)
            }

            if request.requestedReadAhead {
                HStack(spacing: 4) {
                    Image(systemName: "eye")
                        .font(.caption2)
                    Text("Includes unread content ahead of current position")
                        .font(.caption2)
                }
                .foregroundStyle(.orange)
            }

            Divider()

            confirmationLayout {
                Button(role: .cancel) {
                    onResolve(.deny)
                } label: {
                    Text("Deny")
                        .readrSans(13, weight: .medium)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .frame(minHeight: ReadrDesign.minimumTarget)
                        .background(ReadrPalette(theme: theme).line)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .accessibilityIdentifier("confirmDenyButton")

                Button {
                    onResolve(.allowOnce)
                } label: {
                    Text("Allow Once")
                        .readrSans(13, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .frame(minHeight: ReadrDesign.minimumTarget)
                        .background(ReadrPalette(theme: theme).iris)
                        .foregroundStyle(ReadrPalette(theme: theme).onIris)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .accessibilityIdentifier("confirmAllowOnceButton")

                // Only show Always Allow for non-destructive, eligible categories
                if request.rememberAllowEligible && !request.isDestructive && request.permissionCategory != .removeData {
                    Button {
                        onResolve(.alwaysAllow)
                    } label: {
                        Text("Always Allow")
                            .readrSans(12)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .frame(minHeight: ReadrDesign.minimumTarget)
                            .background(ReadrPalette(theme: theme).iris.opacity(0.15))
                            .foregroundStyle(ReadrPalette(theme: theme).iris)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .accessibilityIdentifier("confirmAlwaysAllowButton")
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(ReadrPalette(theme: theme).elevated)
                .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(ReadrPalette(theme: theme).ink.opacity(0.1), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .accessibilityIdentifier("actionConfirmationCard")
    }

    private var confirmationLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
    }

    private var iconName: String {
        switch request.permissionCategory {
        case .writeAnnotations, .modifyAnnotations: return "pencil.circle"
        case .removeData: return "trash.circle"
        case .navigateReader: return "arrow.right.circle"
        case .readOtherBooks: return "books.vertical"
        case .readAhead: return "eye.circle"
        case .externalNetwork: return "network"
        case .readCurrentBook: return "book"
        }
    }

    private var titleText: String {
        switch request.permissionCategory {
        case .removeData: return String(localized: "Confirm Deletion")
        case .writeAnnotations: return String(localized: "Create Annotation")
        case .modifyAnnotations: return String(localized: "Update Annotation")
        case .externalNetwork: return String(localized: "External Network Request")
        case .readAhead: return String(localized: "Read Ahead Spoiler Confirmation")
        case .readOtherBooks: return String(localized: "Access Other Books")
        case .readCurrentBook: return String(localized: "Read Book Content")
        case .navigateReader: return String(localized: "Navigate Reader")
        }
    }
}
#endif
