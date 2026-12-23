#if canImport(UIKit)
// Purpose: Manages saving, loading, and deleting custom cover images for books.
// Covers are stored as JPEG files in <baseDirectory>/CustomCovers/<sanitizedKey>.jpg.
//
// Key decisions:
// - JPEG compression at quality 0.8 to balance size and quality.
// - Images are resized to max 512x512 before saving (no upscaling).
// - Fingerprint keys are sanitized (colons, slashes replaced) for filesystem safety.
// - All methods accept an optional baseDirectory for testability (defaults to App Support).
// - Enum with static methods — no instance state needed.
//
// @coordinates-with: LibraryView.swift, BookCardView.swift, BookRowView.swift, LibraryBookItem.swift,
//   PersistenceActor+Library.swift, BookImporter.swift

import UIKit

enum CustomCoverStore {

    // MARK: - Constants

    private static let subdirectory = "CustomCovers"
    private static let jpegQuality: CGFloat = 0.8
    private static let maxDimension: CGFloat = 512

    // MARK: - Public API

    /// Returns the file URL where a custom cover would be stored for the given key.
    static func coverPath(
        for fingerprintKey: String,
        baseDirectory: URL? = nil
    ) -> URL {
        let base = baseDirectory ?? defaultBaseDirectory
        let dir = base.appendingPathComponent(subdirectory, isDirectory: true)
        let safeName = sanitize(fingerprintKey)
        return dir.appendingPathComponent(safeName).appendingPathExtension("jpg")
    }

    /// Saves a cover image for the given book, resizing if necessary.
    /// Replaces any existing custom cover.
    static func saveCover(
        _ image: UIImage,
        for fingerprintKey: String,
        baseDirectory: URL? = nil
    ) throws {
        let path = coverPath(for: fingerprintKey, baseDirectory: baseDirectory)
        let dir = path.deletingLastPathComponent()

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let resized = resizeIfNeeded(image, maxDimension: maxDimension)
        guard let data = resized.jpegData(compressionQuality: jpegQuality) else {
            throw CustomCoverError.encodingFailed
        }

        try data.write(to: path, options: .atomic)
    }

    /// Loads the custom cover image for the given book, or nil if none exists.
    static func loadCover(
        for fingerprintKey: String,
        baseDirectory: URL? = nil
    ) -> UIImage? {
        let path = coverPath(for: fingerprintKey, baseDirectory: baseDirectory)
        guard FileManager.default.fileExists(atPath: path.path) else { return nil }
        return UIImage(contentsOfFile: path.path)
    }

    /// Removes the custom cover for the given book. No-op if none exists.
    static func removeCover(
        for fingerprintKey: String,
        baseDirectory: URL? = nil
    ) throws {
        let path = coverPath(for: fingerprintKey, baseDirectory: baseDirectory)
        guard FileManager.default.fileExists(atPath: path.path) else { return }
        try FileManager.default.removeItem(at: path)
    }

    /// Returns true if a custom cover exists for the given book.
    static func hasCover(
        for fingerprintKey: String,
        baseDirectory: URL? = nil
    ) -> Bool {
        let path = coverPath(for: fingerprintKey, baseDirectory: baseDirectory)
        return FileManager.default.fileExists(atPath: path.path)
    }

    // MARK: - Private

    private static var defaultBaseDirectory: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    /// Sanitizes a fingerprint key for use as a filename.
    /// Replaces colons, slashes, and other unsafe characters with underscores.
    private static func sanitize(_ key: String) -> String {
        let unsafe = CharacterSet.alphanumerics.inverted
        return key.unicodeScalars
            .map { unsafe.contains($0) ? "_" : String($0) }
            .joined()
    }

