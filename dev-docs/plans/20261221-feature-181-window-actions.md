# Feature #181 — Asufa iPad window actions

## Problem

Asufa Shortcuts workflows need the physical position and dimensions of the Asufa window. The app's existing text, document and diagnostic actions do not return geometry.

## Scope and surface

- The shared SDK supplies `iTorahWindowActions` and the app-only `WindowActions.swift` generator. Add the generated registrations under `vreader/App`; use the existing `vreader` application target. Expose **Get App Window Location** and **Get App Window Details** in English and Hebrew.
- Register one main-actor call to `AppWindowMonitor.shared.start()` in `VReaderAppDelegate.application(_:didFinishLaunchingWithOptions:)` using the existing `@UIApplicationDelegateAdaptor(VReaderAppDelegate.self)` in `VReaderApp.swift`. Keep the existing URLSession delegate method and cover cold and already-running startup behavior.
- Pin the compatible 761c-derived SDK revision in `project.yml` and the checked-in generated Xcode project's package reference and SwiftPM lock. Add only `iTorahWindowActions` to the app's dependency list. Synchronize generated en/he action keys into `vreader/Resources/Localizable.xcstrings`, preserving other entries.
- Keep the app's existing platform minimum, window declarations, data formats, reader engines, Android app, app extensions, and native window controls outside scope. No new app group or other entitlement.

## Precedent and alternatives

Existing Asufa actions in `vreader/App/AsufaActions.swift` provide the same app module precedent. Window Probe independently verified the UIKit scene-to-screen conversion, move-only re-observation, and default transient result handling. The Asufa adapter reuses the common monitor and action templates, preserving one implementation across apps. A separately hosted intent would have no live Asufa scene.

## Work and test catalogue

One PR with the narrowly scoped app dependency, bootstrap, generated action registrations and localized strings. Before enabling the binding, verify the target project/product registration check fails with the expected missing window product/actions. After wiring, run it against app and applicable extension build metadata to ensure both window intents are present only in the app. Run the repository's `vreaderTests` focused Asufa transfer and Navon linkage regression suites. Validate the release-configured app through native Shortcuts on iPad and capture the exact app build SHA and SDK pin.

## Edges and compatibility

Use the SDK's main-actor ownership for scene measurement and ensure startup is idempotent. Verify cold state, cached stale data, invalid explicit Window ID, multiple plausible windows, and positions after pure drag or rotation when a valid active scene exists. Check the serialization values and localized titles independently. Geometry may be unavailable for some scenes or presentation modes. Existing persisted user and library data require no migration.

## Acceptance

On an iPad release-configured Asufa build, both native actions are discoverable by their localized titles. A Shortcuts workflow can select the typed fields, receive the canonical position, and distinguish an active read from stale or unavailable data. The action does not foreground Asufa or move or resize it. The build's non-app targets do not contain either registration. Existing Asufa action regressions pass.

