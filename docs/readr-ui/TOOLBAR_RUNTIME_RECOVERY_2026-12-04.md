# Native reader toolbar runtime recovery

Candidate 1285641 compiled but failed first real seeded TXT open and timed out during teardown.
Historical 1053/1054 samples record UIKit hosting-view trait/layout recursion.
The follow-up isolates document theme traits from toolbar and inspector hosts,
uses Readr's native navigation title, keeps the native ToolbarItem groups,
and binds the original inspector to a stable State synchronized on route changes.
The native PDF thumbnail preference remains in the existing AppStorage key.
No reader engine, persisted record, provider, or library navigation contract changes.

This is a candidate correction, not runtime acceptance. Verify a real TXT/PDF
open before the focused toolbar, inspector, Appearance, Contents, search and RTL gates.
