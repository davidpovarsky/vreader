import Foundation
import OSLog

/// Host addition: keep the latest snapshot until its own write succeeds.
/// Only the writer runs off the main actor. Local reset can discard pending work
/// and still wait for the coordinated write already in progress.
@MainActor
final class ReaderSaveQueue<Snapshot> {
    var pending: Snapshot? {
        didSet { revision &+= 1 }
    }
    private(set) var task: Task<Void, Never>?
    private(set) var hasFailedWrite = false
    private var revision: UInt64 = 0
    private var flushRequested = false

    func flush(
        write: @escaping @MainActor (Snapshot) async throws -> Void
    ) {
        guard pending != nil else { return }
        guard task == nil else {
            // A background flush racing a failure must still get one attempt.
            flushRequested = true
            return
        }
        task = Task {
            defer { task = nil }
            while let snapshot = pending {
                let writing = revision
                flushRequested = false
                do {
                    try await write(snapshot)
                    hasFailedWrite = false
                    if revision == writing { pending = nil }
                } catch {
                    hasFailedWrite = pending != nil
                    Logger(subsystem: "com.vreader.app", category: "ReaderSave").error(
                        "Article save failed (code \((error as NSError).code))"
                    )
                    // Never spin on the same failure or restore an obsolete snapshot.
                    if revision == writing && !flushRequested { return }
                }
            }
        }
    }
}
