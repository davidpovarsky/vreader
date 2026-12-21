import SwiftData
import SwiftUI
import UIKit

/// Books going into the library and files going out of it, through the app's own importer and
/// exporters. Where an outgoing file goes is always the user's choice in the system share sheet.
@MainActor
struct NavonFileTools {
    let library: PersistenceActor
    /// The open book, for calls that name none.
    let openBookKey: String?
    let attachments: @MainActor () throws -> [URL]

    // MARK: In

    func importAttachment(_ input: JSONValue) async throws -> ToolResult {
        let files = try attachments()
        guard !files.isEmpty else { throw NavonToolRunner.Failure.message("No file is attached to this chat.") }
        let name = input["file_name"]?.stringValue ?? ""
        guard let file = files.last(where: { $0.lastPathComponent == name }) else {
            let names = files.map(\.lastPathComponent).joined(separator: ", ")
            throw NavonToolRunner.Failure.message("No attached file has that name. Attached: \(names)")
        }
        guard BookFormat.isSupportedExtension(file.pathExtension) else {
            throw NavonToolRunner.Failure.message("The library takes EPUB, PDF, TXT, Markdown and Kindle files.")
        }
        return await NavonDownloads.shared.add(key: file.absoluteString, title: nil, library: library) {
            let isScoped = file.startAccessingSecurityScopedResource()
            defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
            let copy = try Self.temporaryFile(named: file.lastPathComponent)
            try FileManager.default.copyItem(at: file, to: copy)
            return copy
        }
    }

    func importAddress(_ input: JSONValue) async throws -> ToolResult {
        let address = try NavonArticleTools.webAddress(input)
        guard let url = URL(string: address) else { throw NavonToolRunner.Failure.message("That is not a web address.") }
        return await NavonDownloads.shared.add(key: address, title: nil, library: library) {
            var request = URLRequest(url: url, timeoutInterval: 600)
            request.setValue("application/epub+zip, application/pdf, */*;q=0.5", forHTTPHeaderField: "Accept")
            let (file, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw NavonToolRunner.Failure.message("The site did not provide the file.")
            }
            guard let name = Self.bookName(suggested: response.suggestedFilename, mimeType: response.mimeType,
                                           url: response.url ?? url) else {
                throw NavonToolRunner.Failure.message("That address is not a book file. A web page can be saved as an article instead.")
            }
            let target = try Self.temporaryFile(named: name)
            try FileManager.default.moveItem(at: file, to: target)
            return target
        }
    }

    /// The file name with an extension the importer takes, or nil when this is not a book.
    nonisolated static func bookName(suggested: String?, mimeType: String?, url: URL) -> String? {
        let candidates = [suggested, url.lastPathComponent].compactMap { $0 }.filter { !$0.isEmpty }
        if let name = candidates.first(where: { BookFormat.isSupportedExtension(($0 as NSString).pathExtension) }) { return name }
        let byType = ["application/epub+zip": "epub", "application/pdf": "pdf", "application/x-mobipocket-ebook": "mobi"]
        guard let ext = mimeType.flatMap({ byType[$0.lowercased()] }) else { return nil }
        let stem = ((candidates.first ?? "book") as NSString).deletingPathExtension
        return "\(stem.isEmpty ? "book" : stem).\(ext)"
    }