    /// Resizes the image so that neither pixel dimension exceeds maxDimension.
    /// Does not upscale — returns the original if it is already small enough.
    /// Uses scale 1.0 so JPEG output dimensions match exactly.
    private static func resizeIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        // Use pixel dimensions to avoid scale mismatch when saving as JPEG.
        let pixelWidth = CGFloat(image.cgImage?.width ?? Int(image.size.width * image.scale))
        let pixelHeight = CGFloat(image.cgImage?.height ?? Int(image.size.height * image.scale))
        guard pixelWidth > maxDimension || pixelHeight > maxDimension else {
            return image
        }

        let ratio = min(maxDimension / pixelWidth, maxDimension / pixelHeight)
        let newSize = CGSize(
            width: max(1, (pixelWidth * ratio).rounded(.down)),
            height: max(1, (pixelHeight * ratio).rounded(.down))
        )

        // Render at scale 1.0 so the output image's point size equals its pixel size.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// MARK: - Errors

enum CustomCoverError: Error, LocalizedError {
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return String(localized: "Failed to encode image as JPEG.")
        }
    }
}

#endif

import Foundation
import PDFKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// First-page artwork, independent of the user's custom cover.
enum BookCoverPreviewRenderer {
    static func pdfThumbnailData(url: URL, maximumDimension: CGFloat = 600) -> Data? {
        guard maximumDimension.isFinite, maximumDimension >= 1,
              maximumDimension <= 1024,
              let document = PDFDocument(url: url), !document.isLocked,
              let page = document.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .cropBox)
        guard bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = min(1, maximumDimension / max(bounds.width, bounds.height))
        let size = CGSize(width: max(1, floor(bounds.width * scale)),
                          height: max(1, floor(bounds.height * scale)))
        let thumbnail = page.thumbnail(of: size, for: .cropBox)
        #if canImport(UIKit)
        return thumbnail.pngData()
        #elseif canImport(AppKit)
        guard let tiff = thumbnail.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
        #else
        return nil
        #endif
    }
}

import ImageIO

/// Official title-page thumbnail link, not the full PDF or an undocumented API.
/// https://github.com/hebrewbooks/developers.hebrewbooks.org/blob/main/docs/linking/books.md
enum HebrewBooksThumbnailTransport {
    enum Response: Sendable {
        case image(Data)
        case unavailable
        case throttled
    }

    static let maximumBytes = 1_048_576
    static let maximumDimension = 2_048

    static func url(bookID: Int) -> URL? {
        guard (1...999_999).contains(bookID) else { return nil }
        return URL(string: "https://hebrewbooks.org/thumbs/\(bookID).png")
    }

    private static func allows(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return false }
        return ["hebrewbooks.org", "www.hebrewbooks.org", "beta.hebrewbooks.org"]
            .contains(url.host?.lowercased() ?? "")
    }

    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(HebrewBooksThumbnailTransport.allows(request.url) ? request : nil)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.httpMaximumConnectionsPerHost = 2
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }()

    /// Check size, actual format and image dimensions before the bytes reach UI.
    static func validatedPNG(_ data: Data) -> Data? {
        guard data.count <= maximumBytes,
              data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]),
              let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(imageSource) == 1,
              CGImageSourceGetStatus(imageSource) == .statusComplete,
              let props = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
              let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...maximumDimension).contains(width),
              (1...maximumDimension).contains(height),
              CGImageSourceCreateImageAtIndex(imageSource, 0, nil) != nil else { return nil }
        return data
    }

    static func fetch(bookID: Int) async -> Response {
        guard let url = url(bookID: bookID) else { return .unavailable }
        var request = URLRequest(url: url)
        request.setValue("\(AppBrand.userAgent) (+HebrewBooks)", forHTTPHeaderField: "User-Agent")
        request.setValue("image/png", forHTTPHeaderField: "Accept")
        do {
            let (stream, response) = try await session.bytes(for: request)
            defer { stream.task.cancel() }
            guard let response = response as? HTTPURLResponse, allows(response.url) else { return .unavailable }
            // Respect denial and throttling. Do not try alternate endpoints.
            if response.statusCode == 403 || response.statusCode == 429 { return .throttled }
            guard response.statusCode == 200,
                  response.mimeType?.lowercased() == "image/png",
                  response.expectedContentLength <= Int64(maximumBytes) else { return .unavailable }
            var data = Data()
            for try await byte in stream {
                guard !Task.isCancelled, data.count < maximumBytes else { return .unavailable }
                data.append(byte)
            }
            guard let valid = validatedPNG(data) else { return .unavailable }
            return .image(valid)
        } catch {
            return .unavailable
        }
    }
}

