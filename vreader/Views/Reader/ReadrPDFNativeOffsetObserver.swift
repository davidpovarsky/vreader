// DEBUG evidence only. No navigation, offset writes, delegate or swizzle.
#if canImport(UIKit) && DEBUG
import Foundation
import UIKit

/// KVO delivery for this PDFKit-owned scroller is unproven until observed.
/// A prior stack is a notification-site stack, not automatically the setter.
@MainActor
final class ReadrPDFNativeOffsetObserver {
    struct Record: Codable, Equatable {
        let notificationSequence: Int
        let pairedPriorSequence: Int
        let notification: String
        let depth: Int
        let phase: Int
        let lastScalarSequence: Int
        let lastScalarEvent: String?
        let uptime: Double
        let scrollIdentity: String
        let documentViewIdentity: String?
        let oldValuePresent: Bool
        let newValuePresent: Bool
        let oldValueFinite: Bool?
        let newValueFinite: Bool?
        let oldOffset: CGPoint?
        let newOffset: CGPoint?
        let isMainThread: Bool
        let symbols: [String]
    }

    struct Snapshot: Codable, Equatable {
        let schemaVersion: Int
        let deliveryPolicy: String
        let armingEvent: String
        let observerActive: Bool
        let phase: Int
        let armed: Bool
        let resumeRequestSequence: Int?
        let resumeTriggerSequence: Int?
        let resumeArmSequence: Int?
        let resumeCloseSequence: Int?
        let resumeArmNotifications: Int?
        let resumeCloseNotifications: Int?
        let priorStackPerPhaseLimit: Int
        let priorStackGlobalLimit: Int
        let priorStacksInPhase: Int
        let priorStacksTotal: Int
        let notificationsSeen: Int
        let priorsBeforeArming: Int
        let priorsDroppedByCap: Int
        let changesWithoutCapturedPrior: Int
        let reentrantNotificationsDropped: Int
        let pendingPriorDepths: Int
        let records: [Record]
    }

    private weak var scroll: UIScrollView?
    private var observation: NSKeyValueObservation?
    private var documentViewIdentity: String?
    private var phase = 0
    private var lastScalarSequence = 0
    private var lastScalarEvent: String?
    private var armed = false
    private var resumeRequestSequence: Int?
    private var resumeTriggerSequence: Int?
    private var resumeArmSequence: Int?
    private var resumeCloseSequence: Int?
    private var resumeArmNotifications: Int?
    private var resumeCloseNotifications: Int?
    private var priorStacksInPhase = 0
    private var priorStacksTotal = 0
    private var notificationsSeen = 0
    private var priorsBeforeArming = 0
    private var priorsDroppedByCap = 0
    private var changesWithoutCapturedPrior = 0
    private var reentrantNotificationsDropped = 0
    private var depth = 0
    private var capturedPriors: [Int: Int] = [:]
    private var isRecording = false
    private var records: [Record] = []
    private let perPhaseLimit = 4
    private let globalLimit = 12

    deinit { observation?.invalidate() }

