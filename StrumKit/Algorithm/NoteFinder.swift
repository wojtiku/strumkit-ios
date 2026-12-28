// StrumKit/Algorithm/NoteFinder.swift
import Accelerate
import Foundation

/// Decides which note is sounding, however quiet it is.
///
/// A period detector asks whether the *waveform* repeats, and as soon as the room is as
/// loud as the string it does not. But the string puts its energy into a handful of narrow
/// lines and the room spreads its own across the whole spectrum, so line by line the string
/// is still far above the noise. This looks for the lines, and for the one fundamental that
/// explains them together.
///
/// It looks through three windows at once. The short one hears a fresh pluck within a
/// tenth of a second; the long one gathers four times the evidence, which is what brings a
/// faint string out of the noise. A loud note never waits for the long one.
///
/// What a line is worth is measured against the noise *at that frequency*, taken from its
/// neighbourhood in the spectrum and from what the room sounded like before anything was
/// played. There is no absolute level anywhere in here: only how far something stands out.
///
/// The answer is a note, good to a few tens of cents. `PartialLock` measures it.
final class NoteFinder {
    struct Tuning: Sendable, Equatable {
        /// The analysis windows, in seconds; each becomes the nearest power of two.
        var windows: [Double] = [0.085, 0.170, 0.340]
        /// How much evidence each window needs to name a note that nothing is known about.
        var acquire: [Double] = [7, 7, 7]
        /// How much is needed to go on hearing one that has already been named.
        var hold: Double = 3.5
        /// How much more evidence a different note needs than the one already named.
        var switchMargin: Double = 1.25
        /// How much louder, in lines of its own, a newly plucked **String** has to be than
        /// the one still ringing to take over from it (power ratio).
        var takeover: Double = 2
        /// Hops in a row a new note must be heard, when it is clear and when it is faint.
        var clearHops: Int = 2
        var faintHops: Int = 3
        /// Evidence above this multiple of `acquire` is clear.
        var clearFactor: Double = 1.8
        var highestPartial: Int = 10
        /// What the same evidence is worth for a note far from every **String** being tuned.
        /// With half the partials buried a note and its octave look alike, and the one that
        /// is a **String** is the better bet. `nearCents` away it starts to count for less,
        /// `farCents` away it counts for this much.
        var strangerWorth: Double = 0.62
        var nearCents: Double = 80
        var farCents: Double = 180
        /// Whatever is already sounding when the tuner starts listening is taken for the
        /// room (a fan, a charger, the mains) for this long, unless it is louder than
        /// `loud` (amplitude, full scale 1), which no room is. A steady tone stands out of
        /// the spectrum exactly as a string does; what gives it away is that nobody plucked it.
        var firstImpression: Double = 0.5
        var loud: Double = 0.002
        /// A line this far below the strongest is no evidence of anything (power ratio).
        var dynamicRange: Double = 1e-4
    }

    struct Note: Sendable, Equatable {
        var frequency: Double
        /// Evidence as a multiple of what naming a note from silence needs.
        var strength: Double
    }

    private struct Peak { var frequency: Double; var evidence: Double; var power: Double }
    private struct Candidate { var frequency: Double; var score: Double }

    private final class Scale {
        let size: Int
        let log2n: vDSP_Length
        let setup: FFTSetup
        let window: [Float]
        var samples: [Float]
        var real: [Float]
        var imaginary: [Float]
        var power: [Float]
        /// What the room sounds like when nothing is being played, bin by bin.
        var room: [Float]
        /// Whether `room` holds anything yet.
        var met = false
        var peaks: [Peak] = []

        init(size: Int) {
            self.size = size
            log2n = vDSP_Length(size.trailingZeroBitCount)
            setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
            var w = [Float](repeating: 0, count: size)
            vDSP_hann_window(&w, vDSP_Length(size), Int32(vDSP_HANN_DENORM))
            window = w
            samples = [Float](repeating: 0, count: size)
            real = [Float](repeating: 0, count: size / 2)
            imaginary = real
            power = real
            room = real
        }