#if canImport(UIKit)
import CryptoKit

/// Disposable artwork only. Never stores or replaces a custom cover.
/// Catalog requests use only the documented small PNG thumbnail; no full PDF download.
actor BookCoverPreviewStore {
    static let shared = BookCoverPreviewStore()

    enum Source: Hashable, Sendable {
        case local(format: String)
        case catalog
        case hebrewBooks(bookID: Int)
    }

    private let memory = NSCache<NSString, NSData>()
    private let disk: URL
    private var pending: [String: Task<Data?, Never>] = [:]
    private let fileManager = FileManager.default
    private let diskBudget = 64 * 1024 * 1024
    typealias ThumbnailLoader = @Sendable (Int) async -> HebrewBooksThumbnailTransport.Response
    private let thumbnailLoader: ThumbnailLoader
    private var remotePending: [String: Task<HebrewBooksThumbnailTransport.Response, Never>] = [:]
    private var retryAfter: [String: Date] = [:]
    private var remoteBlockedUntil: Date = .distantPast

    private let maxRemoteRequests = 2

    init(directory: URL? = nil,
         thumbnailLoader: @escaping ThumbnailLoader = { await HebrewBooksThumbnailTransport.fetch(bookID: $0) }) {
        self.thumbnailLoader = thumbnailLoader
        disk = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BookCoverPreviews-v1", isDirectory: true)
        memory.totalCostLimit = 24 * 1024 * 1024
        memory.countLimit = 128
    }

    func preview(for key: String, source: Source) async -> Data? {
        switch source {
        case .catalog:
            return cached("catalog:" + key)
        case .hebrewBooks(let bookID):
            guard key == "hb:\(bookID)", HebrewBooksThumbnailTransport.url(bookID: bookID) != nil else { return nil }
            return await remoteThumbnail(bookID: bookID, cacheKey: "catalog:" + key)
        case .local(let format):
            let format = format.lowercased()
            guard ["pdf", "epub", "mobi", "azw3"].contains(format) else { return nil }
            let url = ImportedBookFileURL.resolveExisting(fingerprintKey: key, format: format)
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  let size = attributes[.size] as? NSNumber, size.int64Value > 0 else { return nil }
            let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let cacheKey = "local:" + key + ":" + format + ":" + size.stringValue + ":" + String(modified)
            if let data = cached(cacheKey) { return data }
            if let job = pending[cacheKey] { return await job.value }
            let job = Task<Data?, Never> {
                if format == "pdf" {
                    return BookCoverPreviewRenderer.pdfThumbnailData(url: url)
                }
                // Reuse the original VReader extraction pipeline, including
                // EPUB cover-path fallbacks and the native MOBI extractor.
                let extractor: any MetadataExtractor = format == "epub"
                    ? EPUBMetadataExtractor() : AZW3MetadataExtractor()
                guard let image = await extractor.extractCoverImage(from: url) else { return nil }
                let pixelWidth = CGFloat(image.cgImage?.width ?? Int(image.size.width * image.scale))
                let pixelHeight = CGFloat(image.cgImage?.height ?? Int(image.size.height * image.scale))
                guard pixelWidth > 0, pixelHeight > 0 else { return nil }
                let scale = min(1, 600 / max(pixelWidth, pixelHeight))
                let target = CGSize(width: max(1, floor(pixelWidth * scale)),
                                    height: max(1, floor(pixelHeight * scale)))
                let options = UIGraphicsImageRendererFormat()
                options.scale = 1
                return UIGraphicsImageRenderer(size: target, format: options)
                    .image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
                    .jpegData(compressionQuality: 0.85)
            }
            pending[cacheKey] = job
            let data = await job.value
            pending[cacheKey] = nil
            if let data { store(data, key: cacheKey) }
            return data
        }
    }

    private func remoteThumbnail(bookID: Int, cacheKey: String) async -> Data? {
        let deadline = Date().addingTimeInterval(16)
        // Wait only while a visible card still wants a cover. At most two
        // network jobs; requests for the same key share one in-flight task.
        while !Task.isCancelled {
            if let data = cached(cacheKey) { return data }
            let now = Date()
            if now < remoteBlockedUntil || now < (retryAfter[cacheKey] ?? .distantPast) { return nil }
            if let task = remotePending[cacheKey] {
                let response = await task.value
                if let data = cached(cacheKey) { return data }
                if case .image(let data) = response {
                    return HebrewBooksThumbnailTransport.validatedPNG(data)
                }
                return nil
            }
            if remotePending.count >= maxRemoteRequests {
                guard now < deadline else { return nil }
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return nil }
                continue
            }
            let loader = thumbnailLoader
            let task = Task { await loader(bookID) }
            remotePending[cacheKey] = task
            let response = await task.value
            remotePending[cacheKey] = nil
            // Prefer any first page already supplied by a normal book download.
            if let data = cached(cacheKey) { return data }
            if case .image(let data) = response,
               let valid = HebrewBooksThumbnailTransport.validatedPNG(data) {
                store(valid, key: cacheKey)
                return valid
            }
            let failedAt = Date()
            if case .throttled = response {
                remoteBlockedUntil = failedAt.addingTimeInterval(600)
            }
            if retryAfter.count >= 512 {
                retryAfter = retryAfter.filter { $0.value > failedAt }
                if retryAfter.count >= 512 { retryAfter.removeAll(keepingCapacity: true) }
            }
            retryAfter[cacheKey] = failedAt.addingTimeInterval(300)
            return nil
        }
        return nil
    }

    func rememberCatalogPDF(key: String, url: URL) {
        guard let data = BookCoverPreviewRenderer.pdfThumbnailData(url: url) else { return }
        store(data, key: "catalog:" + key)
    }

    private func cacheURL(_ key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return disk.appendingPathComponent(digest + ".image")
    }

    private func cached(_ key: String) -> Data? {
        if let value = memory.object(forKey: key as NSString) { return value as Data }
        let url = cacheURL(key)
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize, size > 0, size <= 4 * 1024 * 1024,
              let data = try? Data(contentsOf: url) else { return nil }
        memory.setObject(data as NSData, forKey: key as NSString, cost: data.count)
        try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return data
    }

    private func store(_ data: Data, key: String) {
        guard !data.isEmpty, data.count <= 4 * 1024 * 1024 else { return }
        memory.setObject(data as NSData, forKey: key as NSString, cost: data.count)
        do {
            try fileManager.createDirectory(at: disk, withIntermediateDirectories: true)
            try data.write(to: cacheURL(key), options: .atomic)
            trimDisk()
        } catch { /* Cover cache failures never block the reader. */ }
    }

    private func trimDisk() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let files = try? fileManager.contentsOfDirectory(at: disk,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return }
        let entries = files.compactMap { url -> (URL, Int, Date)? in
            guard url.pathExtension == "image",
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let size = values.fileSize else { return nil }
            return (url, size, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var total = entries.reduce(0) { $0 + $1.1 }
        for (url, size, _) in entries where total > diskBudget {
            if (try? fileManager.removeItem(at: url)) != nil { total -= size }
        }
    }
}
#endif
