import Foundation

/// Locates the existing derived HebrewBooks cache without renaming user storage.
/// Exact on-disk spelling matters in the iOS Simulator, even on an APFS host.
enum HebrewBooksCatalogStorage {
    static let databaseName = "otzar-HB_catalog.db"
    private static let legacyDirectoryName = "VReader"

    static func directory(
        in applicationSupport: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: applicationSupport,
                includingPropertiesForKeys: [.isDirectoryKey]
            )
        } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return catalogDirectory(
                under: applicationSupport.appendingPathComponent(legacyDirectoryName, isDirectory: true)
            )
        }

        let matches = entries.filter {
            $0.lastPathComponent.caseInsensitiveCompare(legacyDirectoryName) == .orderedSame
        }.map {
            // Enumeration may canonicalize /var to /private/var. Keep the caller's
            // root while adopting only the existing directory's exact spelling.
            applicationSupport.appendingPathComponent($0.lastPathComponent, isDirectory: true)
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for entry in matches {
            guard try entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw CocoaError(.fileReadUnknown, userInfo: [
                    NSFilePathErrorKey: entry.path,
                    NSLocalizedDescriptionKey: String(localized: "The HebrewBooks cache folder is occupied by a file.")
                ])
            }
        }

        let exact = matches.first { $0.lastPathComponent == legacyDirectoryName }
        // An existing database wins over an empty directory, preserving the installed
        // catalog even if another service has since created a differently cased root.
        if let exact, try containsReadableCatalog(exact, fileManager: fileManager) {
            return catalogDirectory(under: exact)
        }
        let aliasesWithCatalog = try matches.filter {
            guard $0.lastPathComponent != legacyDirectoryName else { return false }
            return try containsReadableCatalog($0, fileManager: fileManager)
        }
        guard aliasesWithCatalog.count <= 1 else {
            throw CocoaError(.fileReadUnknown, userInfo: [
                NSFilePathErrorKey: applicationSupport.path,
                NSLocalizedDescriptionKey: String(localized: "More than one HebrewBooks cache folder contains a catalog.")
            ])
        }
        if let installed = aliasesWithCatalog.first {
            return catalogDirectory(under: installed)
        }
        return catalogDirectory(under: exact ?? matches.first
            ?? applicationSupport.appendingPathComponent(legacyDirectoryName, isDirectory: true))
    }

    private static func catalogDirectory(under root: URL) -> URL {
        root.appendingPathComponent("HomeSource", isDirectory: true)
            .appendingPathComponent("HebrewBooks", isDirectory: true)
    }

    private static func containsReadableCatalog(
        _ root: URL,
        fileManager: FileManager
    ) throws -> Bool {
        let database = catalogDirectory(under: root).appendingPathComponent(databaseName)
        do {
            guard try database.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: database.path])
            }
        } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return false
        }
        guard fileManager.isReadableFile(atPath: database.path) else {
            throw CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: database.path])
        }
        return true
    }
}