    /// A folder of its own keeps the original name, which titles a plain text book.
    nonisolated static func temporaryFile(named name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("assistant-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        let safe = name.components(separatedBy: unsafe).joined(separator: " ")
        return folder.appendingPathComponent(String(safe.suffix(80)))
    }

    // MARK: Out

    func share(_ input: JSONValue) async throws -> ToolResult {
        let book = try await book(input)
        guard book.isReadable else { throw NavonToolRunner.Failure.message("That book is not on this device.") }
        try NavonShareSheet.present(ShareSheet.activityItems(for: book))
        return NavonToolRunner.done("The share sheet is open. The user chooses where the book goes.")
    }

    func exportNotes(_ input: JSONValue) async throws -> ToolResult {
        let book = try await book(input)
        let format = input["format"]?.stringValue.flatMap(ExportFormat.init(rawValue:)) ?? .markdown
        let payload = AnnotationExporter.buildPayload(
            highlights: try await library.fetchHighlights(forBookWithKey: book.fingerprintKey),
            bookmarks: try await library.fetchBookmarks(forBookWithKey: book.fingerprintKey),
            notes: try await library.fetchAnnotations(forBookWithKey: book.fingerprintKey),
            bookTitle: book.title, bookAuthor: book.author)
        guard !payload.annotations.isEmpty else {
            throw NavonToolRunner.Failure.message("That book has no notes, highlights or bookmarks.")
        }
        let file = try Self.temporaryFile(named: "\(book.title.prefix(60)).\(format == .markdown ? "md" : "json")")
        try AnnotationExporter.export(payload: payload, format: format).write(to: file, options: .atomic)
        try NavonShareSheet.present([file])
        return NavonToolRunner.done("The share sheet is open with \(payload.annotations.count) items. The user chooses where they go.")
    }

    /// The named book, or the open one.
    private func book(_ input: JSONValue) async throws -> LibraryBookItem {
        let books = try await library.fetchAllLibraryBooks()
        if let title = input["title"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) {
            let found = books.filter { $0.title.compare(title, options: .caseInsensitive) == .orderedSame }
            guard found.count == 1 else {
                throw NavonToolRunner.Failure.message(found.isEmpty ? "No book in the library has that exact title."
                    : "More than one book has that title.")
            }
            return found[0]
        }
        guard let openBookKey, let open = books.first(where: { $0.fingerprintKey == openBookKey }) else {
            throw NavonToolRunner.Failure.message("Name a book from the library.")
        }
        return open
    }
}

extension NavonToolRunner {
    static func done(_ message: String) -> ToolResult { ToolResult(toolUseID: "", content: message, isError: false) }
}

/// The system share sheet, above whatever is on screen: the chat may itself be a sheet.
@MainActor
enum NavonShareSheet {
    static func present(_ items: [Any]) throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.first { $0.activationState == .foregroundActive }?.windows.first { $0.isKeyWindow }
        guard var top = window?.rootViewController else {
            throw NavonToolRunner.Failure.message("The app is not on screen.")
        }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        top.present(sheet, animated: true)
    }
}

/// Imports that may outlast one tool call, which Hanlin ends after its own time limit.
/// The same item is never fetched twice at once; asking again reports how it went.
@MainActor
final class NavonDownloads {
    static let shared = NavonDownloads()

    private enum State { case running, finished(ToolResult) }
    private var states: [String: State] = [:]
    private let patience: Duration

    init(patience: Duration = .seconds(20)) { self.patience = patience }

