# Nook presentation foundation — WI1

Base: `51732e33ee852d09691c3dbcc6c6959a02c02992`.
Scope: new `NookKit.ReaderPresentationSession`, focused tests, explicit test
target registration/linkage, and architecture documentation. No SwiftUI caller,
Store, Article model, package pin, book engine or original reader UI changes.

## Reason for this work

Source inspection found shared presentation state in the regular article reader,
while compact navigation also keeps a local article. Browser Next updates the
shared selection without necessarily replacing that compact value. Existing
nil-coalescing also conflates absent and deliberately empty overrides. The new
component supplies the isolated owner needed for a subsequent reviewed UI change;
adding the component alone does not fix these caller paths.

## Contract and independent verification

The owner keeps one original Article snapshot, a captured ordered ID queue,
optional browser mode and transient owner/revision request identity. It retains
no second library or queued body snapshots. Confirmed removal is different from
unavailable lookup. Explicit close, suspension, preview, advance and single-use
completion have separate defined behavior. All state transitions are MainActor
isolated, and lookup/preference reentrancy cannot overwrite a newer transition.

The frozen WI1 plan received independent review before tests were authored.
Tests were written independently before production source. The initial actual
SwiftPM run failed with `cannot find type 'ReaderPresentationSession' in scope`.
That is an honest compile-RED for a new type, not a reproduced UI failure.

The unchanged 36 tests then compiled and passed against the new production file
and the complete original `ReaderModels.swift` and `ReaderViewMode.swift`.
The original `Localizable.xcstrings` was copied as a resource so SwiftPM generated
its real bundle accessor; localization itself was not accepted by this proof.

| Exact proof input | SHA-256 |
| --- | --- |
| New production component | `9a256d657f6da4af49a815de1314adf97235d06b4161180f59c29f1cc2d206bd` |
| Frozen test file | `0f37b43e33f1881dd378c549d9ff360ae27c91d81bfd08a6c0e2a57915f5a5b6` |
| Original ReaderModels.swift | `31c2dcbcf963c04cbcabb73317d83f45baba252b761a39bd108f13879ba8982d` |
| Original ReaderViewMode.swift | `cff1ce7db11978a4d63f39cd236088a956e45a78e01787daf99e69c95174acf0` |
| Original Localizable.xcstrings | `76881cdce6e2719a3de7a508887fc869107e2043d647ac0c506744ae4b5f9535` |

Compile-RED completed at 2026-12-14 01:33:21 UTC, exit 1. GREEN completed at
01:34:22 UTC, exit 0, with 36 Swift Testing tests in one suite passing. Both runs
used one SwiftPM job, disabled automatic package resolution and explicit local
scratch/cache paths. Neither timed out or left an owned process group. Original
Nook package and application builds were not performed by this focused proof.

## Remaining integration gates

The next change must implement an ordering-safe lifetime protocol for compact
navigation bindings and browser dismissals. The original browser content needs
per-article identity so URL/Safari/translation state cannot cross articles.
Saved-link success, error and busy cleanup must all belong to the matching
request; its domain save remains the existing Store API. Offline stand-ins and
actual deletion tombstones must be resolved through the original Store engine.

Those UI and Store changes, native Back/resize/browser behavior, two-window
acceptance, whole-package/app regression, signing and distribution are not
accepted by this foundation proof. Existing failure evidence stays unchanged.

## Final source and membership review

Independent review accepted the exact production and test pins above, with no
Critical, High or Medium finding against WI1. The separate Xcode registration
delta received independent review and actual Apple plutil validation. It adds
11 PBX lines and two project.yml lines, with no deletion. The new test is in
vreaderTests Sources/Views and links the existing local NookKit product through
the test Frameworks phase and package dependency.

Parsed comparison preserved 4,449 of 4,453 old project objects exactly; the only
old-object changes are additions to four test arrays. Four planned objects were
added. App target, settings, old IDs, package references and dependency pins
remain unchanged. This structural proof is not whole-app compilation.
