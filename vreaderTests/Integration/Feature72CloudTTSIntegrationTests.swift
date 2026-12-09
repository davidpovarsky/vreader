// Purpose: Feature #72 WI-4 — high-fidelity integration verification that the
// HTTP cloud-TTS provider is wired end-to-end into read-aloud. Drives the REAL
// stack — `TTSService` → `HTTPSpeechSynthesizer` → `HTTPTTSProvider` (real HTTP
// request building + chunking + status handling) — with only the network
// TRANSPORT (`URLSessionProtocol`) and the audio HARDWARE (`SpeechAudioPlaying`)
// stubbed. Per Feature #72 acceptance criterion 6 + the AGENTS.md close-gate
// exception, this stands in for a live third-party HTTP TTS server (external
// infrastructure not available here): it exercises the SAME code paths a real
// cloud read-aloud would hit, proving the orphaned provider (Bug #270) is now
// actually consumed.
//
// @coordinates-with: TTSService.swift, HTTPSpeechSynthesizer.swift,
//   HTTPTTSProvider.swift, HTTPTTSChunkPlayer.swift, HTTPTTSConfig.swift,
//   dev-docs/verification/feature-72-20260526.md, GH #1174

import Testing
import Foundation
import AVFoundation
@testable import vreader

@MainActor
@Suite("Feature #72 — cloud TTS integration (WI-4)")
struct Feature72CloudTTSIntegrationTests {

