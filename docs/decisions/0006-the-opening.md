# 0006: The opening, a pile of pages that opens into a book

**Status:** accepted, 2026-12-25, owner request.

- **What:** On a full launch scattered pages gather into one pile, and the pile opens into the icon's book. One second,
  with the launch screen in the same colour. A tap skips it. With Reduce Motion the finished picture only fades in.
- **Why:** Owner request: an opening that suits each app, as in Nook (2026-12-25).
- **Not played:** on return from the background; in a second window; when a link, a widget, a notification or a shortcut
  opened the app (then only the launch colour stays until it is ready); when tests launch the app with arguments, unless
  `-AppOpening` is one of them.
- **Why this way:** a window of its own leaves the app's screens untouched, and Core Animation keeps moving while the
  app's own preparation holds the main thread, where a SwiftUI animation would stand still. The movement starts at
  `willEnterForeground`, because some apps begin that work before `didActivate`.
- **If undone:** also return the launch screen to the system background, or it keeps the opening's colour.
- **Where:** `vreader/App/AppOpening.swift` (the same file in every iTorah app), `AppOpeningArt+Asufot.swift`, one line
  in `VReaderAppDelegate`.
