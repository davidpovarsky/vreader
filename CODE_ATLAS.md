# VReader · קורא ספרים

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`sync/gcp-preserve-20261221/cov07-merged-import-1221682432520677`)

- **מאגר:** `davidpovarsky/vreader` · **ענף:** `sync/gcp-preserve-20261221/cov07-merged-import-1221682432520677` · **בסיס מסונכרן:** `73836811922a` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `6,374` · **תיקיות קוד:** `361`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (sync/gcp-preserve-20261221/cov07-merged-import-1221682432520677)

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
  CODE_ATLAS.md
  Configuration/  (1)
  EVIDENCE_ARCHIVE.md
  Feature177Core.project.yml
  Feature177Mapping.project.yml
  GEMINI.md
  HanlinSDK.lock.json
  PROJECT_BOARD.md
  README.md
  TestPlans/  (2)
  Vendor/  (611)
  android/  (683)
  archive/  (23)
  canon/  (55)
  contracts/  (13)
  dev-docs/  (1630)
  docs/  (81)
  project.yml
  scripts/  (66)
  spikes/  (19)
  vreader/  (1192)
  vreader.xcodeproj/  (4)
  vreaderTests/  (870)
  vreaderUITests/  (116)
```

### התפלגות נתיבים (sync/gcp-preserve-20261221/cov07-merged-import-1221682432520677)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| תיעוד | 1649 | `.cc-suite.md` · `.claude/README.md` |
| בדיקות | 1253 | `.claude/hooks/__tests__/check_audit_debt.test.sh` · `.claude/hooks/__tests__/check_codex_audit_artifact.test.sh` |
| משאבים ונכסים | 1097 | `.claude/cron-logs/.gitignore` · `.claude/settings.json` |
| מימוש | 852 | `.claude/hooks/check_audit_debt.sh` · `.claude/hooks/check_bash_file_edit.sh` |
| מסכים וממשק | 804 | `Vendor/NookKit/Sources/NookKit/ArticlePreviewCache.swift` · `Vendor/NookKit/Sources/NookKit/ArticlePreviewHTML.swift` |
| שירותים וליבה | 553 | `Vendor/NookKit/Sources/NookKit/Calibration/CalibrationEngine.swift` · `Vendor/NookKit/Sources/NookKit/FaviconService.swift` |
| מודלים וחוזים | 146 | `Vendor/NookKit/Sources/NookKit/ArticleTableModel.swift` · `Vendor/NookKit/Sources/NookKit/Calibration/CalibrationModels.swift` |
| בנייה וכלים | 20 | `.codex/config.toml` · `.github/CODEOWNERS` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `main`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

**davidpovarsky/vreader** · [עץ הגרסה](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/) · 4,339 נתיבים

`main` · `fed0577a44f926f2ec6ccc98ac622e59134045da`

מקור ההשוואה — [lllyys/vreader](https://github.com/lllyys/vreader/tree/b996ab4d828a180ae4b23d0b07d045b3d318c34f) · b996ab4d828a180ae4b23d0b07d045b3d318c34f

## משימה לדוגמה · תיקון הצגת פרק EPUB

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| טיפול בפורמט | [`vreader/Services/EPUB`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/EPUB) | [`vreader/Services/EPUB/EPUBTypes.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/EPUB/EPUBTypes.swift) [ReadingDirection](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/EPUB/EPUBTypes.swift#L13) | זהה למקור |
| מודלי ספר | [`vreader/Models`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models) | [`vreader/Models/Book.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/Book.swift) [Book](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/Book.swift#L22) | זהה למקור |
| מצב מסך | [`vreader/ViewModels`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/ViewModels) | [`vreader/ViewModels/AIChatViewModel.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/ViewModels/AIChatViewModel.swift) [AIChatViewModel](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/ViewModels/AIChatViewModel.swift#L22) | זהה למקור |
| תצוגה | [`vreader/Views/Reader`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Reader) | [`vreader/Views/Reader/AISummaryTabView.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Reader/AISummaryTabView.swift) [AISummaryTabView](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Reader/AISummaryTabView.swift#L30) | זהה למקור |
| בדיקות | [`vreaderTests/Services`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services) | [`vreaderTests/Services/TTSServiceTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services/TTSServiceTests.swift) [TTSServiceStateTransitionTests](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services/TTSServiceTests.swift#L17) | זהה למקור |

לשינוי בפורמט יחיד השוו למסלול TXT. בדקו שמירת מיקום, חזרה מהספרייה וטעינה מחדש.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| ספרייה | [`vreader/Views/Library`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Library) | [`vreader/Views/Library/ShareSheet.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Library/ShareSheet.swift) [ShareSheet](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Library/ShareSheet.swift#L14) | זהה למקור |
| מיפוי מיקום | [`vreader/Services/TextMapping`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TextMapping) | [`vreader/Services/TextMapping/OffsetMap.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TextMapping/OffsetMap.swift) [OffsetMap](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TextMapping/OffsetMap.swift#L27) | זהה למקור |
| חיפוש | [`vreader/Services/Search`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/Search) | [`vreader/Services/Search/SearchService.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/Search/SearchService.swift) [SearchService](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/Search/SearchService.swift#L77) | זהה למקור |
| הקראה | [`vreader/Services/TTS`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TTS) | [`vreader/Services/TTS/TTSService.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TTS/TTSService.swift) [TTSService](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TTS/TTSService.swift#L20) | זהה למקור |
| לקוח Android | [`android/app`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/android/app) | [`android/app/src/main/kotlin/com/vreader/app/VReaderApp.kt`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/android/app/src/main/kotlin/com/vreader/app/VReaderApp.kt) [VReaderApp](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/android/app/src/main/kotlin/com/vreader/app/VReaderApp.kt#L48) | נתיב משותף שהשתנה |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`vreader.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader.xcodeproj/project.pbxproj) · [`vreader/Services/Foliate/JS/package.json`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/Foliate/JS/package.json)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`vreaderTests/Services`](https://github.com/davidpovarsky/vreader/tree/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services) · [`vreaderTests/SmokeTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/SmokeTests.swift) · [`vreaderUITests/VReaderUITests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderUITests/VReaderUITests.swift) · [`vreaderTests/Models/LocatorTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Models/LocatorTests.swift) · [`vreaderTests/App/AITestSetupTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/App/AITestSetupTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "vreader/Services/EPUB"
git diff --check
```

## עץ ברמה העליונה

```text
  .claude/  (780)
  .codex/  (2)
  .gemini/  (2)
  .github/  (2)
  AGENTS.md
  TestPlans/  (2)
  android/  (150)
  archive/  (23)
  contracts/  (13)
  dev-docs/  (1561)
  docs/  (14)
  scripts/  (22)
  spikes/  (19)
  vreader/  (944)
  vreader.xcodeproj/  (4)
  vreaderTests/  (719)
  vreaderUITests/  (74)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 40 | [`project.yml`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/project.yml) · [`scripts/sim-tap.sh`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/scripts/sim-tap.sh) |
| מימוש נוסף | 57 | [`android/app/src/main/kotlin/com/vreader/app/VReaderApp.kt`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/android/app/src/main/kotlin/com/vreader/app/VReaderApp.kt) · [`android/app/src/main/kotlin/com/vreader/app/MainActivity.kt`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/android/app/src/main/kotlin/com/vreader/app/MainActivity.kt) |
| בדיקות | 865 | [`vreaderTests/Services/TTSServiceTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services/TTSServiceTests.swift) · [`vreaderTests/Services/ImportErrorTests.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreaderTests/Services/ImportErrorTests.swift) |
| שירותים וגישור | 339 | [`vreader/Services/EPUB/ZIPReader.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/EPUB/ZIPReader.swift) · [`vreader/Services/TTS/TTSService.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/TTS/TTSService.swift) |
| מסכים ותצוגה | 289 | [`vreader/Views/Library/ShareSheet.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Library/ShareSheet.swift) · [`vreader/Views/Library/BookInfoSheet.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Views/Library/BookInfoSheet.swift) |
| מצב ובקרים | 105 | [`vreader/ViewModels/AIChatViewModel.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/ViewModels/AIChatViewModel.swift) · [`vreader/ViewModels/BackupViewModel.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/ViewModels/BackupViewModel.swift) |
| מודלים וחוזים | 90 | [`vreader/Models/Book.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/Book.swift) · [`vreader/Models/Locator.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/Locator.swift) |
| אחסון ונתונים | 12 | [`vreader/Services/BookContentCache.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/BookContentCache.swift) · [`vreader/Services/ReadingModeMigration.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/ReadingModeMigration.swift) |
| רכיבי ממשק | 45 | [`vreader/Models/ReaderTheme.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/ReaderTheme.swift) · [`vreader/Models/ReaderTheme+ToV2.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Models/ReaderTheme%2BToV2.swift) |
| ניווט ופעולות | 33 | [`vreader/Services/Search/BackgroundIndexingCoordinator.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/Search/BackgroundIndexingCoordinator.swift) · [`vreader/Services/PageNavigator.swift`](https://github.com/davidpovarsky/vreader/blob/fed0577a44f926f2ec6ccc98ac622e59134045da/vreader/Services/PageNavigator.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
