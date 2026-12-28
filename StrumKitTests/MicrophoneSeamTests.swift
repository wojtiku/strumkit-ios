import Testing
import Foundation
import QuartzCore
@testable import StrumKit

/// The audio lifecycle of the tuner, observed through something that is not a
/// microphone. Every test here crosses the seam: a scripted source, a recording
/// tone player, and no `AVAudioSession`.
@Suite("Microphone Seam Tests")
struct MicrophoneSeamTests {

    @Test("A denied microphone is never started")
    @MainActor
    func testDeniedPermissionNeverStartsTheSource() async {
        let source = ScriptedMicrophone(permissionStatus: .denied)
        let viewModel = TestTuner.viewModel(source: source)

        await viewModel.start()

        #expect(viewModel.engineStatus == .denied)
        #expect(source.startCount == 0)
        #expect(source.isStarted == false)
        #expect(source.permissionRequestCount == 0)
    }

    @Test("A buffer delivered late by a stopped run of the microphone does not reach the next")
    func testLateAudioFromAnOldStreamIsDropped() throws {
        let source = LateMicrophone()
        let session = TunerAnalysisSession()
        try session.start(source: source, config: TunerConfig(), targets: [])
        try session.start(source: source, config: TunerConfig(), targets: [])
        let window = CapturedWindow(samples: [Float](repeating: 0.1, count: 512), sampleRate: 48000, captureEnd: 0)

        source.deliveries[0](window)
        session.waitUntilIdle()
        #expect(session.inputLevel.frames == 0)
        source.deliveries[1](window)
        session.waitUntilIdle()
        #expect(session.inputLevel.frames == 1)

        session.stop()
        source.deliveries[1](window)
        session.waitUntilIdle()
        #expect(session.inputLevel.frames == 1)
    }

    @Test("Audio the microphone lost is not joined over", arguments: [false, true])
    @MainActor
    func testLostAudioRestartsTheStream(lost: Bool) async throws {
        let source = LateMicrophone()
        let session = TunerAnalysisSession()
        let tuning = Tuning.resolve(instrument: .ukulele, tuningId: "high-g", customMidi: [], mode: .chromatic, a4: 440)
        var readings = 0
        session.onSnapshotPublished = { if $0.reading != nil { readings += 1 } }
        try session.start(source: source, config: tuning.config, targets: tuning.targets)

        // A steady A4 in pieces too short to read on their own.
        for piece in 0..<40 {
            let samples = (0..<1024).map { (i: Int) -> Float in
                let time = Double(piece * 1024 + i) / 48000
                return Float(0.1 * sin(2 * Double.pi * 440 * time))
            }
            source.deliveries[0](CapturedWindow(samples: samples, sampleRate: 48000, captureEnd: 0, followsGap: lost))
            session.waitUntilIdle()
        }
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect((readings > 0) == !lost)
    }

    @Test("A route change reported by a capture since replaced is ignored; an interruption is not")
    @MainActor
    func testStaleRouteChangeIsIgnored() async throws {
        let source = LateMicrophone()
        let session = TunerAnalysisSession()
        var events = 0
        session.onSourceEvent = { _ in events += 1 }
        try session.start(source: source, config: TunerConfig(), targets: [])
        let old = try #require(source.onEvent)
        try session.start(source: source, config: TunerConfig(), targets: [])
        let current = try #require(source.onEvent)

        old(.routeChanged)
        await settled()
        #expect(events == 0)
        current(.routeChanged)
        await settled()
        #expect(events == 1)
        old(.interrupted(resumable: false))
        await settled()
        #expect(events == 2)
    }

    @Test("An interruption leaves the source stopped, not merely the analysis")
    @MainActor
    func testInterruptionLeavesTheSourceStopped() async {
        let source = ScriptedMicrophone()
        let viewModel = TestTuner.viewModel(source: source)

        await viewModel.start()
        #expect(source.isStarted)

        source.raise(.interrupted(resumable: false))
        await settled()

        // The tap itself, not just the analysis behind it: a "stop" that leaves the
        // tap installed keeps delivering windows stamped with the new generation, so
        // the tuner would keep publishing through the interruption.
        #expect(source.isStarted == false)
        #expect(source.stopCount == 1)
        #expect(viewModel.engineStatus == .interrupted)
    }

