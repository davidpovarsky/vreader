// From Nook (commit 29def665f25b265ea896926a4702b9120540e5c8), NookiOS/WelcomeTour.swift (TourFlags, TourCoordinator); an excerpt.
// MIT License, Copyright (c) 2026 Tim. The full notice is in Vendor/NookKit/LICENSE.
import SwiftUI
import Observation
enum TourFlags {
    static let hasCompletedWelcomeKey = "hasCompletedWelcome"
    static let seenReaderGestureHintKey = "seenReaderGestureHint"
    static let seenListHintKey = "seenListTapHint"
    static let seenFeedsAddHintKey = "seenFeedsAddHint"
    static let seenSyncFolderHintKey = "seenSyncFolderHint"
}

/// In-memory coordinator that lets the welcome cover drive the live app: after
/// the tour adds starter sites, nudge the user to open their first story.
/// View-layer only (never persisted or synced), shared via `.environment`.
@MainActor
@Observable
final class TourCoordinator {
    /// The tutorial finished adding sites: the shell switches to Home, and Home
    /// spotlights the list once it's on screen with articles. Kept as a standing
    /// request (not an edge) so it survives the tab switch and is consumed by Home
    /// itself when it appears — no cross-view onChange race.
    var pendingFirstStoryHint = false
    /// True from the moment the list spotlight is requested until it's dismissed.
    /// The article list mounts its first-row frame publisher (a per-scroll-frame
    /// GeometryReader preference) only while this is set, so steady-state
    /// scrolling never pays for the tutorial.
    var listHintActive = false
    /// Where the list's first row is, in global coordinates, while the spotlight is
    /// live. Zero when it has not been measured.
    ///
    /// Carried here rather than as a preference read at the shell because a
    /// preference does not reliably leave a `TabView` page, and the overlay has to
    /// be drawn at the shell to sit above the bar. Written from the list's
    /// `onPreferenceChange` — a callback, so this is never mutated during layout.
    var firstRowFrame: CGRect = .zero
}

