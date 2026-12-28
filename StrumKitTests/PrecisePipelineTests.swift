import Testing
import Foundation
@testable import StrumKit

/// What the precise path is for: a needle that rests while the string does.
///
/// The numbers asserted here are loose versions of what was measured when the path was
/// built. On the quiet C recording the string's fundamental stays within a cent for
/// three seconds; the reference path's needle wandered from −6 to +16 cents over the same
/// audio. These tests fail if that comes back.
@Suite("Precise pipeline: a steady string gives a steady needle")
struct PrecisePipelineTests {
    private static func ukulele(mode: TunerMode = .auto) -> ReadingEngine.Configuration {
        ReadingEngine.Configuration(Tuning.resolve(
            instrument: .ukulele, tuningId: "high-g", customMidi: [], mode: mode, a4: 440.0))
    }

    /// Every fresh needle position the engine reports for a stretch of audio.
    private static func needle(
        _ samples: [Float], rate: Double,
        configuration: ReadingEngine.Configuration,
        pipeline: ReadingEngine.Pipeline = .precise
    ) -> [TunerReading] {
        let engine = ReadingEngine(configuration: configuration, sampleRate: rate, pipeline: pipeline)
        var readings: [TunerReading] = []
        var start = 0
        while start < samples.count {
            let end = min(start + 1024, samples.count)
            readings += engine.push(Array(samples[start..<end]), sampleRate: rate)
                .compactMap(\.display.reading)
                .filter { $0.freshness == .fresh }
            start = end
        }
        return readings
    }

