# Changes

## 2026-12-27

### AI assistant settings read the wrong store

- **Before** — Hanlin's settings, which have their own `NavigationStack`, opened inside a second one. SwiftUI merged the two, so every page pushed from there used Asufot's store. The provider list and the prompt library were empty, and saving the user details reported success without saving.
- **Now** — All six entry points present `NavonSettingsDestination` as the root of a sheet. The row in Settings opens a sheet, like the other entry points, instead of pushing.
- **Why** — Pushed pages take their environment from the outermost stack.
- **Do not break** — Never wrap or push `NavonSettingsDestination` in a `NavigationStack`. Guarded by `testSettingsRetainsStorageReadingAndAIEntries`.

## 2026-12-26

### Hanlin read delivery

- **Before** — Hanlin `71a49a32` needed a hand-pasted patch for the final read delivery check.
- **Now** — The locked SDK includes `HanlinApplicationReadDeliveryAuthority`.
- **Why** — A fresh checkout can build without editing SDK sources.
- **Do not break** — Keep `NavonReaderTools` conforming to the protocol and recheck access before delivering a read.

### GitHub build inputs

- **Before** — iTorahDiagnosticsKit came from `ssh://development-server`.
- **Now** — The project and lock use GitHub HTTPS at the same revision. The README explains setup and a test checks package sources and the Hanlin pin.
- **Why** — A fresh clone should build with GitHub access alone.
- **Do not break** — Keep package locations and pins in sync. The Hanlin pin needs the read delivery check, the main-queue save observer and the published document check. The installer needs Python 3.11. Fail the check if GitHub cannot verify the SDK.

### Asufot opening screen

- **Before** — The working branch had no Asufot opening.
- **Now** — The merged opening shows pages forming a book against the launch colour.
- **Why** — Give Asufot its own opening on a full launch.
- **Do not break** — Preserve direct document and link opening, second windows, Reduce Motion, permission texts, release signing and the libssh2 archive fix.