    func remember(scroll newScroll: UIScrollView, documentViewIdentity: String?) {
        guard ReadrPDFViewportDiagnostic.isEnabled else { return }
        self.documentViewIdentity = documentViewIdentity
        guard scroll !== newScroll else { return }
        invalidate()
        self.documentViewIdentity = documentViewIdentity
        scroll = newScroll
        // Do not request .initial: only actual delivered prior/change notices.
        observation = newScroll.observe(\.contentOffset, options: [.prior, .old, .new]) {
            [weak self] observed, change in
            // No dispatch or actor hop: retain only synchronous main delivery.
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                self?.record(change, from: observed)
            }
        }
    }

    func invalidate() {
        observation?.invalidate()
        observation = nil
        scroll = nil
        documentViewIdentity = nil
        capturedPriors.removeAll()
        depth = 0
        armed = false
        resumeRequestSequence = nil
        resumeTriggerSequence = nil
        resumeArmSequence = nil
        resumeCloseSequence = nil
        resumeArmNotifications = nil
        resumeCloseNotifications = nil
    }

    func updateContext(sequence: Int, event: String, phase newPhase: Int) {
        if newPhase != phase {
            phase = newPhase
            priorStacksInPhase = 0
            armed = false
            resumeRequestSequence = nil
            resumeTriggerSequence = nil
            resumeArmSequence = nil
            resumeCloseSequence = nil
            resumeArmNotifications = nil
            resumeCloseNotifications = nil
        }
        lastScalarSequence = sequence
        lastScalarEvent = event
        // Arm once for the requested resume's next completed owner callback.
        // A cancellation marker is an eligibility signal, not proof that go(to:) finished.
        if phase > 0, resumeArmSequence == nil {
            if event == "resume.pending.requested-layout" {
                resumeRequestSequence = sequence
                resumeTriggerSequence = nil
            }
            if resumeRequestSequence != nil,
               event == "resume.apply.after-pan-observation"
                || event == "resume.public-navigation.cancelled" {
                resumeTriggerSequence = sequence
            }
            if resumeRequestSequence != nil, resumeTriggerSequence != nil,
               event == "resume.owner.callback-complete",
               observation != nil, scroll != nil {
                armed = true
                resumeArmSequence = sequence
                resumeArmNotifications = notificationsSeen
            }
        }
        // updateContext runs after this existing marker's reads; a paired change
        // already in flight is still retained by the unchanged record method.
        if armed, event == "resume.test.sync.checkpoint.public-read.begin" {
            armed = false
            resumeCloseSequence = sequence
            resumeCloseNotifications = notificationsSeen
        }
    }

    var snapshot: Snapshot {
        .init(schemaVersion: 1,
            deliveryPolicy: "synchronous-main-only; off-main delivery ignored; KVO delivery unproven",
            armingEvent: "requested-resume outcome then owner.callback-complete; closes after checkpoint.public-read.begin reads",
            observerActive: observation != nil, phase: phase, armed: armed,
            resumeRequestSequence: resumeRequestSequence,
            resumeTriggerSequence: resumeTriggerSequence,
            resumeArmSequence: resumeArmSequence,
            resumeCloseSequence: resumeCloseSequence,
            resumeArmNotifications: resumeArmNotifications,
            resumeCloseNotifications: resumeCloseNotifications,
            priorStackPerPhaseLimit: perPhaseLimit,
            priorStackGlobalLimit: globalLimit, priorStacksInPhase: priorStacksInPhase,
            priorStacksTotal: priorStacksTotal, notificationsSeen: notificationsSeen,
            priorsBeforeArming: priorsBeforeArming, priorsDroppedByCap: priorsDroppedByCap,
            changesWithoutCapturedPrior: changesWithoutCapturedPrior,
            reentrantNotificationsDropped: reentrantNotificationsDropped,
            pendingPriorDepths: capturedPriors.count, records: records)
    }

    private func record(_ change: NSKeyValueObservedChange<CGPoint>, from observed: UIScrollView) {
        guard scroll === observed else { return }
        guard !isRecording else {
            reentrantNotificationsDropped += 1
            return
        }
        isRecording = true
        defer { isRecording = false }
        notificationsSeen += 1
        let notificationSequence = notificationsSeen
        let callbackDepth: Int
        let pairedPriorSequence: Int
        let symbols: [String]
        if change.isPrior {
            depth += 1
            callbackDepth = depth
            guard armed, phase > 0 else { priorsBeforeArming += 1; return }
            guard priorStacksInPhase < perPhaseLimit, priorStacksTotal < globalLimit else {
                priorsDroppedByCap += 1
                return
            }
            priorStacksInPhase += 1
            priorStacksTotal += 1
            pairedPriorSequence = notificationSequence
            capturedPriors[callbackDepth] = pairedPriorSequence
            symbols = Thread.callStackSymbols.prefix(32).map { String($0.prefix(512)) }
        } else {
            callbackDepth = depth
            depth = max(0, depth - 1)
            guard let prior = capturedPriors.removeValue(forKey: callbackDepth) else {
                changesWithoutCapturedPrior += 1
                return
            }
            pairedPriorSequence = prior
            symbols = []
        }
        // Use delivered values only: no PDFKit or UIScrollView getters here.
        let oldFinite = change.oldValue.map { $0.x.isFinite && $0.y.isFinite }
        let newFinite = change.newValue.map { $0.x.isFinite && $0.y.isFinite }
        records.append(.init(notificationSequence: notificationSequence,
            pairedPriorSequence: pairedPriorSequence,
            notification: change.isPrior ? "prior" : "change", depth: callbackDepth,
            phase: phase, lastScalarSequence: lastScalarSequence, lastScalarEvent: lastScalarEvent,
            uptime: ProcessInfo.processInfo.systemUptime,
            scrollIdentity: String(describing: ObjectIdentifier(observed)),
            documentViewIdentity: documentViewIdentity,
            oldValuePresent: change.oldValue != nil, newValuePresent: change.newValue != nil,
            oldValueFinite: oldFinite, newValueFinite: newFinite,
            oldOffset: oldFinite == true ? change.oldValue : nil,
            newOffset: newFinite == true ? change.newValue : nil,
            isMainThread: Thread.isMainThread, symbols: symbols))
    }
}
#endif
