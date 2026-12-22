# ADR 0002: Hanlin is the only assistant, shown by its own host, without a consent screen

Date: 2026-12-22. Decided by the owner.

## Decisions

1. **All AI runs through the Hanlin SDK.** The app has no chat, provider or model screens of its own.
2. **The SDK also hosts the chat.** `HanlinChatPresentation` supplies the sheet, the side panel, the
   switch between them and the close button, attached once at the app root as Lorvex does
   (`vreader/Features/Navon/AssistantPresentation.swift`).
   Why the root: a navigation stack inside a reader page's inspector pops the open book on iPad.
   Undoing this brings back a self-made frame around the chat, or closes the book when the chat opens.
   Its cost: around the tabs, the SDK's inspector stops SwiftUI from hiding an iPad's tab bar over a
   book, which covers the reader's buttons, Back among them. `AssistantTabBarGate` holds the bar
   hidden through UIKit while a page asks. Do not remove it while the host is at the root.
3. **No AI consent screen, no re-consent and no notice in Settings.** The owner's other apps have
   none. If Apple requires a disclosure, it goes in the introduction shown on first launch.
4. **The assistant may use the reader's books by default** (`FeatureFlagKey.agenticTools`). Hanlin
   still asks before each tool's first use and before every deletion. The switch stays in Settings,
   and turning it off is remembered.
5. **Highlights stay in Readr's own inspector.** Its Ask tab opens Hanlin.

## Guarding tests

`ReaderAIEntryInterfaceTests` (host, switching, closing, reopening), `FeatureFlagsTests` (default on,
off is remembered), `ReadrInterfaceSmokeTests/testReaderAIShowsOnlyHanlin`.
