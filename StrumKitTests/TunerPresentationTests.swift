import Testing
import Foundation
import QuartzCore
@testable import StrumKit

@Suite("Tuner Presentation Tests")
struct TunerPresentationTests {

    private static let a4Target = StringTarget(note: "A4", midi: 69, frequency: 440.0, number: 1)

    private func makeReading(
        at: TimeInterval = 10.0,
        lastFreshAt: TimeInterval = 10.0,
        frequency: Double = 440.0,
        cents: Double = 0.0,
        freshness: TunerReading.Freshness = .fresh,
        inTune: Bool = true,
        evidence: Evidence = .measured
    ) -> TunerReading {
        TunerReading(
            at: at,
            lastFreshAt: lastFreshAt,
            frequency: frequency,
            aim: .target(Self.a4Target, inTune: inTune),
            cents: cents,
            displayCents: cents,
            freshness: freshness,
            evidence: evidence
        )
    }

    /// A chromatic Reading: a Note in equal temperament, and nothing to be in tune
    /// with. Built the way `PitchTracker` builds one, so a test claiming chromatic
    /// mode has no Target is claiming it about the value the display receives.
    private func makeChromaticReading(
        at: TimeInterval = 10.0,
        midi: Int = 69,
        frequency: Double = 440.0,
        cents: Double = 0.0,
        freshness: TunerReading.Freshness = .fresh,
        evidence: Evidence = .measured
    ) -> TunerReading {
        TunerReading(
            at: at,
            lastFreshAt: at,
            frequency: frequency,
            aim: .note(MusicalNote(midiNoteNumber: midi)),
            cents: cents,
            displayCents: cents,
            freshness: freshness,
            evidence: evidence
        )
    }

    @Test("Guidance text returns advisory message when reading is nil")
    func testGuidanceTextNilReading() {
        let text = TunerPresentation.guidanceText(for: nil, feedback: .ready)
        #expect(text == SignalFeedbackState.ready.advisoryMessage)

        let quietText = TunerPresentation.guidanceText(for: nil, feedback: .checking)
        #expect(quietText == SignalFeedbackState.checking.advisoryMessage)
    }

    @Test("Guidance text for held reading always prompts to pluck again")
    func testGuidanceTextHeldReading() {
        // Even if in-tune or detuned, held reading must never give directional advice
        let heldInTune = makeReading(freshness: .held, inTune: true)
        #expect(TunerPresentation.guidanceText(for: heldInTune, feedback: .tracking) == "Last reading — pluck again")

        let heldFlat = makeReading(cents: -15.0, freshness: .held, inTune: false)
        #expect(TunerPresentation.guidanceText(for: heldFlat, feedback: .tracking) == "Last reading — pluck again")

        let heldSharp = makeReading(cents: 20.0, freshness: .held, inTune: false)
        #expect(TunerPresentation.guidanceText(for: heldSharp, feedback: .tracking) == "Last reading — pluck again")
    }

    @Test("Guidance text for fresh readings gives accurate directional hints")
    func testGuidanceTextFreshReadings() {
        let freshInTune = makeReading(cents: 1.0, freshness: .fresh, inTune: true)
        #expect(TunerPresentation.guidanceText(for: freshInTune, feedback: .tracking) == "In tune")

        let freshFlat = makeReading(cents: -8.0, freshness: .fresh, inTune: false)
        #expect(TunerPresentation.guidanceText(for: freshFlat, feedback: .tracking) == "Tune up")

        let freshSharp = makeReading(cents: 12.0, freshness: .fresh, inTune: false)
        #expect(TunerPresentation.guidanceText(for: freshSharp, feedback: .tracking) == "Tune down")
    }

    @Test("Hold opacity is 1.0 for nil and fresh readings")
    func testHoldOpacityNilAndFresh() {
        #expect(TunerPresentation.holdOpacity(for: nil, now: 10.0) == 1.0)

        let fresh = makeReading(at: 10.0, lastFreshAt: 10.0, freshness: .fresh)
        #expect(TunerPresentation.holdOpacity(for: fresh, now: 10.5) == 1.0)
    }

