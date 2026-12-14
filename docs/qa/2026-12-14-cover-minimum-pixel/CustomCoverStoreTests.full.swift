// Purpose: Tests for CustomCoverStore — saving, loading, removing custom
// book cover images per fingerprint key.
//
// @coordinates-with: CustomCoverStore.swift, LibraryBookItem.swift

import Testing
import UIKit
import PDFKit
@testable import vreader

@Suite("CustomCoverStore")
struct CustomCoverStoreTests {

    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomCoverStoreTests_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cleanup(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeTestImage(color: UIColor = .red) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10), format: format)
        return renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        }
    }

    private func makeLargeImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024), format: format)
        return renderer.image { ctx in
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        }
    }

    @Test func nativePDFPreview_isBoundedAndDoesNotChangeCustomCover() async throws {
        let base = makeTempDir()
        defer { cleanup(base) }
        let url = base.appendingPathComponent("book.pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 800, height: 1200))
        try renderer.writePDF(to: url) { context in
            context.beginPage()
            UIColor.red.setFill()
            context.cgContext.fill(CGRect(x: 40, y: 40, width: 600, height: 400))
        }
        let bytes = try #require(BookCoverPreviewRenderer.pdfThumbnailData(url: url))
        let image = try #require(UIImage(data: bytes))
        #expect(max(image.size.width, image.size.height) <= 600)
        #expect(image.size.height > image.size.width)
        let key = "pdf:preview:1"
        let cache = BookCoverPreviewStore(directory: base.appendingPathComponent("cache"))
        try CustomCoverStore.saveCover(makeTestImage(), for: key, baseDirectory: base)
        let custom = try Data(contentsOf: CustomCoverStore.coverPath(for: key, baseDirectory: base))
        await cache.rememberCatalogPDF(key: key, url: url)
        #expect(await cache.preview(for: key, source: .catalog) == bytes)
        #expect(try Data(contentsOf: CustomCoverStore.coverPath(for: key, baseDirectory: base)) == custom)
        #expect(BookCoverPreviewRenderer.pdfThumbnailData(url: base.appendingPathComponent("missing.pdf")) == nil)
    }

    @Test func remoteThumbnailValidatesIdentityAndCachesWithoutAnotherRequest() async throws {
        let base = makeTempDir()
        defer { cleanup(base) }
        let bytes = try #require(makeTestImage().pngData())
        let probe = ThumbnailProbe(response: .image(bytes))
        let store = BookCoverPreviewStore(directory: base, thumbnailLoader: { await probe.fetch($0) })
        #expect(HebrewBooksThumbnailTransport.url(bookID: 65379)?.absoluteString
            == "https://hebrewbooks.org/thumbs/65379.png")
        #expect(HebrewBooksThumbnailTransport.url(bookID: 0) == nil)
        #expect(HebrewBooksThumbnailTransport.url(bookID: 1_000_000) == nil)
        #expect(await store.preview(for: "hb:1", source: .hebrewBooks(bookID: 2)) == nil)
        #expect(await probe.requests.isEmpty)
        async let first = store.preview(for: "hb:65379", source: .hebrewBooks(bookID: 65379))
        async let second = store.preview(for: "hb:65379", source: .hebrewBooks(bookID: 65379))
        let results = await [first, second]
        #expect(results.allSatisfy { $0 == bytes })
        #expect(await probe.requests == [65379])
        let reopened = BookCoverPreviewStore(directory: base, thumbnailLoader: { await probe.fetch($0) })
        #expect(await reopened.preview(for: "hb:65379", source: .hebrewBooks(bookID: 65379)) == bytes)
        #expect(await probe.requests == [65379])
    }

    @Test func remoteThumbnailRejectsInvalidContentAndRespectsBackoff() async throws {
        let base = makeTempDir()
        defer { cleanup(base) }
        let invalid = ThumbnailProbe(response: .image(Data("<html>denied</html>".utf8)))
        let store = BookCoverPreviewStore(directory: base, thumbnailLoader: { await invalid.fetch($0) })
        #expect(await store.preview(for: "hb:1", source: .hebrewBooks(bookID: 1)) == nil)
        #expect(await store.preview(for: "hb:1", source: .hebrewBooks(bookID: 1)) == nil)
        #expect(await invalid.requests == [1])
        let throttled = ThumbnailProbe(response: .throttled)
        let limited = BookCoverPreviewStore(directory: base, thumbnailLoader: { await throttled.fetch($0) })
        #expect(await limited.preview(for: "hb:2", source: .hebrewBooks(bookID: 2)) == nil)
        #expect(await limited.preview(for: "hb:3", source: .hebrewBooks(bookID: 3)) == nil)
        #expect(await throttled.requests == [2])
        #expect(HebrewBooksThumbnailTransport.validatedPNG(Data(repeating: 0, count: 1_048_577)) == nil)
    }

    @Test func remoteThumbnailConcurrencyIsBoundedAcrossDifferentBooks() async throws {
        let base = makeTempDir()
        defer { cleanup(base) }
        let data = try #require(makeTestImage().pngData())
        let probe = ThumbnailProbe(response: .image(data))
        let store = BookCoverPreviewStore(directory: base, thumbnailLoader: { await probe.fetch($0) })
        let results = await withTaskGroup(of: Data?.self, returning: [Data?].self) { group in
            for id in 1...6 {
                group.addTask { await store.preview(for: "hb:\(id)", source: .hebrewBooks(bookID: id)) }
            }
            var results: [Data?] = []
            for await data in group { results.append(data) }
            return results
        }
        #expect(results.count == 6)
        #expect(results.allSatisfy { $0 == data })
        #expect(await probe.peak <= 2)
        #expect(await probe.requests.count == 6)
    }

    // MARK: - coverPath

    @Test func coverPath_uniquePerBook() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let path1 = CustomCoverStore.coverPath(for: "epub:abc123:1024", baseDirectory: baseDir)
        let path2 = CustomCoverStore.coverPath(for: "epub:def456:2048", baseDirectory: baseDir)
        #expect(path1 != path2)
    }

    @Test func coverPath_sanitizesColons() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let path = CustomCoverStore.coverPath(for: "epub:abc:123", baseDirectory: baseDir)
        #expect(!path.lastPathComponent.contains(":"))
        #expect(path.pathExtension == "jpg")
    }

    // MARK: - saveCover

    @Test func setCover_savesImageToDisk() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let image = makeTestImage()
        let key = "epub:save_test:1024"
        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        let path = CustomCoverStore.coverPath(for: key, baseDirectory: baseDir)
        #expect(FileManager.default.fileExists(atPath: path.path))
    }

    @Test func setCover_replacesExisting() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:replace_test:1024"
        let image1 = makeTestImage(color: .red)
        let image2 = makeTestImage(color: .green)
        try CustomCoverStore.saveCover(image1, for: key, baseDirectory: baseDir)
        let data1 = try Data(contentsOf: CustomCoverStore.coverPath(for: key, baseDirectory: baseDir))
        try CustomCoverStore.saveCover(image2, for: key, baseDirectory: baseDir)
        let data2 = try Data(contentsOf: CustomCoverStore.coverPath(for: key, baseDirectory: baseDir))
        #expect(FileManager.default.fileExists(atPath: CustomCoverStore.coverPath(for: key, baseDirectory: baseDir).path))
        #expect(UIImage(data: data1) != nil)
        #expect(UIImage(data: data2) != nil)
    }

    @Test func setCover_resizesLargeImage() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:resize_test:1024"
        let largeImage = makeLargeImage()
        #expect(largeImage.size.width == 1024)
        #expect(largeImage.size.height == 1024)
        try CustomCoverStore.saveCover(largeImage, for: key, baseDirectory: baseDir)
        let loadedImage = CustomCoverStore.loadCover(for: key, baseDirectory: baseDir)
        #expect(loadedImage != nil)
        #expect(loadedImage!.size.width <= 512)
        #expect(loadedImage!.size.height <= 512)
    }

    @Test func setCover_preservesSinglePixelWidthWhenResizingTallImage() throws {
        try assertThinCoverRoundTrip(
            inputSize: CGSize(width: 1, height: 2048),
            expectedWidth: 1, expectedHeight: 512,
            key: "epub:thin_tall:2048", fileName: "epub_thin_tall_2048.jpg"
        )
    }

    @Test func setCover_preservesSinglePixelHeightWhenResizingWideImage() throws {
        try assertThinCoverRoundTrip(
            inputSize: CGSize(width: 2048, height: 1),
            expectedWidth: 512, expectedHeight: 1,
            key: "epub:thin_wide:2048", fileName: "epub_thin_wide_2048.jpg"
        )
    }

    private func assertThinCoverRoundTrip(
        inputSize: CGSize, expectedWidth: Int, expectedHeight: Int,
        key: String, fileName: String
    ) throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        // Synthetic geometry is needed for this exact pixel-boundary regression.
        // Both source dimensions are positive; only production resizing can zero one.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: inputSize, format: format)
        let image = renderer.image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(origin: .zero, size: inputSize))
        }
        let sourcePixels = try #require(image.cgImage)
        #expect(sourcePixels.width == Int(inputSize.width))
        #expect(sourcePixels.height == Int(inputSize.height))

        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        let path = CustomCoverStore.coverPath(for: key, baseDirectory: baseDir)
        let expectedPath = baseDir.appendingPathComponent("CustomCovers", isDirectory: true)
            .appendingPathComponent(fileName)
        #expect(path == expectedPath)
        #expect(CustomCoverStore.hasCover(for: key, baseDirectory: baseDir))
        let data = try Data(contentsOf: path)
        #expect(data.starts(with: [0xFF, 0xD8, 0xFF]), "The saved cover remains JPEG")
        let loaded = try #require(CustomCoverStore.loadCover(for: key, baseDirectory: baseDir))
        let pixels = try #require(loaded.cgImage)
        #expect((1...512).contains(pixels.width))
        #expect((1...512).contains(pixels.height))
        #expect(pixels.width == expectedWidth)
        #expect(pixels.height == expectedHeight)
    }

    @Test func setCover_doesNotUpscaleSmallImage() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:small_test:1024"
        let smallImage = makeTestImage()
        try CustomCoverStore.saveCover(smallImage, for: key, baseDirectory: baseDir)
        let loadedImage = CustomCoverStore.loadCover(for: key, baseDirectory: baseDir)
        #expect(loadedImage != nil)
        #expect(loadedImage!.size.width <= 10)
        #expect(loadedImage!.size.height <= 10)
    }

    // MARK: - loadCover

    @Test func getCover_returnsNil_whenNoCover() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let result = CustomCoverStore.loadCover(for: "epub:no_cover:999", baseDirectory: baseDir)
        #expect(result == nil)
    }

    @Test func getCover_returnsImage_whenCoverSet() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:load_test:1024"
        let image = makeTestImage()
        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        let loaded = CustomCoverStore.loadCover(for: key, baseDirectory: baseDir)
        #expect(loaded != nil)
    }

    // MARK: - removeCover

    @Test func removeCover_deletesFile() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:remove_test:1024"
        let image = makeTestImage()
        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        #expect(CustomCoverStore.hasCover(for: key, baseDirectory: baseDir))
        try CustomCoverStore.removeCover(for: key, baseDirectory: baseDir)
        #expect(!CustomCoverStore.hasCover(for: key, baseDirectory: baseDir))
        let path = CustomCoverStore.coverPath(for: key, baseDirectory: baseDir)
        #expect(!FileManager.default.fileExists(atPath: path.path))
    }

    @Test func removeCover_noOpWhenNoCover() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        try CustomCoverStore.removeCover(for: "epub:nonexistent:999", baseDirectory: baseDir)
    }

    // MARK: - hasCover

    @Test func hasCover_falseWhenNoCover() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        #expect(!CustomCoverStore.hasCover(for: "epub:no_cover:111", baseDirectory: baseDir))
    }

    @Test func hasCover_trueAfterSave() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:has_test:1024"
        let image = makeTestImage()
        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        #expect(CustomCoverStore.hasCover(for: key, baseDirectory: baseDir))
    }

    @Test func hasCover_falseAfterRemove() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let key = "epub:has_remove_test:1024"
        let image = makeTestImage()
        try CustomCoverStore.saveCover(image, for: key, baseDirectory: baseDir)
        try CustomCoverStore.removeCover(for: key, baseDirectory: baseDir)
        #expect(!CustomCoverStore.hasCover(for: key, baseDirectory: baseDir))
    }

    // MARK: - Edge Cases

    @Test func emptyFingerprintKey_handledGracefully() throws {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let image = makeTestImage()
        try CustomCoverStore.saveCover(image, for: "", baseDirectory: baseDir)
        let loaded = CustomCoverStore.loadCover(for: "", baseDirectory: baseDir)
        #expect(loaded != nil)
    }

    @Test func fingerprintKey_withSlashes_sanitized() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let path = CustomCoverStore.coverPath(for: "epub:abc/def:123", baseDirectory: baseDir)
        #expect(!path.lastPathComponent.contains("/"))
    }

    @Test func coverPath_isUnderCustomCoversSubdirectory() {
        let baseDir = makeTempDir()
        defer { cleanup(baseDir) }
        let path = CustomCoverStore.coverPath(for: "epub:abc:123", baseDirectory: baseDir)
        #expect(path.pathComponents.contains("CustomCovers"))
    }
}


private actor ThumbnailProbe {
    private let response: HebrewBooksThumbnailTransport.Response
    private(set) var requests: [Int] = []
    private(set) var peak = 0
    private var active = 0
    init(response: HebrewBooksThumbnailTransport.Response) { self.response = response }
    func fetch(_ id: Int) async -> HebrewBooksThumbnailTransport.Response {
        requests.append(id)
        active += 1
        peak = max(peak, active)
        try? await Task.sleep(for: .milliseconds(80))
        active -= 1
        return response
    }
}
