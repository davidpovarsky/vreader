// Presentation preferences shared by the PDF host and its native toolbar.
// Like Readr's pdfShowsThumbnails, visibility persists across books. These
// keys do not alter per-book locators, PDF bytes or existing layout settings.
enum ReadrPDFPreferences {
    static let thumbnailsKey = "readrPDFShowsThumbnails"
    static let progressKey = "readrPDFShowsProgress"
    static let readingModeKey = "readrPDFReadingMode"
}
