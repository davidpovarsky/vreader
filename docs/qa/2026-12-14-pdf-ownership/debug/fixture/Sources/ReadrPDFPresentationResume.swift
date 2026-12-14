#if canImport(UIKit)
import Foundation

/// Device-local presentation values, independent of a live PDFKit object.
/// Page identity still comes from the unchanged canonical PDF locator.
struct ReadrPDFPresentationResume: Codable, Equatable, Sendable {
    let pageIndex: Int
    let pageCount: Int
    let pointX: Double
    let pointY: Double
    let scaleFactor: Double
    let autoScales: Bool
    let displayBox: Int

    var isValid: Bool {
        pageIndex >= 0 && pageCount > pageIndex && displayBox >= 0
            && pointX.isFinite && pointY.isFinite
            && scaleFactor.isFinite && scaleFactor > 0
    }
}

#endif