        deinit { vDSP_destroy_fftsetup(setup) }

        func transform(_ history: ArraySlice<Float>) {
            var mean: Float = 0
            history.suffix(size).withUnsafeBufferPointer { source in
                vDSP_meanv(source.baseAddress!, 1, &mean, vDSP_Length(size))
                var offset = -mean
                vDSP_vsadd(source.baseAddress!, 1, &offset, &samples, 1, vDSP_Length(size))
            }
            vDSP.multiply(samples, window, result: &samples)
            real.withUnsafeMutableBufferPointer { re in
                imaginary.withUnsafeMutableBufferPointer { im in
                    var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                    samples.withUnsafeBytes { raw in
                        vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(size / 2))
                    }
                    vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(size / 2))
                }
            }
            power[0] = 0
        }
    }

    let tuning: Tuning
    /// The **Strings** being tuned, in Hz. Empty when any note is as likely as another.
    var expected: [Double] = []
    private var scales: [Scale] = []
    private var scaleRate = 0.0
    private var current: Double?
    /// How long this stream has been listened to, in samples.
    private var heard = 0
    private var pending: (frequency: Double, hops: Int)?

    init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    /// Forgets the note. What has been learned about the room is kept: a **String** being
    /// changed does not change the room.
    func reset() {
        current = nil
        pending = nil
    }

    /// Starts again for a different stream.
    func restart() {
        reset()
        scaleRate = 0
        heard = 0
    }

    /// - Parameters:
    ///   - history: the most recent audio, newest last.
    ///   - range: the frequencies a note may have.
    func find(history: ArraySlice<Float>, sampleRate: Double, range: ClosedRange<Double>) -> Note? {
        prepare(sampleRate: sampleRate)
        var found: [Candidate?] = []
        var held = 0.0
        var heldFrequency = 0.0
        for scale in scales {
            guard history.count >= scale.size else { found.append(nil); continue }
            scale.transform(history)
            if Double(heard) < tuning.firstImpression * sampleRate { meetRoom(scale) }
            findPeaks(scale, sampleRate: sampleRate, range: range)
            found.append(strongest(scale.peaks, binHz: sampleRate / Double(scale.size), range: range))
            if let current {
                let here = refined(current, scale: scale, sampleRate: sampleRate)
                if here.score > held { held = here.score; heldFrequency = here.frequency }
            }
        }

        heard += FaithfulCaptureFraming.hopSize

        // The shortest window that is sure of itself speaks for now; failing that, the
        // one with the most to go on.
        var best: (candidate: Candidate, strength: Double)?
        for (i, candidate) in found.enumerated() {
            guard let candidate else { continue }
            let strength = candidate.score / tuning.acquire[min(i, tuning.acquire.count - 1)]
            if best == nil || (best!.strength < tuning.clearFactor && strength > best!.strength) {
                best = (candidate, strength)
            }
        }

        if let sounding = current {
            if let rival = louder(than: sounding, sampleRate: sampleRate, range: range) {
                propose(rival.frequency, strength: rival.score / tuning.acquire[0])
            } else if let best, best.strength >= 1, distance(best.candidate.frequency, sounding) > 60,
               best.candidate.score > held * tuning.switchMargin,
               !isRemnant(best.candidate.frequency, beside: sounding, sampleRate: sampleRate) {
                propose(best.candidate.frequency, strength: best.strength)
            } else {
                pending = nil
            }
            if current == sounding {
                if held >= tuning.hold {
                    current = heldFrequency
                } else if pending == nil {
                    current = nil
                }
            }
        } else if let best, best.strength >= 1 {
            propose(best.candidate.frequency, strength: best.strength)
        } else {
            pending = nil
        }

        if current == nil, (best?.strength ?? 0) < 0.8 { learnRoom() }
        guard let current else { return nil }
        return Note(frequency: current, strength: max(best?.strength ?? 0, held / tuning.acquire[0]))
    }

    /// Counts a note towards being named.
    private func propose(_ frequency: Double, strength: Double) {
        if let p = pending, distance(p.frequency, frequency) <= 60 {
            pending = (frequency, p.hops + 1)
        } else {
            pending = (frequency, 1)
        }
        let needed = strength >= tuning.clearFactor ? tuning.clearHops : tuning.faintHops
        if pending!.hops >= needed {
            current = frequency
            pending = nil
        }
    }

    private func distance(_ a: Double, _ b: Double) -> Double { abs(1200 * log2(a / b)) }

    private func prepare(sampleRate: Double) {
        guard sampleRate != scaleRate else { return }
        scaleRate = sampleRate
        scales = tuning.windows.map { seconds in
            Scale(size: 1 << max(9, Int(log2(seconds * sampleRate).rounded())))
        }
    }

    // MARK: - Lines

    /// Finds every line that stands out of the noise, and how far.
    private func findPeaks(_ scale: Scale, sampleRate: Double, range: ClosedRange<Double>) {
        let binHz = sampleRate / Double(scale.size)
        let low = max(2, Int(range.lowerBound * 0.9 / binHz))
        let high = min(scale.size / 2 - 3, Int(min(5000, sampleRate * 0.45) / binHz))
        scale.peaks.removeAll(keepingCapacity: true)
        guard high > low + 8 else { return }

        // The noise around each frequency: a low quantile of the neighbourhood, which the
        // lines themselves, being few, do not move. Sampled every sixth of an octave.
        var knots: [(bin: Double, level: Double)] = []
        var centre = Double(low)
        var neighbourhood: [Float] = []
        while true {
            let half = max(14, Int(centre * 0.2))
            let a = max(2, Int(centre) - half), b = min(scale.size / 2 - 1, Int(centre) + half)
            neighbourhood.removeAll(keepingCapacity: true)
            neighbourhood.append(contentsOf: scale.power[a...b])
            neighbourhood.sort()
            // For noise the 30th percentile sits at 0.357 of the mean.
            knots.append((centre, Double(neighbourhood[neighbourhood.count * 3 / 10]) / 0.357))
            if centre >= Double(high) { break }
            centre = min(Double(high), max(centre + 6, centre * 1.122))
        }

        var strongest: Float = 0
        scale.power.withUnsafeBufferPointer {
            vDSP_maxv($0.baseAddress! + low, 1, &strongest, vDSP_Length(high - low))
        }
        let least = max(Double(strongest) * tuning.dynamicRange, 1e-20)

        var knot = 0
        for bin in low..<high {
            let p = scale.power[bin]
            guard p > scale.power[bin - 1], p >= scale.power[bin + 1] else { continue }
            while knot + 2 < knots.count, Double(bin) > knots[knot + 1].bin { knot += 1 }
            let from = knots[knot], to = knots[min(knot + 1, knots.count - 1)]
            let along = to.bin > from.bin ? min(1, max(0, (Double(bin) - from.bin) / (to.bin - from.bin))) : 0
            let nearby = from.level + (to.level - from.level) * along
            let room = Double(max(scale.room[bin - 1], scale.room[bin], scale.room[bin + 1]))
            let ratio = Double(p) / max(nearby, room, least)
            // One noise peak in twenty or so gets past this; a chord of them does not.
            guard ratio > 3 else { continue }
            let l = log(Double(max(scale.power[bin - 1], 1e-30))), c = log(Double(p))
            let r = log(Double(max(scale.power[bin + 1], 1e-30)))
            let bend = l - 2 * c + r
            let offset = bend < 0 ? max(-0.5, min(0.5, 0.5 * (l - r) / bend)) : 0
            scale.peaks.append(Peak(frequency: (Double(bin) + offset) * binHz, evidence: log2(ratio / 3) + 1, power: Double(p)))
        }
    }

    /// Takes in what is there before anything can have been played. The least of it, so that
    /// a string plucked in the first moments is not learned along with the room.
    private func meetRoom(_ scale: Scale) {
        // A Hann-windowed tone of amplitude A peaks at (A·size/2)².
        let loudest = Float(pow(tuning.loud * Double(scale.size) / 2, 2))
        // A loud line is spread over the bins beside its peak, so those are not the room either.
        var clearOf = -1
        for i in scale.room.indices {
            if i + 4 < scale.power.count, scale.power[i + 4] > loudest { clearOf = i + 8 }
            let p = i <= clearOf ? 0 : scale.power[i]
            scale.room[i] = scale.met ? min(scale.room[i], p) : p
        }
        scale.met = true
    }

    /// Averages what is there now into what the room is known to sound like.
    private func learnRoom() {
        for scale in scales {
            for i in scale.room.indices {
                let p = scale.power[i]
                scale.room[i] += (p < scale.room[i] ? 0.08 : 0.02) * (p - scale.room[i])
            }
        }
    }

    // MARK: - Notes

    /// The fundamental that best explains the lines.
    private func strongest(_ peaks: [Peak], binHz: Double, range: ClosedRange<Double>) -> Candidate? {
        var best: Candidate?
        for peak in peaks {
            for k in 1...4 {
                let f = peak.frequency / Double(k)
                guard f >= range.lowerBound else { break }
                guard f <= range.upperBound else { continue }
                let score = score(f, peaks: peaks, binHz: binHz)
                if score > (best?.score ?? 0) { best = Candidate(frequency: f, score: score) }
            }
        }
        return best
    }

    /// The same note, wherever it has moved to since the last hop.
    private func refined(_ frequency: Double, scale: Scale, sampleRate: Double) -> Candidate {
        let binHz = sampleRate / Double(scale.size)
        var best = Candidate(frequency: frequency, score: score(frequency, peaks: scale.peaks, binHz: binHz))
        for peak in scale.peaks {
            let k = (peak.frequency / frequency).rounded()
            guard k >= 1, k <= 6 else { continue }
            let f = peak.frequency / k
            guard distance(f, frequency) < 45 else { continue }
            let s = score(f, peaks: scale.peaks, binHz: binHz)
            if s > best.score { best = Candidate(frequency: f, score: s) }
        }
        return best
    }

    // MARK: - One string ringing under another

    // Evidence is how far lines stand out of the noise, and a string that was plucked two
    // seconds ago can stand out as far as the one plucked just now. What tells them apart
    // is how loud each is, in the lines that are not common to both.

    /// A note that is not the one sounding, and is louder than it.
    private func louder(than sounding: Double, sampleRate: Double, range: ClosedRange<Double>) -> Candidate? {
        for scale in scales.prefix(2) {
            let binHz = sampleRate / Double(scale.size)
            let others = scale.peaks.filter { !Self.explains(sounding, $0.frequency, binHz: binHz) }
            guard let rival = strongest(others, binHz: binHz, range: range),
                  rival.score >= tuning.acquire[0], distance(rival.frequency, sounding) > 60 else { continue }
            let own = ownPower(of: rival.frequency, beside: sounding, in: scale.peaks, binHz: binHz)
            if own.first > tuning.takeover * own.second { return rival }
        }
        return nil
    }

    /// Whether a note is what is left of an earlier one, under the one sounding now.
    private func isRemnant(_ f: Double, beside sounding: Double, sampleRate: Double) -> Bool {
        guard scales.count > 1 else { return false }
        let scale = scales[1]
        let own = ownPower(of: f, beside: sounding, in: scale.peaks, binHz: sampleRate / Double(scale.size))
        // Notes an octave apart share nearly everything, and this has nothing to say there.
        return own.second > tuning.takeover * own.first && own.second > 0.1 * own.shared
    }

    /// The power in the lines that belong to one of two notes and not to the other.
    private func ownPower(
        of a: Double, beside b: Double, in peaks: [Peak], binHz: Double
    ) -> (first: Double, second: Double, shared: Double) {
        var first = 0.0, second = 0.0, shared = 0.0
        for peak in peaks {
            switch (Self.explains(a, peak.frequency, binHz: binHz), Self.explains(b, peak.frequency, binHz: binHz)) {
            case (true, true): shared += peak.power
            case (true, false): first += peak.power
            case (false, true): second += peak.power
            case (false, false): break
            }
        }
        return (first, second, shared)
    }

    private static func explains(_ f: Double, _ line: Double, binHz: Double) -> Bool {
        let k = (line / f).rounded()
        return k >= 1 && k <= 12 && abs(line - f * k) < max(0.75 * binHz, f * k * 0.012)
    }

    /// How much of what is heard a fundamental accounts for.
    ///
    /// Lower partials count for more, so a note beats the octave below it, which explains
    /// the same lines with higher numbers. Lines half way between partials count against,
    /// so a note beats the octave above it, which would leave every other line unexplained.
    private func score(_ f: Double, peaks: [Peak], binHz: Double) -> Double {
        var explained = 0.0, unexplained = 0.0
        var claimed = [Double](repeating: 0, count: tuning.highestPartial + 1)
        var between = claimed
        var below = 0.0, above = 0.0   // lines at two and at four thirds
        for peak in peaks {
            let position = peak.frequency / f
            if position > Double(tuning.highestPartial) + 0.3 { break }
            let k = Int(position.rounded())
            if k >= 1 {
                // Partials of a real string run sharp, more so the higher they are.
                let tolerance = max(0.55 * binHz, f * Double(k) * 0.012)
                let miss = abs(peak.frequency - f * Double(k)) / tolerance
                if miss < 1 {
                    claimed[k] = max(claimed[k], peak.evidence * (1 - 0.5 * miss * miss))
                    continue
                }
            }
            if abs(position - 2.0 / 3) < max(0.55 * binHz / f, 0.012) { below = max(below, peak.evidence) }
            if abs(position - 4.0 / 3) < max(0.55 * binHz / f, 0.016) { above = max(above, peak.evidence) }
            let h = Int(position)
            if h < 4, abs(peak.frequency - f * (Double(h) + 0.5)) < max(0.55 * binHz, f * 0.03) {
                between[h] = max(between[h], peak.evidence)
            }
        }
        for k in 1...tuning.highestPartial { explained += claimed[k] * pow(Double(k), -0.7) }
        for h in 0..<4 { unexplained += between[h] * pow(Double(h) + 0.5, -0.7) }
        // Strong even partials with no odd ones between them belong to the octave above.
        let hollow = max(0, min(claimed[2], claimed[4]) - max(claimed[3], claimed[5]) - 5)
        // Lines at two and four thirds about as strong as the first, and next to nothing of its
        // own above it: this is the third partial of a lower note whose fundamental is buried.
        // (Another string a fourth below, still ringing, leaves such lines too, but fainter.)
        let thirds = min(below, above)
        let third = 2.5 * max(0, thirds - max(claimed[2], claimed[3])) * max(0, min(1, thirds - claimed[1] + 3))
        // The strings are a tie-break for when partials are buried. A note whose own odd
        // partials are plainly there is that note, wherever the strings are.
        let plain = max(0, min(1, (min(claimed[1], max(claimed[3], claimed[5])) - 4) / 3))
        let worth = likelihood(f)
        return (explained - 0.35 * unexplained - hollow - third) * (worth + (1 - worth) * plain)
    }

    private func likelihood(_ f: Double) -> Double {
        guard let nearest = expected.map({ distance(f, $0) }).min() else { return 1 }
        let far = max(0, min(1, (nearest - tuning.nearCents) / (tuning.farCents - tuning.nearCents)))
        return 1 + (tuning.strangerWorth - 1) * far
    }
}
