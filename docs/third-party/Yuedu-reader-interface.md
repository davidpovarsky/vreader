# Yuedu reading interface

Source: CHANG-JUI-LIN/Yuedu-reader, commit `cba03375ad378a69479ab37d89fd5f88970a0bcc`, MPL 2.0
([licence](Yuedu-LICENSE.txt)). The adapted files are in `vreader/Views/Reader/YueduKit/`, each with
its own notice and list of changes. Why it is here: [decision 0005](../decisions/0005-two-reading-interfaces.md).

| Here | From `Modules/Features/Reader/` unless noted |
|---|---|
| `YueduReaderBottomBar` | `ReaderModernBottomControlBar` |
| `YueduScrubSlider` | `SharedUI/Components/ScrubSlider` |
| `YueduReaderTopBar`, `YueduReaderBookCard` | `ReaderView+Toolbars`, `ReaderModernBookCard` |
| `YueduReaderThemePanel` | `ReaderQuickThemePanelView`, `ReadingStyleViews` |
| `YueduReaderContents` | `ReaderTOCViews`, `SharedUI/Components/ChapterListOrder` |
| `YueduReaderMarks` | `ReaderBookmarkListView`, `BookmarkSelectionList`, `ReaderBookmarkChapterGroup` |
| `YueduReaderTokens` | the reader values of `DSLayout`, `DSColor`, `DSAnimation`; the bookmark ribbon |

`ReaderContainerView+YueduKit.swift`, `Services/ReaderInterfaceKit.swift` and
`Resources/YueduReader.xcstrings` (English and Hebrew) are the host's own.