    @Test("Hold opacity stays full until the reading is held, then fades to 0.4 by the end of the hold")
    func testHoldOpacityHeldFading() {
        let held = makeReading(at: 10.5, lastFreshAt: 10.0, freshness: .held)

        // At onset of hold (elapsed = 0.0): opacity = 1.0
        let atZero = TunerPresentation.holdOpacity(for: held, now: 10.0)
        #expect(abs(atZero - 1.0) < 1e-4)

        // Still full when it becomes a held reading (0.4 s), and halfway down at 0.7 s
        let atOnset = TunerPresentation.holdOpacity(for: held, now: 10.0 + ReadingEngine.heldAfter)
        #expect(abs(atOnset - 1.0) < 1e-4)
        let atHalf = TunerPresentation.holdOpacity(for: held, now: 10.7)
        #expect(abs(atHalf - 0.7) < 1e-4)

        // At expiration edge (elapsed = 1.0s): opacity = 0.4
        let atFull = TunerPresentation.holdOpacity(for: held, now: 11.0)
        #expect(abs(atFull - 0.4) < 1e-4)

        // Past expiration (elapsed = 1.5s): clamped to minHoldOpacity 0.4
        let pastExpiry = TunerPresentation.holdOpacity(for: held, now: 11.5)
        #expect(abs(pastExpiry - 0.4) < 1e-4)

        // Negative elapsed (e.g. clock adjustment): clamped to 1.0
        let negativeElapsed = TunerPresentation.holdOpacity(for: held, now: 9.9)
        #expect(abs(negativeElapsed - 1.0) < 1e-4)
    }

    @Test("Guidance text for Sustained readings declines to give tuning advice")
    func testGuidanceTextSustainedReading() {
        let inTune = makeReading(freshness: .fresh, inTune: false, evidence: .sustained)
        #expect(TunerPresentation.guidanceText(for: inTune, feedback: .tracking) == "Still ringing — hold to check")

        let flat = makeReading(cents: -30.0, freshness: .fresh, inTune: false, evidence: .sustained)
        #expect(TunerPresentation.guidanceText(for: flat, feedback: .tracking) == "Still ringing — hold to check",
                "A 30-cent-flat Sustained frame must not tell the player to turn a peg")

