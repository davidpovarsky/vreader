#if canImport(UIKit)
import Foundation
import Observation

/// One cancellable source load per reader. A selected-text action, stop, closed
/// reader or replaced provider wins over a delayed document extraction.
@MainActor @Observable
final class ReadrNarrationStartCoordinator {
    private(set) var isPreparing = false
    var errorMessage: String?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let sourceLease: ReadrNarrationSourceLease

    init(documentResolver: (any AIDocumentProviderResolving)? = nil,
         notificationCenter: NotificationCenter = .default) {
        sourceLease = ReadrNarrationSourceLease(resolver: documentResolver,
            notificationCenter: notificationCenter)
    }

    func start(service: TTSService, isCurrent: @escaping @MainActor () -> Bool,
               session: AIDocumentSessionID? = nil, provider: (any AIDocumentProvider)? = nil,
               load: @escaping @MainActor () async throws -> ReadrNarrationSourcePlan) {
        guard !isPreparing else { return }
        cancel()
        switch (session, provider) {
        case let (session?, provider?):
            guard retainSource(session: session, provider: provider, service: service) else { return }
        case (nil, nil): break
        default:
            errorMessage = ReadrNarrationSourceError.documentUnavailable.localizedDescription
            return
        }
        let expected = generation
        let intent = service.playbackIntentRevision
        isPreparing = true
        task = Task { @MainActor [weak self, weak service] in
            do {
                let plan = try await load()
                guard let self, self.generation == expected else { return }
                self.isPreparing = false
                self.task = nil
                guard !Task.isCancelled, isCurrent(), let service,
                      service.playbackIntentRevision == intent, service.state == .idle else { return }
                service.startSpeaking(text: plan.text, fromOffset: plan.fromOffset, context: plan.context)
            } catch {
                guard let self, self.generation == expected else { return }
                self.isPreparing = false
                self.task = nil
                guard !Task.isCancelled, !(error is CancellationError), isCurrent(),
                      service?.playbackIntentRevision == intent else { return }
                self.errorMessage = (error as? ReadrNarrationSourceError)?.localizedDescription
                    ?? ReadrNarrationSourceError.documentUnavailable.localizedDescription
            }
        }
    }

    /// Holds a tap made while the book is still opening. `begin` runs once `isReady`, or when the
    /// wait is over, so a book that never becomes readable still reports why.
    func startWhenReady(attempts: Int = 100, every interval: Duration = .milliseconds(100),
                        isReady: @escaping @MainActor () -> Bool,
                        begin: @escaping @MainActor () -> Void) {
        guard !isPreparing else { return }
        guard !isReady() else { begin(); return }
        cancel()
        let expected = generation
        isPreparing = true
        task = Task { @MainActor [weak self] in
            for _ in 0..<attempts where !isReady() {
                do { try await Task.sleep(for: interval) } catch { return }
            }
            guard let self, self.generation == expected, !Task.isCancelled else { return }
            self.isPreparing = false
            self.task = nil
            begin()
        }
    }

    /// A selected-text action binds its source after canceling any pending
    /// whole-document load, then starts the existing TTS service normally.
    @discardableResult
    func retainSource(session: AIDocumentSessionID, provider: any AIDocumentProvider,
                      service: TTSService) -> Bool {
        let expected = generation
        let retained = sourceLease.bind(session: session, provider: provider) { [weak self, weak service] in
            guard let self, self.generation == expected else { return }
            self.cancel()
            service?.stop()
        }
        if !retained {
            errorMessage = ReadrNarrationSourceError.documentUnavailable.localizedDescription
            service.stop()
        }
        return retained
    }

    func cancel() {
        sourceLease.release()
        generation = UUID()
        task?.cancel()
        task = nil
        isPreparing = false
        errorMessage = nil
    }
}
#endif