    /// Thread-safe recorder for the requests the real provider sends through
    /// the transport seam. `data(for:)` is awaited from the adapter's synthesis
    /// task (not guaranteed main-actor), so access is lock-guarded.
    final class RequestRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [URLRequest] = []
        func record(_ request: URLRequest) { lock.lock(); stored.append(request); lock.unlock() }
        var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return stored }
    }

    /// Returns canned audio + HTTP 200 for every request (the network transport
    /// seam) and records each `URLRequest`. The real `HTTPTTSProvider` still
    /// builds the request (URL, POST, header, expanded body), checks the
    /// status, and extracts the audio bytes — the recorder lets the test assert
    /// the transport contract directly, not by inference.
    struct StubURLSession: URLSessionProtocol {
        let audio: Data
        let recorder: RequestRecorder
        var statusCode: Int = 200
        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            recorder.record(request)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://x")!,
                statusCode: statusCode, httpVersion: nil, headerFields: nil
            )!
            return (audio, response)
        }
    }

    @MainActor
    final class StubAudio: SpeechAudioPlaying {
        var onFinish: (() -> Void)?
        var onFailure: (() -> Void)?
        func play() {}
        func pause() {}
        func resume() {}
        func stop() {}
        func finish() { onFinish?() }
    }

    @MainActor
    final class AudioFactory {
        private(set) var built: [StubAudio] = []
        private var firstBuildWaiter: CheckedContinuation<Void, Never>?
        func make(_ data: Data) throws -> SpeechAudioPlaying { let a = StubAudio(); built.append(a); finishFirstBuildWait(); return a }
    }

    private func pump(_ maxYields: Int = 300, until predicate: () -> Bool) async {
        var n = 0
        while !predicate() && n < maxYields { await Task.yield(); n += 1 }
    }
    @Test func cloudTTS_drivesReadAloudThroughTheRealStack() async {
        let endpoint = "https://tts.example.com/v1/speak"
        let config = HTTPTTSConfig(
            endpoint: endpoint,
            apiKey: "secret", voice: "en-US-JennyNeural",
            // Production-matching placeholders: HTTPTTSProvider expands the
            // uppercase {{TEXT}} / {{VOICE}} tokens (buildCustomRequest).
            provider: .custom(
                headers: ["X-Api-Key": "secret"],
                bodyTemplate: "{\"text\":\"{{TEXT}}\",\"voice\":\"{{VOICE}}\"}"
            )
        )
        // REAL provider against a stubbed, request-recording transport.
        let recorder = RequestRecorder()
        let provider = HTTPTTSProvider(
            config: config,
            urlSession: StubURLSession(audio: Data("AUDIO".utf8), recorder: recorder)
        )
        let audio = AudioFactory()
        // REAL adapter + REAL chunk player; only the audio backend is stubbed.
        let synth = HTTPSpeechSynthesizer(
            config: config,
            player: HTTPTTSChunkPlayer(makePlayer: audio.make),
            makeProvider: { _ in provider }
        )
        // REAL TTSService driving the cloud synthesizer.
        let service = TTSService(synthesizerFactory: { synth }, audioSession: .immediateForTesting())

        let text = "Cloud sentence one. Cloud sentence two."
        let chunks = HTTPTTSProvider.chunkText(text)
        let chunkCount = chunks.count
        #expect(chunkCount >= 2)

        service.startSpeaking(text: text, fromOffset: 0)
        #expect(service.state == .speaking)

        #if DEBUG
        await audio.waitForFirstBuild(orSynthesisCompletion: synth.synthesisTaskForTesting)
        #endif
        // Keep the original bounded observation and all playback assertions.
        await pump { audio.built.count >= 1 }
        #expect(!audio.built.isEmpty, "the cloud path produced playable audio (not the on-device voice)")

        // Drive each chunk to completion → its successor's audio starts →
        // onChunkStarted → a chunk-range willSpeakRange → TTSService updates
        // currentOffsetUTF16. A LATER chunk's range starts past 0 in the
        // original text, so the offset must advance beyond its initial 0 —
        // proving the cloud path actually drives the reader's progress (not
        // just that it played silently).
        var maxOffset = 0
        var i = 0
        while i < chunkCount {
            await pump { audio.built.count > i }
            // Let any pending willSpeakRange Task hop land before sampling.
            await pump(40) { service.currentOffsetUTF16 > maxOffset }
            maxOffset = max(maxOffset, service.currentOffsetUTF16)
            audio.built[i].finish()
            i += 1
        }
        await pump { service.state == .idle }
        maxOffset = max(maxOffset, service.currentOffsetUTF16)

        #expect(audio.built.count == chunkCount, "every text chunk was synthesized via the cloud provider")
        #expect(maxOffset > 0, "a later chunk's willSpeakRange advanced the reader offset past 0 via the cloud path")
        #expect(service.state == .idle, "read-aloud completes (didFinish) through the cloud path")

        // Direct transport-contract assertions: every chunk made one real
        // HTTPTTSProvider → URLSessionProtocol round-trip with the production
        // request shape (POST to the configured endpoint, custom header, and
        // the per-chunk text expanded into the body template). This is what
        // makes the test high-fidelity rather than inferring the cloud path
        // from playback alone.
        let requests = recorder.requests
        #expect(requests.count == chunkCount, "one HTTP request per chunk hit the transport")
        #expect(requests.allSatisfy { $0.httpMethod == "POST" }, "provider POSTs each chunk")
        #expect(requests.allSatisfy { $0.url?.absoluteString == endpoint }, "requests target the configured endpoint")
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "X-Api-Key") == "secret" }, "custom header is sent")
        // Each request body carries its chunk's text, expanded via {{TEXT}}.
        let bodies = requests.map { String(data: $0.httpBody ?? Data(), encoding: .utf8) ?? "" }
        for chunk in chunks {
            let needle = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
            #expect(bodies.contains { $0.contains(needle) }, "request body carried the chunk text: \(needle)")
        }
    }

    @Test func cloudSynthesisFailure_stopsCleanlyToIdle() async {
        // Acceptance C5: a failing cloud request (HTTP 500) must not wedge the
        // state machine — the adapter surfaces didCancel and TTSService returns
        // to idle. Drives the real provider error path (httpError) end-to-end.
        let config = HTTPTTSConfig(
            endpoint: "https://tts.example.com/v1/speak",
            apiKey: "secret", voice: "v",
            provider: .custom(headers: [:], bodyTemplate: "{\"text\":\"{{TEXT}}\"}")
        )
        let recorder = RequestRecorder()
        let provider = HTTPTTSProvider(
            config: config,
            urlSession: StubURLSession(audio: Data("AUDIO".utf8), recorder: recorder, statusCode: 500)
        )
        let audio = AudioFactory()
        let synth = HTTPSpeechSynthesizer(
            config: config,
            player: HTTPTTSChunkPlayer(makePlayer: audio.make),
            makeProvider: { _ in provider }
        )
        let service = TTSService(synthesizerFactory: { synth }, audioSession: .immediateForTesting())

        service.startSpeaking(text: "This will fail. Then stop.", fromOffset: 0)
        #expect(service.state == .speaking)

        // The first chunk's synthesis throws httpError(500) → adapter
        // handleSynthesisFailure → didCancel → state returns to idle.
        await pump { service.state == .idle }
        #expect(service.state == .idle, "a cloud synthesis failure stops cleanly to idle, not wedged in .speaking")
        #expect(audio.built.isEmpty, "no audio plays when synthesis fails")
        #expect(!recorder.requests.isEmpty, "the failure happened on a real transport round-trip, not before the request")
    }

    @Test func unconfigured_fallsBackToOnDeviceSynthesizer() {
        // No persisted config → defaultSynthesizer returns the on-device synth,
        // i.e. cloud wiring never hijacks the default path.
        let store = HTTPTTSConfigStore(
            defaults: UserDefaults(suiteName: "f72-int-\(UUID().uuidString)")!,
            keychain: StubKeychain(value: nil)
        )
        #expect(TTSService.defaultSynthesizer(configStore: store) is SystemSpeechSynthesizer)
    }

    private struct StubKeychain: HTTPTTSKeychainReading {
        let value: String?
        func readString(forAccount account: String) throws -> String? { value }
    }
}