    /// `fetch` returns a temporary file in a folder of its own, which is removed afterwards.
    func add(key: String, title: String?, library: PersistenceActor,
             fetch: @escaping @Sendable () async throws -> URL) async -> ToolResult {
        if states[key] == nil {
            states[key] = .running
            Task { states[key] = .finished(await Self.add(title: title, library: library, fetch: fetch)) }
        }
        let clock = ContinuousClock()
        let limit = clock.now.advanced(by: patience)
        while clock.now < limit, !Task.isCancelled {
            if case .finished(let result) = states[key] {
                states[key] = nil
                return result
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return NavonToolRunner.done("The book is still being fetched. It appears in the library when it is ready; ask again to check.")
    }

    private static func add(title: String?, library: PersistenceActor,
                            fetch: @Sendable () async throws -> URL) async -> ToolResult {
        do {
            let file = try await fetch()
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ImportedBooks", isDirectory: true)
            let result = try await BookImporter(persistence: library, sandboxBooksDirectory: folder)
                .importFile(at: file, source: .localCopy, titleOverride: title)
            // A book that was only being tried from a catalog is now kept.
            CatalogTransientStore.unmark(result.fingerprintKey)
            let name = ToolResultText.oneLine(result.title, maxChars: 200)
            return NavonToolRunner.done(result.isDuplicate ? "“\(name)” is already in the library."
                : "“\(name)” was added to the library.")
        } catch {
            let reason = if case NavonToolRunner.Failure.message(let message) = error { message }
                else { (error as? ImportError)?.userMessage ?? "The book could not be added." }
            return ToolResult(toolUseID: "", content: reason, isError: true)
        }
    }
}

// MARK: - Replacement rules

@MainActor
struct NavonRuleTools {
    let library: PersistenceActor
    let openBookKey: String?

    func list() async throws -> ToolResult {
        let rows = await library.fetchAllBackupReplacementRules().prefix(100).map { rule in
            ["rule_id": rule.ruleId.uuidString,
             "find": ToolResultText.oneLine(rule.pattern, maxChars: 200),
             "replace_with": ToolResultText.oneLine(rule.replacement, maxChars: 200),
             "regular_expression": String(rule.isRegex), "enabled": String(rule.enabled),
             "name": ToolResultText.oneLine(rule.label, maxChars: 80),
             "applies_to": rule.scopeKey.isEmpty ? "every book"
                : (rule.scopeKey == openBookKey ? "this book" : "one other book")]
        }
        return AIReaderToolOutput.boundedResult(try AIReaderToolOutput.encode(Array(rows)), maxBytes: NavonToolRunner.maxBytes)
    }

    func save(_ input: JSONValue) async throws -> ToolResult {
        let rules = await library.fetchAllBackupReplacementRules()
        var existing: BackupReplacementRule?
        if let raw = input["rule_id"]?.stringValue {
            existing = rules.first { $0.ruleId == UUID(uuidString: raw) }
            guard existing != nil else { throw NavonToolRunner.Failure.message("That rule no longer exists.") }
        }
        guard let pattern = input["find"]?.stringValue ?? existing?.pattern, !pattern.isEmpty else {
            throw NavonToolRunner.Failure.message("Say what to find.")
        }
        let isRegex = input["regular_expression"]?.boolValue ?? existing?.isRegex ?? false
        if isRegex, (try? NSRegularExpression(pattern: pattern)) == nil {
            throw NavonToolRunner.Failure.message("That regular expression is not valid.")
        }
        var scope = existing?.scopeKey ?? ""
        if let onlyHere = input["this_book_only"]?.boolValue {
            guard !onlyHere || openBookKey != nil else {
                throw NavonToolRunner.Failure.message("No book is open in this chat.")
            }
            scope = onlyHere ? openBookKey ?? "" : ""
        }
        let replacement = input["replace_with"]?.stringValue ?? existing?.replacement ?? ""
        // The same new rule is kept once, even when the call is repeated.
        let same = existing ?? rules.first {
            $0.pattern == pattern && $0.replacement == replacement && $0.isRegex == isRegex && $0.scopeKey == scope
        }
        let rule = BackupReplacementRule(
            ruleId: same?.ruleId ?? UUID(), pattern: pattern, replacement: replacement, isRegex: isRegex,
            scopeKey: scope, enabled: input["enabled"]?.boolValue ?? existing?.enabled ?? true,
            order: same?.order ?? (rules.map(\.order).max() ?? -1) + 1,
            label: input["name"]?.stringValue ?? same?.label ?? "", createdAt: same?.createdAt ?? .now)
        try await library.upsertBackupReplacementRules([rule])
        return NavonToolRunner.done("The rule was saved. It applies when a book is next opened. The book's file is not changed.")
    }

    func delete(_ input: JSONValue) async throws -> ToolResult {
        guard let id = input["rule_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
              try await library.deleteReplacementRule(id) else {
            throw NavonToolRunner.Failure.message("That rule no longer exists.")
        }
        return NavonToolRunner.done("The rule was deleted.")
    }
}

extension PersistenceActor {
    func deleteReplacementRule(_ id: UUID) throws -> Bool {
        let context = ModelContext(modelContainer)
        guard let rule = try context.fetch(FetchDescriptor<ContentReplacementRule>(
            predicate: #Predicate { $0.ruleId == id })).first else { return false }
        context.delete(rule)
        try context.save()
        return true
    }
}
