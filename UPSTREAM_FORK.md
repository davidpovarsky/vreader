# Upstream & Fork Provenance (`vreader`)

- **Repository:** `davidpovarsky/vreader` (Downstream Fork)
- **Upstream Parent:** [`lllyys/vreader`](https://github.com/lllyys/vreader) (default branch: `main`)
- **Fork Default Branch:** `main`
- **Upstream License File:** `LICENSE`
- **Last Provenance Check:** `2026-12-21` (default branch behind upstream: `253`; active branch synced: `0`)

## Upstream / Downstream Boundaries

1. **Preserve Upstream Code & License Integrity:** Keep original upstream files, copyright headers, and `LICENSE` intact.
2. **Isolate iTorah Downstream Additions:** Place fork-specific features, Hebrew/RTL adaptations, Nook/Yuedu integrations, and tests in dedicated downstream modules whenever possible.
3. **Catalog & Hygiene Compliance:** Consult [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` before structural edits, and never commit agent evidence or logs inside the repository (see [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md)).

## Checking & Syncing Upstream Updates

```bash
git remote add upstream https://github.com/lllyys/vreader.git 2>/dev/null || true
git fetch upstream main
git log --oneline HEAD..upstream/main | head -n 30
```