#if DEBUG
// Regression: the real provider normalizes transport cancellation/errors. A late
// error from request A must not cancel request B after B has begun playback.
// Only network completion and audio hardware are controlled; service, adapter,
// provider, chunk player, and the replacement utterance identity are production.
extension Feature72CloudTTSIntegrationTests {
    @Test func supersededCloudCancellation_preservesReplacementPlayback() async throws {
        try await assertSupersededFailurePreservesReplacement(CancellationError())
    }

    @Test func supersededCloudURLCancellation_preservesReplacementPlayback() async throws {
        try await assertSupersededFailurePreservesReplacement(URLError(.cancelled))
    }

    @Test func supersededCloudNetworkFailure_preservesReplacementPlayback() async throws {
        try await assertSupersededFailurePreservesReplacement(URLError(.networkConnectionLost))
    }

    private func assertSupersededFailurePreservesReplacement(_ error: any Error) async throws {
        let config = HTTPTTSConfig(
            endpoint: "https://tts.example.com/v1/speak",
            apiKey: "test", voice: "v",
            provider: .custom(headers: [:], bodyTemplate: "{{TEXT}}")
        )
        let transport = DeferredFirstRequestSession()
        let audio = ReplacementAudioFactory()
        let synth = HTTPSpeechSynthesizer(
            config: config,
            player: HTTPTTSChunkPlayer(makePlayer: audio.make),
            makeProvider: { HTTPTTSProvider(config: $0, urlSession: transport) }
        )
        let service = TTSService(synthesizerFactory: { synth }, audioSession: .immediateForTesting())
        defer {
            _ = transport.failFirstRequest(CancellationError())
            service.stop()
        }

        service.startSpeaking(text: "Superseded request.")
        await pump { transport.isFirstRequestPending }
        try #require(transport.isFirstRequestPending, "request A must be suspended before replacement")
        #expect(audio.built.isEmpty)
        let supersededTask = try #require(synth.synthesisTaskForTesting)
        service.startSpeaking(text: "Replacement playback.")
        await pump { audio.built.count == 1 && synth.isSpeaking }
        let replacementAudio = try #require(audio.built.first)
        try #require(synth.isSpeaking && service.state == .speaking)
        #expect(transport.requests.count == 2)
        #expect(transport.requests.map { String(data: $0.httpBody ?? Data(), encoding: .utf8) ?? "" }
            == ["Superseded request.", "Replacement playback."])
        #expect(replacementAudio.playCount == 1)
        #expect(replacementAudio.stopCount == 0)

