// Completion observation for SwiftUI's native popover, which has no onDismiss
// parameter. Embed as a small, noninteractive background INSIDE the popover.
// Compact sheets keep their existing .sheet(onDismiss:) completion instead.
// This observer never presents/dismisses a controller or replaces its delegate.

import SwiftUI
import UIKit

@MainActor
struct ReadrPopoverDismissalObserver: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onDismiss: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented, onDismiss: onDismiss)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        AppearanceObserver(coordinator: context.coordinator)
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.coordinator.update(isPresented: $isPresented, onDismiss: onDismiss)
    }

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        // SwiftUI can reset its binding after UIKit's appearance callbacks.
        // Dismantling is NOT itself evidence that a transition has completed.
        coordinator.presentationMayHaveChanged()
    }

    @MainActor
    final class Coordinator {
        private var isPresented: Binding<Bool>
        private var onDismiss: @MainActor () -> Void
        private var generation: UInt64 = 0
        private var hasDisappeared = false
        private var awaitingTransition = false
        private var transitionWasCancelled = false
        private var delivered = false
        private var deliveryScheduled = false

        init(isPresented: Binding<Bool>, onDismiss: @escaping @MainActor () -> Void) {
            self.isPresented = isPresented
            self.onDismiss = onDismiss
        }

        func update(isPresented: Binding<Bool>, onDismiss: @escaping @MainActor () -> Void) {
            self.isPresented = isPresented
            self.onDismiss = onDismiss
            presentationMayHaveChanged()
        }

        func willAppear() {
            // An interactive cancellation or a fresh presentation invalidates
            // callbacks from the old disappearance, including queued delivery.
            generation &+= 1
            hasDisappeared = false
            awaitingTransition = false
            transitionWasCancelled = false
            delivered = false
            deliveryScheduled = false
        }

        func willDisappear(hasTransition: Bool) -> UInt64 {
            generation &+= 1
            hasDisappeared = false
            awaitingTransition = hasTransition
            transitionWasCancelled = false
            deliveryScheduled = false
            return generation
        }

        func didDisappear() {
            hasDisappeared = true
            presentationMayHaveChanged()
        }

        func transitionCompleted(generation completedGeneration: UInt64, cancelled: Bool) {
            guard completedGeneration == generation else { return }
            awaitingTransition = false
            transitionWasCancelled = cancelled
            presentationMayHaveChanged()
        }

        private var canDeliver: Bool {
            hasDisappeared && !awaitingTransition && !transitionWasCancelled
                && !delivered && !isPresented.wrappedValue
        }

        func presentationMayHaveChanged() {
            guard canDeliver, !deliveryScheduled else { return }
            let deliveryGeneration = generation
            deliveryScheduled = true
            // The real lifecycle/transition gates above have ALREADY finished.
            // This hop only avoids a SwiftUI state mutation during its update
            // or dismantle callback; it is not a guessed dismissal delay.
            DispatchQueue.main.async { [self] in
                guard generation == deliveryGeneration else { return }
                deliveryScheduled = false
                guard canDeliver else { return }
                delivered = true
                // The stable reader owns any pending route and must cancel it
                // when that reader leaves. This observer owns no route data.
                onDismiss()
            }
        }
    }

    private final class AppearanceObserver: UIViewController {
        private let coordinator: Coordinator

        init(coordinator: Coordinator) {
            self.coordinator = coordinator
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { return nil }

        override func loadView() {
            let probe = UIView(frame: .zero)
            probe.backgroundColor = .clear
            probe.isUserInteractionEnabled = false
            probe.accessibilityElementsHidden = true
            view = probe
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            coordinator.willAppear()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            let transition = transitionCoordinator
            let generation = coordinator.willDisappear(hasTransition: transition != nil)
            guard let transition else { return }
            // UIKit searches this controller's ancestors for the current
            // transition. Retain the tracker, not the observer/controller, so
            // SwiftUI removing the content cannot lose an in-flight completion.
            let tracker = coordinator
            _ = transition.animate(alongsideTransition: nil) { context in
                tracker.transitionCompleted(generation: generation, cancelled: context.isCancelled)
            }
            // Do not infer completion from animate's Bool: Apple documents that
            // its completion may still run when the animation returns false.
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            // Also handles a nonanimated removal with no transition coordinator.
            // With a coordinator, delivery waits for BOTH actual disappearance
            // and its completion, regardless of callback ordering.
            coordinator.didDisappear()
        }
    }
}