    @Test("A resumable interruption restarts only when listening was intentional")
    @MainActor
    func testResumableInterruptionRestartsOnlyIfListeningWasIntentional() async {
        // An interruption that ends with the system inviting a resume, while the
        // player meant to be listening: capture is picked up again.
        let listening = ScriptedMicrophone()
        let listeningViewModel = TestTuner.viewModel(source: listening)
        await listeningViewModel.start()

        listening.raise(.interrupted(resumable: false))
        await settled()
        #expect(listening.isStarted == false)

        listening.raise(.interrupted(resumable: true))
        await settled()

        #expect(listening.startCount == 2)
        #expect(listening.isStarted)
        #expect(listeningViewModel.engineStatus == .listening)

        // The same interruption ending, but the player had deliberately stopped: the
        // tuner must stay stopped rather than open the microphone behind their back.
        let stopped = ScriptedMicrophone()
        let stoppedViewModel = TestTuner.viewModel(source: stopped)
        await stoppedViewModel.start()
        stoppedViewModel.stop()

        stopped.raise(.interrupted(resumable: true))
        await settled()

        #expect(stopped.startCount == 1)
        #expect(stopped.isStarted == false)
        #expect(stoppedViewModel.engineStatus == .paused)
    }

    @Test("A route change restarts capture, but only while listening")
    @MainActor
    func testRouteChangeRestartsCapture() async {
        let source = ScriptedMicrophone()
        let viewModel = TestTuner.viewModel(source: source)
        await viewModel.start()

        source.raise(.routeChanged)
        await settled()

        // A running tap is on the wrong input after a route change, so capture is
        // picked up again on the new one.
        #expect(source.startCount == 2)
        #expect(source.isStarted)
        #expect(viewModel.engineStatus == .listening)

        viewModel.stop()
        source.raise(.routeChanged)
        await settled()

        #expect(source.startCount == 2)
        #expect(source.isStarted == false)
        #expect(viewModel.engineStatus == .paused)
    }

    @Test("A reference tone is requested even when the microphone is denied")
    @MainActor
    func testReferenceToneIsRequestedEvenWhenTheMicIsDenied() async {
        let source = ScriptedMicrophone(permissionStatus: .denied)
        let tone = RecordingReferenceTonePlayer()
        let viewModel = TestTuner.viewModel(source: source, referenceTone: tone)

        await viewModel.start()
        #expect(viewModel.engineStatus == .denied)
        #expect(source.startCount == 0)

        // Reference tones are the documented fallback when the microphone is blocked
        // ("You can still use reference tones"), so the denied status must not stop
        // the player reaching for one.
        viewModel.playReferenceTone(index: 0)

        #expect(tone.requestedTones.count == 1)
        #expect(tone.requestedTones.first?.frequency == viewModel.targets[0].frequency)
        #expect(tone.requestedTones.first?.stringIndex == 0)
        #expect(tone.requestedTones.first?.instrument == .guitar)
        #expect(viewModel.lastTone?.source == .reference)
        #expect(source.startCount == 0)
    }

    @Test("Changing instrument replaces the target list and clears the Reading")
    @MainActor
    func testChangingInstrumentReplacesTargetsAndClearsReading() {
        let source = ScriptedMicrophone()
        let session = TunerAnalysisSession()
        let viewModel = TestTuner.viewModel(source: source, session: session)

        let now = CACurrentMediaTime()
        let guitarLowE = viewModel.targets[0]
        viewModel.handleSnapshot(
            AnalysisSnapshot(
                reading: TunerReading(
                    at: now,
                    lastFreshAt: now,
                    frequency: guitarLowE.frequency,
                    aim: .target(guitarLowE, inTune: true),
                    cents: 0.0,
                    displayCents: 0.0,
                    freshness: .fresh,
                    evidence: .measured
                ),
                feedbackState: .tracking,
                guidedProgress: [],
                guidedTargetIndex: 0,
                diagnostics: TunerDiagnostics(),
                generation: session.generation,
                sequence: 1
            )
        )
        #expect(viewModel.currentReading?.aim.target == guitarLowE)

        viewModel.setInstrument(.ukulele)

        // The Reading was measured against a String the new Instrument does not have,
        // so it is cleared rather than re-pointed at whatever now sits at index 0.
        #expect(viewModel.currentReading == nil)
        #expect(viewModel.config.instrument == .ukulele)
        #expect(viewModel.targets.map(\.midi) == [67, 60, 64, 69])
    }

    /// Lets the main actor finish absorbing what the microphone reported.
    ///
    /// The tuner absorbs an event on the main actor deliberately, and a restart it
    /// decides on is a further hop, so a test that raises an event yields a few times
    /// before asserting. Both hops are already queued, so the yields are not a retry:
    /// they let the main actor run the work that is waiting for it.
    @MainActor
    private func settled() async {
        for _ in 0..<8 {
            await Task.yield()
        }
    }
}

/// Keeps every delivery closure it was ever given, as a capture thread caught mid-buffer does.
private final class LateMicrophone: MicrophoneSource, @unchecked Sendable {
    var permissionStatus: AudioPermissionStatus { .authorized }
    let sampleRate = 48000.0
    var onEvent: (@Sendable (MicrophoneEvent) -> Void)?
    var deliveries: [@Sendable (CapturedWindow) -> Void] = []
    func requestPermission() async -> Bool { true }
    func start(delivering: @escaping @Sendable (CapturedWindow) -> Void) throws { deliveries.append(delivering) }
    func stop() {}
}