        // Deliberately deliver A's error only after B has real queued playback.
        // Continuation-based transport completion is not auto-resumed by task
        // cancellation, so the test controls this otherwise timing-sensitive edge.
        try #require(transport.failFirstRequest(error))
        // Join A through provider translation and adapter/player completion.
        // Service cancellation runs in a separate main-actor task, so retain
        // the original bounded observation before inspecting service state.
        await supersededTask.value; await pump { transport.firstRequestReturned && service.state == .idle }
        #expect(transport.firstRequestReturned)
        #expect(transport.firstTaskWasCancelled == true)
        #expect(service.state == .speaking, "A's late failure must not cancel B's current utterance")
        #expect(synth.isSpeaking)
        #expect(audio.built.count == 1)
        #expect(replacementAudio.stopCount == 0, "A's late failure must not stop B's audio")
        #expect(replacementAudio.onFinish != nil)

        replacementAudio.finish()
        await pump { service.state == .idle }
        #expect(service.state == .idle, "B still finishes through the original delegate path")
        #expect(!synth.isSpeaking)
        #expect(replacementAudio.stopCount == 0)
    }

    @MainActor
    private final class DeferredFirstRequestSession: URLSessionProtocol {
        private var firstContinuation: CheckedContinuation<(Data, URLResponse), any Error>?
        private(set) var requests: [URLRequest] = []
        private(set) var firstRequestReturned = false
        private(set) var firstTaskWasCancelled: Bool?
        var isFirstRequestPending: Bool { firstContinuation != nil }

        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            requests.append(request)
            if requests.count == 1 {
                defer {
                    firstTaskWasCancelled = Task.isCancelled
                    firstRequestReturned = true
                }
                return try await withCheckedThrowingContinuation { firstContinuation = $0 }
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200,
                                           httpVersion: nil, headerFields: nil)!
            return (Data("replacement-audio".utf8), response)
        }

        @discardableResult
        func failFirstRequest(_ error: any Error) -> Bool {
            guard let continuation = firstContinuation else { return false }
            firstContinuation = nil
            continuation.resume(throwing: error)
            return true
        }
    }

    @MainActor
    private final class ReplacementAudio: SpeechAudioPlaying {
        var onFinish: (() -> Void)?
        var onFailure: (() -> Void)?
        private(set) var playCount = 0
        private(set) var stopCount = 0
        func play() { playCount += 1 }
        func pause() {}
        func resume() {}
        func stop() { stopCount += 1 }
        func finish() { onFinish?() }
    }

    @MainActor
    private final class ReplacementAudioFactory {
        private(set) var built: [ReplacementAudio] = []
        func make(_ data: Data) throws -> SpeechAudioPlaying {
            let player = ReplacementAudio()
            built.append(player)
            return player
        }
    }
}
#endif

// Acknowledge the first actual hardware-seam construction without waiting for all
// chunks. Synthesis completion only releases the no-audio failure path; the
// original assertion still decides whether playable audio was produced.
extension Feature72CloudTTSIntegrationTests.AudioFactory {
    func waitForFirstBuild(orSynthesisCompletion task: Task<Void, Never>?) async {
        guard built.isEmpty else { return }
        guard let task else {
            Issue.record("No first audio or in-flight synthesis task to acknowledge")
            return
        }
        let terminal = Task { @MainActor [weak self] in
            await task.value
            guard !Task.isCancelled else { return }
            self?.finishFirstBuildWait()
        }
        defer { terminal.cancel() }
        await withCheckedContinuation { firstBuildWaiter = $0 }
    }

    private func finishFirstBuildWait() {
        let waiter = firstBuildWaiter
        firstBuildWaiter = nil
        waiter?.resume()
    }
}
