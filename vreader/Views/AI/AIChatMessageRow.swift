// Purpose: Feature #65 WI-2 — the re-skinned AI chat message row.
// Replaces the pre-v2 private `ChatBubbleView`
// (`Color.blue.opacity(0.15)` / `Color.secondary.opacity(0.1)`
// bubbles) with the design's two `ChatBubble` forms: an accent-filled
// user bubble with an asymmetric corner, and a sparkle-avatar + serif
// assistant/system row.
//
// Mirrors `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`
// — the `ChatBubble` component (the `role === 'user'` accent bubble
// branch and the sparkle-avatar non-user branch).
//
// Role routing is exposed through the pure static `form(for:)` mapper
// + the `BubbleForm` enum (the `AISummaryTabView.section(for:)` /
// `SearchView.contentState` precedent) so a re-skin regression that
// forks or drops a role can be pinned without a SwiftUI render pass.
//
// @coordinates-with: AIChatView.swift, ChatMessage.swift,
//   ReaderThemeV2.swift, ReaderTypography.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

#if canImport(UIKit)
import SwiftUI

/// A single re-skinned chat message row — design `vreader-panels.jsx`
/// `ChatBubble`. A `.user` message renders the accent bubble form; an
/// `.assistant` / `.system` message renders the sparkle-avatar row form.
struct AIChatMessageRow: View {

    /// The chat message to render (its `role` selects the form).
    let message: ChatMessage

    /// Visual-identity-v2 theme tokens for the bubble surface + ink.
    let theme: ReaderThemeV2

    /// Optional navigation closure when a source card is tapped.
    var onNavigate: ((Locator) -> Void)? = nil

    // MARK: - Bubble form

    /// The two distinct visual forms the design's `ChatBubble` draws.
    /// The design has exactly two branches — `role === 'user'` and
    /// everything-else — so `.assistant` and `.system` share `.assistantRow`.
    enum BubbleForm: Equatable {
        /// Accent-filled bubble, right-aligned, asymmetric top-right corner.
        case userBubble
        /// Sparkle avatar + serif body row, left-aligned.
        case assistantRow
    }

    /// Pure mapping from a message role to its bubble form. Exposed
    /// `static` so the re-skin regression guard pins the role split
    /// without a render pass (the `AISummaryTabView.section(for:)`
    /// precedent).
    static func form(for role: ChatRole) -> BubbleForm {
        switch role {
        case .user:               return .userBubble
        // The design's non-user `ChatBubble` branch — `system` is the
        // book-context-injection role and shares the assistant row.
        case .assistant, .system: return .assistantRow
        }
    }

    var body: some View {
        switch Self.form(for: message.role) {
        case .userBubble:    userBubble
        case .assistantRow:  assistantRow
        }
    }

    // MARK: - Forms

    /// Readr's sent-question treatment: a quiet iris wash, ink text,
    /// and a symmetric corner that also reads correctly in RTL.
    @ViewBuilder
    private var userBubble: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 40)
            Text(message.content)
                .font(.callout)
                .lineSpacing(4)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ReadrPalette(theme: theme).iris.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(ReadrPalette(theme: theme).iris.opacity(0.22), lineWidth: 1)
                )
        }
        .padding(.horizontal, 18)
        .accessibilityIdentifier("chatBubble-\(message.role.rawValue)")
    }

    /// The sparkle-avatar assistant/system row — design `ChatBubble`
    /// non-user branch. A 24pt accent-gradient sparkle avatar followed
    /// by a serif body, left-aligned.
    @ViewBuilder
    private var assistantRow: some View {
        HStack(alignment: .top, spacing: 8) {
            sparkleAvatar
            VStack(alignment: .leading, spacing: 0) {
                // Bug #335: render the LLM's markdown as formatting. `content` is
                // a `String` variable, so `Text(_:)`'s literal-only markdown
                // parsing left `**bold**` / `-` lists showing verbatim — the pure
                // `ChatMarkdownRenderer` turns it into a formatted AttributedString.
                Text(ChatMarkdownRenderer.attributedString(from: message.content))
                    .font(.callout)
                    .lineSpacing(6)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                    .textSelection(.enabled)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Feature #177: Tool activity cluster
                if !message.toolTraces.isEmpty {
                    ChatToolActivityCluster(traces: message.toolTraces, theme: theme)
                        .padding(.vertical, 4)
                }
                // Feature #177: Structured source result cards
                if !message.sourceProvenance.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(message.sourceProvenance) { prov in
                            ChatSourceResultCard(provenance: prov, theme: theme) { loc in
                                if let onNavigate {
                                    onNavigate(loc)
                                } else {
                                    NotificationCenter.default.post(
                                        name: .readerNavigateToLocator,
                                        object: loc
                                    )
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } else if !message.citations.isEmpty {
                    // Feature #86 WI-6: the "Drew on" provenance row under the reply.
                    ChatCitationRow(citations: message.citations, theme: theme)
                        .padding(.bottom, 4)
                }
            }
        }
        .padding(.horizontal, 18)
        .accessibilityIdentifier("chatBubble-\(message.role.rawValue)")
    }

    /// One reserved AI mark, without a competing avatar tile or gradient.
    private var sparkleAvatar: some View {
        Text(ReadrDesign.aiGlyph)
            .font(ReadrDesign.sans(16))
            .foregroundStyle(ReadrPalette(theme: theme).iris)
            .frame(width: 20, height: 24)
            .padding(.top, 2)
            .accessibilityHidden(true)
    }
}
#endif