        let sharp = makeReading(cents: 25.0, freshness: .fresh, inTune: false, evidence: .sustained)
        #expect(TunerPresentation.guidanceText(for: sharp, feedback: .tracking) == "Still ringing — hold to check")
    }

    // MARK: - Target or Note, never both

    @Test("A chromatic Reading gets no tuning advice, because no String is being aimed at")
    func testChromaticReadingIsGivenNoTuningAdvice() {
        // Both directions, and both magnitudes: whatever the cents say, there is no peg
        // to point at. Before the split, each of these read `inTune == false` and
        // produced "Tune up" / "Tune down" about a string the mode never chose.
        let flat = makeChromaticReading(cents: -8.0)
        #expect(TunerPresentation.guidanceText(for: flat, feedback: .tracking) == SignalFeedbackState.tracking.advisoryMessage,
                "A chromatic Reading is 8 cents flat of equal temperament; it is not a string that needs tightening")

        let sharp = makeChromaticReading(cents: 12.0)
        #expect(TunerPresentation.guidanceText(for: sharp, feedback: .tracking) == SignalFeedbackState.tracking.advisoryMessage,
                "A chromatic Reading is 12 cents sharp of equal temperament; that is a fact, not an instruction")

        // Dead on equal temperament is not "in tune" either — there is no String.
        let centred = makeChromaticReading(cents: 0.0)
        #expect(TunerPresentation.guidanceText(for: centred, feedback: .tracking) != "In tune",
                "Nothing was aimed at, so nothing can have been reached")

        // The banner still reports the signal, so it does not go blank.
        #expect(TunerPresentation.guidanceText(for: sharp, feedback: .checking) == SignalFeedbackState.checking.advisoryMessage)
    }

    @Test("A held or sustained chromatic Reading is reported the same way as any other")
    func testChromaticHeldAndSustainedGuidanceUnchanged() {
        // These two are about Evidence and about the hold, not about the mode, so they
        // must keep their existing text: nothing here is advice about a String either.
        let held = makeChromaticReading(freshness: .held)
        #expect(TunerPresentation.guidanceText(for: held, feedback: .tracking) == "Last reading — pluck again")

        let sustained = TunerReading(
            at: 10.0,
            lastFreshAt: 10.0,
            frequency: 440.0,
            aim: .note(MusicalNote(midiNoteNumber: 69)),
            cents: -30.0,
            displayCents: -30.0,
            freshness: .fresh,
            evidence: .sustained
        )
        #expect(TunerPresentation.guidanceText(for: sustained, feedback: .tracking) == "Still ringing — hold to check")
    }

    @Test("The frequency line names the Reading's actual aim and handles idle modes")
    func frequencyLineNamesEachAimHonestly() {
        let target = StringTarget(note: "A4", midi: 69, frequency: 440.0, number: 1)
        let withTarget = TunerPresentation.frequencyLine(
            for: makeReading(cents: 3.0), selectedTarget: nil, mode: .auto)
        #expect(withTarget == "Heard 440.0 Hz · Target 440.0 Hz")
        #expect(dial(makeReading(cents: 3)).hzText == withTarget)
        let withNote = TunerPresentation.frequencyLine(
            for: makeChromaticReading(midi: 64, frequency: 323.0, cents: 3.0), selectedTarget: target, mode: .chromatic)
        #expect(withNote == "Heard 323.0 Hz · Equal temperament 329.6 Hz")
        #expect(dial(makeChromaticReading(midi: 64, frequency: 323, cents: 3), mode: .chromatic).hzText == withNote)
        #expect(TunerPresentation.frequencyLine(for: nil, selectedTarget: target, mode: .manual) == "Target 440.0 Hz")
        #expect(TunerPresentation.frequencyLine(for: nil, selectedTarget: target, mode: .chromatic) == "Names the nearest note")
        #expect(TunerPresentation.frequencyLine(for: nil, selectedTarget: nil, mode: .auto) == "Listening for any open string")
    }

    @Test("A Reading names one thing only, and the type says which")
    func testReadingAimIsExclusive() {
        let target = StringTarget(note: "A4", midi: 69, frequency: 440.0, number: 1)
        let note = MusicalNote(midiNoteNumber: 69)

        #expect(ReadingAim.target(target, inTune: true).target == target)
        #expect(ReadingAim.target(target, inTune: true).inTune == true)
        if case .note = ReadingAim.target(target, inTune: true) {
            Issue.record("A String-mode Reading must not also be a Note")
        }

        #expect(ReadingAim.note(note).target == nil)
        #expect(ReadingAim.note(note).inTune == nil)
        if case .target = ReadingAim.note(note) {
            Issue.record("A chromatic Reading must not also be a Target")
        }

        // Both name the same pitch, which is exactly why one field could not carry both.
        #expect(ReadingAim.target(target, inTune: true).name == ReadingAim.note(note).name)
        #expect(ReadingAim.target(target, inTune: true) != ReadingAim.note(note))
    }

    @Test("Sustained opacity is dimmer than fresh and dimmer than a hold in progress")
    func sustainedOpacityIsDistinct() {
        #expect(TunerPresentation.sustainedOpacity < 1.0)
        #expect(TunerPresentation.sustainedOpacity > TunerPresentation.minHoldOpacity,
                "Sustained evidence should still be clearly visible")
    }

    @Test("Display hold duration tracks the tracker's hold duration")
    func testDisplayHoldMatchesTrackerHold() {
        #expect(TunerPresentation.displayHoldDuration == PitchTracker.readingHoldDuration,
                "The tracker decides when a held reading stops; the view must expire it at the same moment")
    }

    @Test("The dial dims the ViewModel's Reading for Sustained evidence")
    @MainActor
    func testViewModelNeedleOpacityForSustainedReading() {
        let session = TunerAnalysisSession()
        let vm = TestTuner.viewModel(session: session)
        let now = CACurrentMediaTime()

        let sustained = TunerReading(
            at: now,
            lastFreshAt: now,
            frequency: 440.0,
            aim: .target(Self.a4Target, inTune: false),
            cents: -12.0,
            displayCents: -12.0,
            freshness: .fresh,
            evidence: .sustained
        )
        let snap = AnalysisSnapshot(
            reading: sustained,
            feedbackState: .tracking,
            guidedProgress: [],
            guidedTargetIndex: 0,
            diagnostics: TunerDiagnostics(),
            generation: session.generation,
            sequence: 1
        )

        vm.handleSnapshot(snap)
        #expect(vm.currentReading?.evidence == .sustained)
        // The Reading is Fresh, so the fade the display derives is 1.0 and the only
        // thing dimming the needle is the Evidence behind it.
        #expect(dial(vm.currentReading).opacity == TunerPresentation.sustainedOpacity)
    }

    @Test("TunerViewModel hold presentation retains reading without premature expiration")
    @MainActor
    func testViewModelHoldPresentationRetainsReadingWithoutPrematureExpiration() async throws {
        let session = TunerAnalysisSession()
        let vm = TestTuner.viewModel(session: session)

        let now = CACurrentMediaTime()
        let freshReading = TunerReading(
            at: now,
            lastFreshAt: now,
            frequency: 440.0,
            aim: .target(Self.a4Target, inTune: true),
            cents: 0.0,
            displayCents: 0.0,
            freshness: .fresh,
            evidence: .measured
        )

        let freshSnap = AnalysisSnapshot(
            reading: freshReading,
            feedbackState: .tracking,
            guidedProgress: [],
            guidedTargetIndex: 0,
            diagnostics: TunerDiagnostics(),
            generation: session.generation,
            sequence: 1
        )

        vm.handleSnapshot(freshSnap)
        #expect(vm.currentReading != nil)
        #expect(vm.currentReading?.freshness == .fresh)
        // The fade is the display's to derive now, from the timeline. What is asserted
        // here is the value the display will derive, which is the same policy the
        // presentation layer has always been asked for.
        #expect(TunerPresentation.holdOpacity(for: vm.currentReading, now: CACurrentMediaTime()) == 1.0)

        // Now deliver a held reading with fresh timestamp right at the start of hold
        let heldNow = CACurrentMediaTime()
        let heldReading = TunerReading(
            at: heldNow,
            lastFreshAt: heldNow,
            frequency: 440.0,
            aim: .target(Self.a4Target, inTune: true),
            cents: 0.0,
            displayCents: 0.0,
            freshness: .held,
            evidence: .measured
        )

        let heldSnap = AnalysisSnapshot(
            reading: heldReading,
            feedbackState: .tracking,
            guidedProgress: [],
            guidedTargetIndex: 0,
            diagnostics: TunerDiagnostics(),
            generation: session.generation,
            sequence: 2
        )

        vm.handleSnapshot(heldSnap)
        #expect(vm.currentReading != nil, "Current reading must be retained on held update")

        // Wait for ~50ms (covering at least one tick of the hold window)
        try await Task.sleep(nanoseconds: 50_000_000)

        let elapsedReal = CACurrentMediaTime() - heldNow
        if elapsedReal < TunerPresentation.displayHoldDuration {
            // Reading must STILL be present and held — NOT prematurely erased by a timebase mismatch!
            #expect(vm.currentReading != nil, "Current reading must NOT be wiped out by timer prematurely (elapsed: \(elapsedReal)s)")
            #expect(vm.currentReading?.freshness == .held)
            #expect(TunerPresentation.holdOpacity(for: vm.currentReading, now: CACurrentMediaTime()) >= TunerPresentation.minHoldOpacity)
        }
    }
    private func dial(_ reading: TunerReading? = nil, precision: Bool = false,
                      mode: TunerMode = .auto, lastTone: ToneMemory? = nil,
                      readoutCents: Double? = nil) -> TunerPresentation.Dial {
        TunerPresentation.dial(reading: reading, lastTone: lastTone, feedback: .ready,
                               precision: precision, selectedTarget: nil, mode: mode,
                               holdFade: 0.4, readoutCents: readoutCents)
    }

    @Test("A held Reading fades from full strength and never regains authority")
    func heldSustainedOpacity() {
        let reading = makeReading(freshness: .held, evidence: .sustained)
        for now in [10.0, 10.5, 11.0, 12.0] {
            let fade = TunerPresentation.holdOpacity(for: reading, now: now)
            let result = TunerPresentation.dial(reading: reading, lastTone: nil, feedback: .tracking,
                precision: false, selectedTarget: Self.a4Target, mode: .manual,
                holdFade: fade, readoutCents: nil)
            #expect(result.opacity == fade)
            #expect(result.guidance == "Last reading — pluck again")
            #expect(result.icon == nil)
            #expect(!result.ticks.contains { $0.color == .inTune })
        }
    }

    private static let d3 = StringTarget(note: "D3", midi: 50, frequency: 146.83, number: 4)

    private func guidedDial(_ reading: TunerReading?, tuned: Set<StringTarget> = [], allTuned: Bool = false,
                            playingTone: StringTarget? = nil, status: EngineStatus = .listening) -> TunerPresentation.Dial {
        TunerPresentation.dial(reading: reading, lastTone: ToneMemory(note: "A4", frequency: 440, source: .detected),
            feedback: .ready, precision: false, selectedTarget: Self.d3, mode: .guided, holdFade: 1, readoutCents: nil,
            tuned: tuned, allTuned: allTuned, playingTone: playingTone, status: status)
    }

    @Test("Guided asks for its own String, and gives no advice measured from another one")
    func guidedAimsAtItsString() {
        let idle = guidedDial(nil)
        #expect(idle.noteName == "D", "Not the last note heard")
        #expect(idle.guidance == "Play string 4")

        let elsewhere = guidedDial(makeReading(cents: -20, inTune: false))
        #expect(elsewhere.guidance == "Aim for D3")
        #expect(elsewhere.centsText == "Heard A4")
        #expect(elsewhere.icon == nil)
        #expect(elsewhere.stateColor == .label)
        #expect(!elsewhere.needleVisible)
        #expect(guidedDial(makeReading()).guidance == "Aim for D3")

        // The String just completed goes on ringing in tune after the sequence moves on.
        let ringing = guidedDial(makeReading(), tuned: [Self.a4Target])
        #expect(ringing.guidance == "In tune")
        #expect(ringing.stateColor == .inTune)
    }

    @Test("Finishing the guided sequence is said out loud")
    func guidedCompletion() {
        let done = guidedDial(nil, tuned: [Self.a4Target, Self.d3], allTuned: true)
        #expect(done.guidance == "All strings tuned")
        #expect(done.icon == "checkmark")
        #expect(done.guidanceColor == .inTune)
    }

    @Test("The dial never asks for a string while the tuner is not listening")
    func dialWhileNotListening() {
        let tone = guidedDial(makeReading(), playingTone: Self.d3, status: .paused)
        #expect(tone.noteName == "D")
        #expect(tone.guidance == "Listen, then match it")
        #expect(!tone.needleVisible)
        #expect(guidedDial(nil, status: .requesting).guidance == "Waiting for the microphone")
    }

    @Test("The fine zone and the in-tune verdict cannot contradict each other")
    func fineVerdict() {
        let fine = dial(makeReading(cents: 3), precision: true)
        #expect(fine.guidance == "Tune down")
        #expect(fine.stateColor == .offPitch)
        #expect(dial(makeReading(cents: 1), precision: true).guidance == "In tune")
    }

    @Test("Cents read as they are printed")
    func centsWording() {
        #expect(dial(makeReading(cents: 1)).centsText == "+1 cent")
        #expect(dial(makeReading(cents: -0.2)).centsText == "0 cents")
        #expect(dial(makeReading(cents: -7)).centsText == "−7 cents")
    }

    @Test("Dial geometry and tolerance zones follow standard and fine tolerances")
    func dialGeometry() {
        let standard = dial()
        #expect(standard.ticks.count == 23)
        #expect(abs(standard.ticks.first!.angle + 78) < 1e-9)
        #expect(abs(standard.ticks.last!.angle - 78) < 1e-9)
        #expect(standard.ticks.filter { $0.color == .inTuneDim }.map(\.cents) == [-5, 0, 5])
        #expect(dial(precision: true).ticks.filter { $0.color == .inTuneDim }.map(\.cents) == [-2, 0, 2])
        #expect(standard.ticks.first { $0.cents == 0 }?.length == 24)
        #expect(standard.ticks.first { $0.cents == 50 }?.length == 18)
        #expect(standard.ticks.map(\.cents).max() == 200)
        // The needle goes on moving where a slack string is.
        #expect(TunerPresentation.dialAngle(cents: -150, precision: false) < TunerPresentation.dialAngle(cents: -100, precision: false) - 10)
        #expect(dial(precision: true).ticks.map(\.cents).max() == 20)
    }

    @Test("Dial colour and guidance distinguish proximity from confirmation")
    func dialVerdicts() {
        let near = dial(makeReading(cents: 3, inTune: false))
        #expect(near.stateColor == .inTune)
        #expect(near.guidance == "Hold it…")
        #expect(near.icon == nil)
        let fine = dial(makeReading(cents: 3, inTune: false), precision: true)
        #expect(fine.stateColor == .offPitch)
        #expect(fine.icon == "arrow.down")
        #expect(abs(dial(makeReading(cents: -260, inTune: false)).needleAngle + 78) < 1e-9)
        #expect(dial(makeReading(cents: -30, inTune: false), precision: true).needleAngle == -78)
        #expect(dial(makeReading(cents: -30, inTune: false)).icon == "arrow.up")
        let confirmed = dial(makeReading())
        #expect(confirmed.icon == "checkmark")
        #expect(confirmed.ticks.filter { $0.color == .inTune }.count == 3)
        #expect(confirmed.hzText == "Heard 440.0 Hz · Target 440.0 Hz")
    }

    @Test("Chromatic dial is monochrome with descriptive guidance")
    func chromaticDial() {
        for cents in [-12.0, 0, 12] {
            let display = dial(makeChromaticReading(cents: cents), mode: .chromatic)
            #expect(display.stateColor == .label)
            #expect(display.noteColor == .label)
            #expect(display.icon == nil)
            #expect(display.ticks.allSatisfy { $0.color == .tick })
            #expect(display.guidance == (cents == 0 ? "On pitch" : cents < 0 ? "Flat" : "Sharp"))
            #expect(display.hzText == "Heard 440.0 Hz · Equal temperament 440.0 Hz")
        }
    }

    @Test("Dial preserves evidence guidance, fade, paced cents and last tone")
    func dialContinuity() {
        let held = dial(makeReading(freshness: .held))
        #expect(held.opacity == 0.4)
        #expect(held.icon == nil)
        #expect(held.guidance == "Last reading — pluck again")
        let sustained = dial(makeReading(evidence: .sustained))
        #expect(sustained.opacity == TunerPresentation.sustainedOpacity)
        #expect(sustained.icon == nil)
        #expect(sustained.guidance == "Still ringing — hold to check")
        let paced = dial(makeReading(cents: 12, inTune: false), precision: true, readoutCents: -1.25)
        #expect(paced.centsText == "−1.2 cents")
        #expect(paced.needleAngle == 46.8)
        #expect(dial(makeReading()).centsText == "0 cents")
        let memory = dial(lastTone: ToneMemory(note: "E2", frequency: 82.4, source: .reference))
        #expect(memory.noteName == "E")
        #expect(memory.octave == "2")
        #expect(memory.centsText == "Reference tone")
        #expect(memory.noteColor == .tertiary)
        #expect(!memory.needleVisible)
        #expect(dial(mode: .chromatic).hzText == "Names the nearest note")
        #expect(paced.accessibilityValue.contains("Tune down"))
    }

}