    private static func percentile(_ values: [Double], _ p: Double) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? .nan : sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))]
    }

    /// A plucked string as a microphone hears it: partials that are not exact multiples,
    /// that decay at different rates, with noise underneath.
    private static func string(
        _ fundamental: Double, rate: Double, seconds: Double,
        inharmonicity: Double = 1e-4, noise: Double = 0.002, seed: UInt64 = 7
    ) -> [Float] {
        let count = Int(rate * seconds)
        var out = [Double](repeating: 0, count: count)
        var state = seed
        func random() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        for k in 1...16 {
            let f = Double(k) * fundamental * (1 + inharmonicity * Double(k * k)).squareRoot()
            guard f < rate * 0.45 else { break }
            let amplitude = 0.1 / pow(Double(k), 1.1) * (0.5 + random())
            let tau = 1.6 / (1 + 0.25 * Double(k))
            let phase = random() * 2 * .pi
            for i in 0..<count {
                let t = Double(i) / rate
                out[i] += amplitude * exp(-t / tau) * min(1, t / 0.004) * sin(2 * .pi * f * t + phase)
            }
        }
        return out.map { Float($0 + noise * (random() * 2 - 1)) }
    }

    @Test("A quiet string that does not move is shown not moving", arguments: ["quiet_c", "quiet_e"])
    func quietStringRests(fixture: String) throws {
        let wav = try #require(AudioTestHelpers.loadWav(name: fixture))
        let readings = Self.needle(wav.samples, rate: wav.sampleRate, configuration: Self.ukulele())
        try #require(readings.count > 20, "The string must be picked up")

        // Past the pluck itself, the needle stays in a narrow band for the whole note...
        let settled = readings.dropFirst(8).map(\.displayCents)
        let band = (settled.max() ?? 0) - (settled.min() ?? 0)
        #expect(band < 6.0, "Needle wandered across \(band) cents on a string that did not move")

        // ...and moves between updates by a fraction of a cent.
        let steps = zip(settled.dropFirst(), settled).map { abs($0 - $1) }
        #expect(Self.percentile(steps, 0.95) < 1.0)
    }

    /// White noise whose power is `snr` dB below (or, negative, above) that of the first
    /// second of `samples`.
    private static func bury(_ samples: [Float], rate: Double, snr: Double, leadIn: Double = 1) -> [Float] {
        let first = samples.prefix(Int(rate))
        let power = first.reduce(0.0) { $0 + Double($1 * $1) } / Double(first.count)
        // Uniform on ±a has power a²/3.
        let a = (3 * power / pow(10, snr / 10)).squareRoot()
        var state: UInt64 = 99
        return ([Float](repeating: 0, count: Int(rate * leadIn)) + samples).map {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return $0 + Float(a * (2 * Double(state >> 11) / Double(1 << 53) - 1))
        }
    }

    private static let guitar = ReadingEngine.Configuration(Tuning.resolve(
        instrument: .guitar, tuningId: "standard", customMidi: [], mode: .auto, a4: 440.0))

    @Test("A string the room is as loud as is still read, and read right",
          arguments: [(45, 0.0), (50, 0.0), (55, -6.0), (59, -6.0), (64, -6.0)])
    func quietStringIsHeard(midi: Int, snr: Double) throws {
        let rate = 48000.0
        let audio = Self.bury(Self.string(PitchMath.midiFrequency(midi), rate: rate, seconds: 2.5, noise: 0),
                              rate: rate, snr: snr)
        let readings = Self.needle(audio, rate: rate, configuration: Self.guitar)
        #expect(readings.count > 30, "Only \(readings.count) fresh readings in two and a half seconds")
        let name = PitchMath.midiNoteName(midi)
        #expect(readings.allSatisfy { $0.note == name && abs($0.displayCents) < 12 })
    }

    @Test("How loud the microphone is set does not matter, only what stands out")
    func levelIsIrrelevant() throws {
        let wav = try #require(AudioTestHelpers.loadWav(name: "quiet_c"))
        let whisper = wav.samples.map { $0 * 0.01 }
        let loud = Self.needle(wav.samples, rate: wav.sampleRate, configuration: Self.ukulele())
        let quiet = Self.needle(whisper, rate: wav.sampleRate, configuration: Self.ukulele())
        #expect(!loud.isEmpty)
        #expect(abs(loud.count - quiet.count) <= 1)
    }

    @Test("Nothing is read out of a noisy room")
    func noiseIsNotANote() {
        let rate = 48000.0
        let click = [Float(0.5)] + [Float](repeating: 0, count: Int(rate) * 20)
        for snr in [-40.0, 0.0] {
            let readings = Self.needle(Self.bury(click, rate: rate, snr: snr), rate: rate, configuration: Self.guitar)
            #expect(readings.isEmpty, "Read \(readings.map(\.note)) in noise")
        }
    }

    @Test("The string just plucked is read, not the one still ringing under it")
    func newStringTakesOver() throws {
        let rate = 48000.0
        var audio = Self.string(PitchMath.midiFrequency(40), rate: rate, seconds: 3.5, noise: 0.0002)
        let second = Self.string(PitchMath.midiFrequency(45), rate: rate, seconds: 2, noise: 0, seed: 11)
        let on = Int(rate * 1.5)
        for i in second.indices { audio[on + i] += second[i] }

        let engine = ReadingEngine(configuration: Self.guitar, sampleRate: rate)
        let hops = engine.push(audio, sampleRate: rate).compactMap { hop in
            hop.display.reading.map { (hop.trace.streamTimeMs / 1000, $0.note) }
        }
        #expect(hops.filter { $0.0 > 0.5 && $0.0 < 1.5 }.allSatisfy { $0.1 == "E2" })
        let after = hops.filter { $0.0 > 2.0 }
        #expect(!after.isEmpty && after.allSatisfy { $0.1 == "A2" })
    }

    @Test("A string that breathes by a cent does not set the needle swinging")
    func needleRestsWhileTheStringBreathes() {
        let tracker = ReadingTracker()
        tracker.targets = [Target(note: "A4", midi: 69)]
        var needle: [Double] = []
        for hop in 0..<200 {
            let time = Double(hop) * 21.3
            let breath = 1.2 * sin(2 * .pi * 1.5 * time / 1000) + (hop % 2 == 0 ? 0.4 : -0.4)
            if let r = tracker.push(frequency: 440 * pow(2, (3 + breath) / 1200), sigma: 0.5, time: time) { needle.append(r.cents) }
        }
        let settled = needle.dropFirst(50)
        #expect(settled.max()! - settled.min()! < 0.6)

        // And a real turn of the peg, ten cents, is on the dial within a quarter of a second.
        var moved = 0.0
        for hop in 200..<212 {
            moved = tracker.push(frequency: 440 * pow(2, 13.0 / 1200), sigma: 0.5, time: Double(hop) * 21.3)?.cents ?? 0
        }
        #expect(moved > 10, "At \(moved) after a quarter of a second")
    }

    @Test("A reading missing for a moment is not called old; missing for longer, it is, and then goes")
    func briefDropoutDoesNotFlicker() throws {
        let rate = 48000.0
        let audio = Self.tone(rate, seconds: 1) { _ in 440 } + [Float](repeating: 0, count: Int(rate * 2))
        let engine = ReadingEngine(configuration: Self.ukulele(), sampleRate: rate)
        let hops = engine.push(audio, sampleRate: rate)
        let last = try #require(hops.last { $0.trace.tracked != nil }).trace.streamTimeMs
        for hop in hops where hop.trace.streamTimeMs > last {
            let since = hop.trace.streamTimeMs - last
            if since < 1000 * ReadingEngine.heldAfter {
                #expect(hop.display == .unchanged)
            } else if since < 1000 {
                #expect(hop.display.reading?.freshness == .held)
            } else {
                #expect(hop.display == .cleared)
            }
        }
    }

    /// A tone with two overtones whose pitch is a function of time.
    private static func tone(
        _ rate: Double, seconds: Double, amplitude: Double = 0.1, partials: [Double] = [1, 0.5, 0.25],
        _ frequency: (Double) -> Double
    ) -> [Float] {
        var phase = 0.0
        return (0..<Int(rate * seconds)).map { i in
            phase += 2 * .pi * frequency(Double(i) / rate) / rate
            return Float(partials.enumerated().reduce(0.0) { $0 + amplitude * $1.element * sin(Double($1.offset + 1) * phase) })
        }
    }

    @Test("A string moved by any amount is read where it is now, never where it was",
          arguments: [-65.0, -60, -55, -50, -45, -40, -30, -15, 15, 30, 40, 45, 50, 55, 60, 65])
    func pitchStepIsFollowed(cents: Double) throws {
        let rate = 48000.0
        let audio = Self.tone(rate, seconds: 3) { $0 < 1 ? 440 : 440 * pow(2, cents / 1200) }
        let engine = ReadingEngine(configuration: Self.ukulele(), sampleRate: rate)
        let after = engine.push(audio, sampleRate: rate).filter { $0.trace.streamTimeMs > 1500 }
        #expect(!after.isEmpty)
        for hop in after {
            let tracked = try #require(hop.trace.tracked)
            #expect(abs(tracked.cents - cents) < 3 && !tracked.inTune)
        }
    }

    @Test("A small turn of the peg shows after the needle has settled", arguments: [-3.0, 2, 3])
    func smallMoveIsShown(cents: Double) throws {
        let rate = 48000.0
        let audio = Self.tone(rate, seconds: 4) { $0 < 2.5 ? 440 : 440 * pow(2, cents / 1200) }
        let engine = ReadingEngine(configuration: Self.ukulele(), sampleRate: rate)
        let hop = try #require(engine.push(audio, sampleRate: rate).last { $0.trace.streamTimeMs < 3000 })
        #expect(abs((hop.trace.tracked?.cents ?? 99) - cents) < 1)
    }

    @Test("A quiet hum that was there first is the room, and a string over it is still read",
          arguments: [369.0, 355.4, 110, 100, 120])
    func roomToneIsNotANote(hum: Double) throws {
        let rate = 48000.0
        for configuration in [Self.ukulele(), Self.guitar] {
            var audio = Self.tone(rate, seconds: 4, amplitude: 0.0008) { _ in hum }
            #expect(Self.needle(audio, rate: rate, configuration: configuration).isEmpty)

            let string = Self.string(PitchMath.midiFrequency(64), rate: rate, seconds: 2, noise: 0)
            for i in string.indices { audio[Int(rate * 2) + i] += string[i] * 0.1 }
            #expect(Self.needle(audio, rate: rate, configuration: configuration).last?.note == "E4")
        }
    }

    @Test("A string is confirmed in tune at every rate a microphone runs at",
          arguments: [8000.0, 16000, 22050, 44100, 48000, 96000])
    func confirmsAtEveryRate(rate: Double) {
        let audio = Self.tone(rate, seconds: 4) { _ in 110 }
        let guided = ReadingEngine.Configuration(Tuning.resolve(
            instrument: .guitar, tuningId: "standard", customMidi: [], mode: .guided, a4: 440.0))
        #expect(Self.needle(audio, rate: rate, configuration: Self.guitar).last?.inTune == true)
        let low = Self.tone(rate, seconds: 4) { _ in PitchMath.midiFrequency(40) }
        let engine = ReadingEngine(configuration: guided, sampleRate: rate)
        #expect(engine.push(low, sampleRate: rate).contains { $0.completedString == 0 })
    }

    @Test("Something knocked is never confirmed; a string that dies quickly still is", arguments: [0.083, 0.12, 0.3])
    func knockIsNotConfirmed(decay: Double) {
        // A struck object: two resonances with nothing to do with each other, one on a String.
        let rate = 48000.0
        var audio = Self.bury([Float](repeating: 0.0002, count: Int(rate * 3)), rate: rate, snr: 0)
        for i in 0..<Int(rate * 2) {
            let t = Double(i) / rate
            audio[Int(rate) + i] += Float(0.05 * exp(-t / decay) * (sin(2 * .pi * 392 * t) + 0.7 * sin(2 * .pi * 631.1 * t)))
        }
        let confirmed = Self.needle(audio, rate: rate, configuration: Self.ukulele()).contains { $0.inTune == true }
        #expect(confirmed == (decay > 0.2))
    }

    @Test("A note whose own partials are plainly there is not taken for the String an octave above",
          arguments: [[0.1, 1, 0.1, 0.4], [1, 1, 0.1, 0.4], [1, 0.5, 0.3, 0.2]])
    func octaveBelowAStringIsNotTheString(partials: [Double]) {
        // Low G under a high-G tuning.
        let audio = Self.tone(48000, seconds: 3, amplitude: 0.03, partials: partials) { _ in 196 }
        #expect(!Self.needle(audio, rate: 48000, configuration: Self.ukulele()).contains { $0.note == "G4" })
        #expect(Self.needle(audio, rate: 48000, configuration: Self.ukulele(mode: .chromatic)).last?.note == "G3")
    }

    @Test("A tone that was there first is read when it is loud enough not to be the room",
          arguments: [248.5, 355.8, 392, 408.9])
    func loudToneFromTheStartIsRead(frequency: Double) {
        let audio = Self.tone(48000, seconds: 2, amplitude: 0.003, partials: [1]) { _ in frequency }
        #expect(!Self.needle(audio, rate: 48000, configuration: Self.ukulele()).isEmpty)
    }

    @Test("A pitch sliding through a String is not picked up")
    func glideIsNotAString() {
        // A voice: rising 200 cents a second, straight through A4.
        let audio = [Float](repeating: 0, count: 48000) + Self.tone(48000, seconds: 1) { 440 * pow(2, ($0 - 0.5) * 200 / 1200) }
        #expect(Self.needle(audio, rate: 48000, configuration: Self.ukulele()).isEmpty)
    }

    @Test("A slack string is shown coming up from most of an octave below", arguments: [-850.0, -500, -300, 300])
    func slackStringIsShown(cents: Double) {
        let string = cents < 0 ? 261.63 : 440.0
        let audio = [Float](repeating: 0, count: 24000)
            + Self.tone(48000, seconds: 1) { _ in string * pow(2, cents / 1200) }
        let last = Self.needle(audio, rate: 48000, configuration: Self.ukulele()).last
        #expect(last?.note == (cents < 0 ? "C4" : "A4"))
        #expect(abs((last?.displayCents ?? 0) - cents) < 2)
    }

    @Test("As a string dies and one wandering partial is left, the needle stays where the string was")
    func dyingTailDoesNotDrag() {
        // Three partials, gone within half a second, and a fundamental that then drifts 12 cents, as recorded.
        let rate = 48000.0
        var audio = [Float](repeating: 0, count: Int(rate * 2.4)), phase = 0.0
        var noise: UInt64 = 7
        for i in audio.indices {
            noise = noise &* 6364136223846793005 &+ 1442695040888963407
            audio[i] = (Float(noise >> 40) / Float(1 << 24) - 0.5) * 0.0006
        }
        for i in Int(rate * 0.3)..<audio.count {
            let t = Double(i) / rate - 0.3
            phase += 2 * .pi * 392 * pow(2, -12 * max(0, min(1, (t - 1.25) / 0.6)) / 1200) / rate
            let own = 0.05 * exp(-t / 0.28) * sin(phase)
            let rest = 0.03 * exp(-t / 0.07) * (sin(2 * phase) + sin(3 * phase))
            audio[i] += Float((own + rest) * min(1, t / 0.003))
        }
        let readings = Self.needle(audio, rate: rate, configuration: Self.ukulele())
        #expect(readings.count > 40)
        #expect((readings.map { abs($0.displayCents) }.max() ?? 99) < 8)
    }

    @Test("A peg turned late in a pure, fading note is followed")
    func lateTurnIsFollowed() {
        let rate = 48000.0
        var audio = [Float](repeating: 0, count: Int(rate * 4)), phase = 0.0
        for i in Int(rate * 0.3)..<audio.count {
            let t = Double(i) / rate - 0.3
            phase += 2 * .pi * 440 * pow(2, (-30 + max(0, min(30, (t - 2) * 30))) / 1200) / rate
            audio[i] = Float(0.05 * exp(-t / 0.8) * sin(phase) * min(1, t / 0.003))
        }
        // The turn ends a second before the audio does.
        #expect(abs(Self.needle(audio, rate: rate, configuration: Self.ukulele()).last?.displayCents ?? 99) < 1.5)
    }

    @Test("A low A with its fundamental buried is not taken for the high E it shares a line with")
    func thirdPartialIsNotAString() {
        let guitar = ReadingEngine.Configuration(Tuning.resolve(
            instrument: .guitar, tuningId: "standard", customMidi: [], mode: .auto, a4: 440))
        let tone = Self.tone(48000, seconds: 3, amplitude: 0.01, partials: [0.02, 1, 1.4, 1.2, 0.1]) { _ in 110.8 }
        let audio = Self.bury(tone, rate: 48000, snr: -6)
        #expect(!Self.needle(audio, rate: 48000, configuration: guitar).contains { $0.note == "E4" })
    }

    @Test("After a gap, a different pitch is believed in a quarter of a second, not a whole one")
    func returnAfterAGapIsPrompt() throws {
        let tracker = ReadingTracker()
        tracker.targets = [Target(note: "A4", midi: 69)]
        var time = 0.0
        while time < 500 { _ = tracker.push(frequency: 440, sigma: 0.5, time: time); time += 21.3 }
        time += 400
        let resumed = time
        while time < resumed + 1000, tracker.push(frequency: 445, sigma: 2, time: time) == nil { time += 21.3 }
        #expect(time - resumed < 280)
    }

    @Test("The reference path wanders on the same audio, which is why it is not what runs")
    func referenceWandersOnQuietC() throws {
        let wav = try #require(AudioTestHelpers.loadWav(name: "quiet_c"))
        let reference = Self.needle(wav.samples, rate: wav.sampleRate, configuration: Self.ukulele(), pipeline: .reference)
            .map(\.displayCents)
        let band = (reference.max() ?? 0) - (reference.min() ?? 0)
        #expect(band > 12.0, "If the reference no longer wanders, the case for the precise path needs remaking")
    }

    @Test("A string is read to within a cent through noise and stretched partials",
          arguments: [(40, 48000.0), (45, 44100.0), (55, 48000.0), (64, 44100.0)])
    func stringIsReadAccurately(midi: Int, rate: Double) throws {
        let guitar = ReadingEngine.Configuration(Tuning.resolve(
            instrument: .guitar, tuningId: "standard", customMidi: [], mode: .auto, a4: 440.0))
        let truth = 3.0 // cents sharp
        let frequency = PitchMath.midiFrequency(midi) * pow(2, truth / 1200)
        let readings = Self.needle(Self.string(frequency, rate: rate, seconds: 3), rate: rate, configuration: guitar)
        try #require(readings.count > 60)

        let settled = readings.dropFirst(15).map(\.displayCents)
        // Within a cent and a half of the fundamental throughout: the partials above it
        // are sharp by up to several cents, and none of that may leak into the reading.
        #expect(settled.allSatisfy { abs($0 - truth) < 1.5 },
                "Read \(settled.min() ?? 0)...\(settled.max() ?? 0), true \(truth)")
        let steps = zip(settled.dropFirst(), settled).map { abs($0 - $1) }
        #expect(Self.percentile(steps, 0.95) < 0.3)
    }

    @Test("A peg turn is followed, not smoothed away")
    func pegTurnIsFollowed() throws {
        // A4, twenty cents flat, brought up to pitch over half a second, then held.
        let rate = 48000.0
        var phase = 0.0
        let samples: [Float] = (0..<Int(rate * 2.5)).map { i in
            let t = Double(i) / rate
            let cents = t < 1.0 ? -20.0 : (t < 1.5 ? -20.0 + 40.0 * (t - 1.0) : 0.0)
            phase += 2 * .pi * 440.0 * pow(2, cents / 1200) / rate
            return Float(0.1 * sin(phase) + 0.05 * sin(2 * phase))
        }
        let engine = ReadingEngine(configuration: Self.ukulele(), sampleRate: rate)
        var byTime: [(t: Double, cents: Double)] = []
        var position = 0
        while position < samples.count {
            let end = min(position + 1024, samples.count)
            for hop in engine.push(Array(samples[position..<end]), sampleRate: rate) {
                if let reading = hop.display.reading, reading.freshness == .fresh {
                    byTime.append((hop.trace.streamTimeMs / 1000, reading.displayCents))
                }
            }
            position = end
        }
        // Mid-turn, at 80 cents a second, the needle is about a tenth of a second behind
        // the string: half an analysis window plus the smoothing.
        let mid = try #require(byTime.last { $0.t <= 1.3 })
        #expect(abs(mid.cents - (-8.0)) < 9.0, "Mid-turn needle at \(mid.cents)")
        // A quarter of a second after the turn stops, it has arrived and stays.
        let after = byTime.filter { $0.t >= 1.75 }.map(\.cents)
        #expect(!after.isEmpty && after.allSatisfy { abs($0) < 1.0 })
    }

    @Test("Chromatic mode names a Note that is nowhere near a String, and smooths it")
    func chromaticIsChromatic() throws {
        // F♯3 on a ukulele tuned G C E A: six semitones from the nearest String.
        let rate = 44100.0
        let frequency = PitchMath.midiFrequency(54) * pow(2, 7.0 / 1200)
        let samples: [Float] = (0..<Int(rate * 1.5)).map { i in
            let t = Double(i) / rate
            return Float(0.1 * sin(2 * .pi * frequency * t) + 0.04 * sin(4 * .pi * frequency * t))
        }
        let readings = Self.needle(samples, rate: rate, configuration: Self.ukulele(mode: .chromatic))
        let last = try #require(readings.last)
        #expect(last.note == "F♯3")
        #expect(last.inTune == nil)
        #expect(abs(last.displayCents - 7.0) < 0.5)
    }

    @Test("In tune takes 150 ms of being there, and does not flicker at the edge")
    func inTuneIsConfirmedAndHeld() {
        let tracker = ReadingTracker()
        tracker.targets = [Target(note: "A4", midi: 69)]
        var time = 0.0
        var firstInTune: Double?
        // Dead on for a second.
        while time < 1000 {
            if tracker.push(frequency: 440.0, time: time)?.inTune == true, firstInTune == nil { firstInTune = time }
            time += 21.3
        }
        // Under a tenth of a second to pick the String up, then 150 ms.
        #expect((firstInTune ?? 0) >= 200 && (firstInTune ?? 9999) < 270)

        // Hovering just outside tolerance does not drop a verdict already given...
        var verdicts: [Bool] = []
        while time < 2000 {
            verdicts.append(tracker.push(frequency: 440.0 * pow(2, 5.6 / 1200), time: time)?.inTune ?? false)
            time += 21.3
        }
        #expect(verdicts.allSatisfy { $0 })
        // ...and clearly leaving does.
        var left = true
        while time < 2600 {
            left = tracker.push(frequency: 440.0 * pow(2, 12.0 / 1200), time: time)?.inTune ?? false
            time += 21.3
        }
        #expect(!left)
    }
}
