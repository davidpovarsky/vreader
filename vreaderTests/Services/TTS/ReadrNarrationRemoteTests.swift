#if canImport(UIKit)
import AVFoundation
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration remote ownership")
@MainActor
struct ReadrNarrationRemoteTests {
    @Test func remoteCommandsUseRealTransportAndExactSentenceCursor() throws {
        let adapter = NarrationRemoteProbe()
        let coordinator = ReadrNarrationRemoteCoordinator(adapter: adapter)
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, enableRemoteControls: true,
            remoteCoordinator: coordinator, audioNotificationCenter: NotificationCenter(), audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.", context: .init(title: "Book", documentOffsetUTF16: 90))
        #expect(adapter.metadata?.title == "Book")
        #expect(try adapter.invoke(.pause))
        #expect(service.state == .paused)
        #expect(adapter.metadata?.playbackRate == 0)
        #expect(try adapter.invoke(.play))
        #expect(service.state == .speaking)
        #expect(try adapter.invoke(.nextSentence))
        #expect(service.documentCursorUTF16 == 97)
        #expect(mock.lastUtteranceText == "Second.")
        #expect(try adapter.invoke(.previousSentence))
        #expect(service.documentCursorUTF16 == 90)
        #expect(try adapter.invoke(.rate, value: 1.5))
        #expect(service.rate == 0.75)
        #expect(mock.lastUtteranceRate == 0.75)
        #expect(try adapter.invoke(.toggle))
        #expect(service.state == .paused)
        #expect(try adapter.invoke(.stop))
        #expect(service.state == .idle)
        #expect(adapter.metadata == nil)
        #expect(adapter.handlers.isEmpty)
    }

    @Test func finalChapterSleepEndsWithNoNowPlayingOwner() async throws {
        let adapter = NarrationRemoteProbe()
        let coordinator = ReadrNarrationRemoteCoordinator(adapter: adapter)
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, enableRemoteControls: true,
            remoteCoordinator: coordinator, audioNotificationCenter: NotificationCenter(),
            audioSession: .immediateForTesting())
        defer { service.stop() }

        let text = "The last chapter."
        service.startSpeaking(text: text, context: .init(title: "Book", chapters: [
            .init(title: "Last chapter", rangeUTF16: 0..<text.utf16.count)
        ]))
        service.setSleepMode(.endOfChapter)
        #expect(adapter.metadata?.chapter == "Last chapter")
        #expect(service.sleepMode == .endOfChapter)
        let finalUtterance = try #require(mock.lastAVUtterance)
        service.speechSynthesizer(AVSpeechSynthesizer(), didFinish: finalUtterance)

        await pollUntil { service.state == .idle }
        #expect(service.state == .idle)
        #expect(service.sleepMode == .off)
        #expect(adapter.metadata == nil)
        #expect(adapter.handlers.isEmpty)
    }

    @Test func droppedReaderReleasesNowPlayingEvenWithAnArmedSleepTimer() async {
        let adapter = NarrationRemoteProbe()
        let coordinator = ReadrNarrationRemoteCoordinator(adapter: adapter)
        var service: TTSService? = TTSService(synthesizerFactory: { MockSpeechSynthesizer() },
            enableRemoteControls: true, remoteCoordinator: coordinator,
            audioNotificationCenter: NotificationCenter(), audioSession: .immediateForTesting())
        weak var weakService: TTSService?
        weakService = service
        service?.startSpeaking(text: "Reading in progress.", context: .init(title: "Closing book"))
        service?.setSleepMode(.after(minutes: 5))
        #expect(service?.sleepMode == .after(minutes: 5))
        #expect(adapter.metadata?.title == "Closing book")

        service = nil
        #expect(weakService == nil)
        await pollUntil { adapter.metadata == nil }
        #expect(adapter.metadata == nil)
        #expect(adapter.handlers.isEmpty)
    }

    @Test func supersededOwnerCannotHandleRemoteInputOrClearNewOwnersMetadata() throws {
        let adapter = NarrationRemoteProbe()
        let foreignToken = UUID()
        adapter.foreignTargets.insert(foreignToken)
        let coordinator = ReadrNarrationRemoteCoordinator(adapter: adapter)
        let first = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, enableRemoteControls: true,
            remoteCoordinator: coordinator, audioNotificationCenter: NotificationCenter(), audioSession: .immediateForTesting())
        let second = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, enableRemoteControls: true,
            remoteCoordinator: coordinator, audioNotificationCenter: NotificationCenter(), audioSession: .immediateForTesting())
        defer { first.stop(); second.stop() }
        first.startSpeaking(text: "First source.", context: .init(title: "First"))
        let oldPause = try #require(adapter.handler(for: .pause))
        second.startSpeaking(text: "Second source.", context: .init(title: "Second"))
        #expect(first.state == .paused)
        #expect(!oldPause(nil))
        #expect(second.state == .speaking)
        first.stop()
        #expect(adapter.metadata?.title == "Second")
        #expect(adapter.handlers.count == ReadrNarrationRemoteCommand.allCases.count)
        #expect(adapter.foreignTargets == [foreignToken])
        second.stop()
        #expect(adapter.metadata == nil)
        #expect(adapter.handlers.isEmpty)
        #expect(adapter.foreignTargets == [foreignToken])
    }
}

@MainActor
private final class NarrationRemoteProbe: ReadrNarrationRemoteAdapting {
    typealias Handler = @MainActor @Sendable (Float?) -> Bool
    var handlers: [UUID: (ReadrNarrationRemoteCommand, Handler)] = [:]
    var foreignTargets: Set<UUID> = []
    var enabled: [ReadrNarrationRemoteCommand: Bool] = [:]
    var metadata: ReadrNowPlayingMetadata?

    func install(_ command: ReadrNarrationRemoteCommand, handler: @escaping Handler) -> UUID {
        let token = UUID()
        handlers[token] = (command, handler)
        return token
    }
    func remove(_ token: UUID) { handlers.removeValue(forKey: token) }
    func setEnabled(_ command: ReadrNarrationRemoteCommand, _ value: Bool) { enabled[command] = value }
    func publish(_ value: ReadrNowPlayingMetadata?) { metadata = value }
    func handler(for command: ReadrNarrationRemoteCommand) -> Handler? {
        handlers.values.first { $0.0 == command }?.1
    }
    func invoke(_ command: ReadrNarrationRemoteCommand, value: Float? = nil) throws -> Bool {
        let handler = try #require(self.handler(for: command))
        return handler(value)
    }
}
#endif
