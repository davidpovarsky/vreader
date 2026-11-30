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

    func start(service: TTSService, isCurrent: @escaping @MainActor () -> Bool,
               load: @escaping @MainActor () async throws -> ReadrNarrationSourcePlan) {
        guard !isPreparing else { return }
        cancel()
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

    func cancel() {
        generation = UUID()
        task?.cancel()
        task = nil
        isPreparing = false
        errorMessage = nil
    }
}
#endif
