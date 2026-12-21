# vreader · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`sync/gcp-preserve-20261221/vr-asufa-test-target-0eed-20261218`)

- **מאגר:** `davidpovarsky/vreader` · **ענף:** `sync/gcp-preserve-20261221/vr-asufa-test-target-0eed-20261218` · **בסיס מסונכרן:** `3fe6937c5c12` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `6,056` · **תיקיות קוד:** `333`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (sync/gcp-preserve-20261221/vr-asufa-test-target-0eed-20261218)

```text
  .cc-suite.md
  .claude/  (986)
  .codex/  (2)
  .gemini/  (2)
  .github/  (4)
  .gitignore
  AGENTS.md
  BUREAU.md
  CLAUDE.md
  Configuration/  (1)
  EVIDENCE_ARCHIVE.md
  Feature177Core.project.yml
  Feature177Mapping.project.yml
  GEMINI.md
  PROJECT_BOARD.md
  README.md
  TestPlans/  (2)
  Vendor/  (414)
  android/  (683)
  archive/  (23)
  canon/  (55)
  contracts/  (13)
  dev-docs/  (1630)
  docs/  (22)
  project.yml
  scripts/  (58)
  spikes/  (19)
  vreader/  (1151)
  vreader.xcodeproj/  (4)
  vreaderTests/  (862)
  vreaderUITests/  (113)
```

### התפלגות נתיבים (sync/gcp-preserve-20261221/vr-asufa-test-target-0eed-20261218)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| תיעוד | 1642 | `.cc-suite.md` · `.claude/README.md` |
| בדיקות | 1225 | `.claude/hooks/__tests__/check_audit_debt.test.sh` · `.claude/hooks/__tests__/check_codex_audit_artifact.test.sh` |
| משאבים ונכסים | 1088 | `.claude/cron-logs/.gitignore` · `.claude/settings.json` |
| מסכים וממשק | 718 | `Vendor/Readium/Sources/Navigator/CBZ/CBZNavigatorViewController.swift` · `Vendor/Readium/Sources/Navigator/CBZ/ImageViewController.swift` |
| מימוש | 694 | `.claude/hooks/check_audit_debt.sh` · `.claude/hooks/check_bash_file_edit.sh` |
| שירותים וליבה | 533 | `Vendor/Readium/Sources/Minizip/include/ioapi.h` · `Vendor/Readium/Sources/Minizip/ioapi.c` |
| מודלים וחוזים | 137 | `Vendor/Readium/Sources/Navigator/EPUB/Scripts/src/vendor/hypothesis/anchoring/types.ts` · `Vendor/Readium/Sources/Navigator/Preferences/Types.swift` |
| בנייה וכלים | 19 | `.codex/config.toml` · `.github/CODEOWNERS` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/vreader/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
