// StrumKit/Algorithm/PartialLock.swift
import Foundation

/// Measures the pitch of the sounding string, precisely, and says how sure it is.
///
/// The note finder answers *which note is sounding*. This stage answers a narrower
/// question — *exactly how fast is the string vibrating* — partial by partial, each in its
/// own narrow band, where the string stands tens of decibels above the noise long after
/// the waveform as a whole does not. It finds the peak of the windowed spectrum at each of
/// the first few partials and follows them from hop to hop. The window lengthens as the
/// string fades: more evidence for a faint note, less lag for a clear one.
///
/// No single partial is trusted. On the recordings a fundamental 35 dB above the noise
/// still swings by four cents, because a real string vibrates in two planes at slightly
/// different rates and the two beat, while the third and fourth partials of the same note
/// hold still. Nor are the partials exact multiples of the fundamental: on the recordings
/// the second is up to 8 cents off and the fifth and sixth 10 to 30 sharp.
///
/// So the pitch and every partial's offset from it are estimated together, by a Kalman
/// filter whose state is exactly those numbers. Each partial votes with the variance its
/// clarity earns. A turn of the peg moves all of them and passes straight through; one
/// partial's wobble is outvoted; and when a partial fades the pitch does not jump, because
/// what that partial had been contributing is already known.
///
/// What it will not do is name a note by itself. A lock starts only where the finder
/// pointed, moves only as far as a string can be turned between hops, and is dropped when
/// the finder keeps pointing somewhere else or stops pointing at all.
final class PartialLock {
    struct Tuning: Sendable, Equatable {
        /// Length of the analysis window. Precision improves with the 1.5th power of this,
        /// and the reading lags a moving pitch by half of it.
        var windowSeconds: Double = 0.170
        /// The window a lock starts with, and the one used while the pitch is moving, so
        /// that an onset is not diluted by what came before it and a peg turn is followed
        /// rather than averaged.
        var shortWindowSeconds: Double = 0.085
        /// The window for a faint string. Twice the length is twice the evidence, and three
        /// times the precision; what it costs is lag, which a faint note can afford.
        var faintWindowSeconds: Double = 0.340
        /// Below `faintSNR` a string is faint, above `clearSNR` it is not, and in between
        /// everything that depends on it slides, so nothing jumps as a note fades.
        var faintSNR: Double = 20
        var clearSNR: Double = 32
        /// How far from where it is expected a partial is searched for, in cents: when a
        /// lock starts, in a clear one, and in a faint one. In a third of a second of audio
        /// nothing moves far, and the next line along is likely to be noise.
        var acquireCents: Double = 55
        var followCents: Double = 35
        var faintFollowCents: Double = 14
        /// A partial has to stand this far above the noise around it, in dB, to be measured.
        var presentSNR: Double = 9
        /// One partial this clear is enough to go on; fainter ones have to agree in pairs.
        var aloneSNR: Double = 13
        /// A partial this clear is no accident of the noise.
        var plainSNR: Double = 15
        /// The highest partial measured.
        var maxPartial: Int = 8
        /// A reading less certain than this, in cents, is not given.
        var worstSigma: Double = 9
        /// How far the pitch may move from one hop to the next, in cents, as far as the
        /// lock is concerned: a brisk turn of the peg. The needle's calm is not its job.
        var motionPerHop: Double = 5
        /// How long a lock may carry on with no agreement from the finder.
        var unsupportedMs: Double = 250
        /// The finder has to disagree this many hops in a row, consistently, before a
        /// lock is given up for a different note.
        var disagreementHops: Int = 2
        /// Within this many cents the finder agrees with the lock. Further off, but still
        /// about the same note, the string has been moved: what the lock can still find
        /// where it is looking is only the skirt of the line that left. That takes a hop or
        /// two more to believe, because the finder is not precise.
        var agreementCents: Double = 20
        var displacedHops: Int = 4
        /// A steady drift faster than this, in cents per hop, counts as the pitch moving.
        var movingCentsPerHop: Double = 1.2
        /// A new lock says nothing until two hops running agree to within this many cents,
        /// or this long has passed. The first window after a pluck is mostly the pluck.
        var settleCents: Double = 3
        var settleMs: Double = 130
    }

    struct Measurement: Sendable, Equatable {
        /// The pitch of the string, in Hz.
        var frequency: Double
        /// How uncertain that is, in cents.
        var sigma: Double
        /// How many partials voted.
        var partials: Int
        /// How many of them stand plainly clear of the noise. A string has several, all in
        /// step; what has only one could be anything that rings.
        var plain: Int
        /// How far the clearest of them stands above the noise around it, in dB.
        var snr: Double
        /// How loud the loudest of them is, in dB. Only how it changes means anything.
        var level: Double
    }

    /// What is believed about the string: its pitch, and how sharp each partial runs of its
    /// exact multiple, all in cents and all estimated together.
    ///
    /// Together, because one measurement cannot say whether the pitch has moved or that
    /// partial was sharp to begin with. The covariance remembers which of the two is still
    /// open, so what the first partial has to say about the pitch also corrects what was
    /// concluded about the others. A Kalman filter, with the first entry the pitch.
    private struct Belief {
        var mean: [Double]
        var covariance: [[Double]]
        /// How far each partial strays from the rest from hop to hop, in cents squared.
        var roughness: [Double]

        init(partials: Int) {
            mean = [Double](repeating: 0, count: partials)
            covariance = (0..<partials).map { _ in [Double](repeating: 0, count: partials) }
            roughness = [Double](repeating: 4, count: partials)
            covariance[0][0] = 1000
            for i in 1..<partials {
                // Nearly exact multiples, less nearly the higher they are. On recorded
                // ukuleles the second sits up to 8 cents out and the sixth 20.
                let k = Double(i + 1), sigma = 3 + 0.45 * k * k
                covariance[i][i] = sigma * sigma
            }
        }

        func offset(_ k: Int) -> Double { k == 1 ? 0 : mean[k - 1] }

        /// The uncertainty of where partial `k` should be, pitch aside.
        func offsetVariance(_ k: Int) -> Double { k == 1 ? 0 : covariance[k - 1][k - 1] }

        /// Time passes: the pitch may have moved, the offsets hardly.
        mutating func predict(pitch: Double, offsets: Double) {
            covariance[0][0] += pitch
            for i in 1..<mean.count { covariance[i][i] += offsets }
        }

        /// Takes in one partial, measured at `cents` from its exact multiple.
        mutating func update(_ k: Int, cents: Double, variance: Double) {
            let n = mean.count, i = k - 1
            // The measurement is the pitch plus, above the first partial, its offset.
            let gain = (0..<n).map { covariance[$0][0] + (i > 0 ? covariance[$0][i] : 0) }
            let spread = gain[0] + (i > 0 ? gain[i] : 0) + variance
            let surprise = cents - mean[0] - offset(k)
            for a in 0..<n { mean[a] += gain[a] / spread * surprise }
            for a in 0..<n { for b in 0..<n { covariance[a][b] -= gain[a] * gain[b] / spread } }
        }
    }

    private struct Lock {
        var frequency: Double          // the string's pitch, Hz
        var startedAt: Double          // ms
        var lastSupported: Double      // ms
        var trend = 0.0                // signed, smoothed motion in cents per hop
        var settled = false
        /// How far the clearest partial has lately stood above the noise, in dB.
        var clarity: Double?
        var belief: Belief
    }

    /// One partial, measured on one hop.
    private struct Vote {
        var k: Int
        var cents: Double              // from its exact multiple of the expected pitch
        var snr: Double
        var power: Double
        var variance: Double           // of `cents`, from the noise and the line's shape
        var estimate = 0.0             // of the pitch, once its offset is taken out
        var weight = 0.0
    }

    let tuning: Tuning
    private var lock: Lock?
    private var dissent: (frequency: Double, count: Int)?
    private var window: [Double] = []
    private var windowLength = 0
    private var bandReal: [Double] = []
    private var bandImaginary: [Double] = []
    private var bandCount = 0
    private var bandStep = 0.0

    init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    func reset() {
        lock = nil
        dissent = nil
    }

    /// - Parameters:
    ///   - history: the most recent audio, newest last. As much as is available, up to the
    ///     analysis window; less is fine.
    ///   - coarse: the note the finder hears on this hop, or `nil`.
    ///   - range: the frequencies a string may have.
    func measure(
        history: ArraySlice<Float>,
        sampleRate: Double,
        coarse: Double?,
        range: ClosedRange<Double>,
        timeMs: Double
    ) -> Measurement? {
        heed(coarse, timeMs: timeMs)
        guard let center = lock?.frequency ?? coarse, range.contains(center) else { return nil }
        var current = lock ?? Lock(
            frequency: center, startedAt: timeMs, lastSupported: timeMs,
            belief: Belief(partials: tuning.maxPartial))
        lock = nil

        let faint = current.clarity.map {
            max(0, min(1, (tuning.clearSNR - $0) / (tuning.clearSNR - tuning.faintSNR)))
        } ?? 0
        // A new lock starts on the short window and grows into the long one, so nothing
        // from before the note began is measured as part of it.
        var seconds = tuning.windowSeconds + (tuning.faintWindowSeconds - tuning.windowSeconds) * faint
        seconds = min(seconds, tuning.shortWindowSeconds + (timeMs - current.startedAt) / 1000)
        if abs(current.trend) > tuning.movingCentsPerHop { seconds = tuning.shortWindowSeconds }
        let length = min(history.count, max(256, Int((seconds * sampleRate).rounded())))
        guard length >= 256 else { return nil }
        prepare(history: history, length: length)

        let span = current.settled
            ? tuning.followCents + (tuning.faintFollowCents - tuning.followCents) * faint
            : tuning.acquireCents
        var votes = listen(for: current, span: span, sampleRate: sampleRate, length: length)

        // Each partial is an estimate of the same pitch, worth as much as it is certain:
        // how noisy it is now, how rough it has been, how well its offset is known.
        for i in votes.indices {
            let k = votes[i].k
            votes[i].estimate = votes[i].cents - current.belief.offset(k)
            votes[i].weight = 1 / (votes[i].variance + current.belief.roughness[k - 1] + current.belief.offsetVariance(k))
        }
        var consensus = Self.combine(votes)
        while votes.count >= 3,
              let worst = votes.indices.max(by: { Self.strain(votes[$0], consensus) < Self.strain(votes[$1], consensus) }),
              Self.strain(votes[worst], consensus) > 9 {
            // Three standard deviations out: that was something else.
            votes.remove(at: worst)
            consensus = Self.combine(votes)
        }

        let clearest = votes.map(\.snr).max() ?? 0
        let believable = clearest >= tuning.aloneSNR || votes.count >= 2
        var belief = current.belief
        belief.predict(pitch: tuning.motionPerHop * tuning.motionPerHop, offsets: 0.002)
        for vote in votes {
            belief.update(vote.k, cents: vote.cents, variance: vote.variance + belief.roughness[vote.k - 1])
        }
        let sigma = belief.covariance[0][0].squareRoot()
        guard believable, sigma <= tuning.worstSigma else {
            // Nothing to be measured on this hop. The lock outlives it for as long as the
            // finder goes on hearing the note.
            if current.settled { lock = current }
            return nil
        }

        for vote in votes {
            let residual = vote.cents - belief.mean[0] - belief.offset(vote.k)
            belief.roughness[vote.k - 1] += 0.1 * (min(residual * residual, 400) - belief.roughness[vote.k - 1])
        }

        // The lock's frequency carries the pitch from hop to hop; the belief starts each
        // hop at zero from there.
        let fused = belief.mean[0]
        belief.mean[0] = 0
        current.belief = belief
        let frequency = center * pow(2, fused / 1200)
        guard range.contains(frequency) else { return nil }
        current.clarity = current.clarity.map { $0 + 0.2 * (clearest - $0) } ?? clearest
        let started = current.startedAt == timeMs
        current.trend = started ? 0 : current.trend + 0.3 * (fused - current.trend)
        current.frequency = frequency
        if !current.settled, !started {
            current.settled = abs(fused) <= tuning.settleCents || timeMs - current.startedAt >= tuning.settleMs
        }
        lock = current
        guard current.settled else { return nil }
        return Measurement(frequency: frequency, sigma: sigma, partials: votes.count,
                           plain: votes.filter { $0.snr >= tuning.plainSNR }.count, snr: clearest,
                           level: 10 * log10(max(votes.map(\.power).max() ?? 0, 1e-300)))
    }

    /// Takes in what the finder has to say about the lock: that it is right, that the
    /// note is a different one, or nothing for too long.
    private func heed(_ coarse: Double?, timeMs: Double) {
        guard let current = lock else { return }
        if let coarse {
            let apart = abs(cents(coarse, current.frequency))
            if apart <= tuning.agreementCents {
                lock?.lastSupported = timeMs
                dissent = nil
                return
            }
            // Still about the same note, so the lock is not without support meanwhile.
            if apart <= 60 { lock?.lastSupported = timeMs }
            if let d = dissent, abs(cents(coarse, d.frequency)) <= (apart <= 60 ? tuning.agreementCents : 60) {
                dissent = (coarse, d.count + 1)
            } else {
                dissent = (coarse, 1)
            }
            if dissent!.count >= (apart <= 60 ? tuning.displacedHops : tuning.disagreementHops) {
                lock = nil
                dissent = nil
                return
            }
        }
        if timeMs - current.lastSupported > tuning.unsupportedMs { lock = nil }
    }

    /// Measures every partial that can be, each in its own narrow band.
    private func listen(for current: Lock, span: Double, sampleRate: Double, length: Int) -> [Vote] {
        let duration = Double(length) / sampleRate, binHz = 1 / duration
        let center = current.frequency
        let highest = min(tuning.maxPartial, Int(min(5000, sampleRate * 0.45) / center))
        var votes: [Vote] = []
        guard highest >= 1 else { return votes }
        for k in 1...highest {
            let offset = current.belief.offset(k)
            let expected = center * Double(k) * pow(2, offset / 1200)
            let spanHz = expected * (pow(2, span / 1200) - 1)
            mixDown(to: expected, reach: spanHz + 6.5 * binHz, sampleRate: sampleRate)

            let p = peak(spanHz: spanHz, binHz: binHz)
            // A maximum at the edge of the search is the skirt of something else.
            guard abs(p.offsetHz) < spanHz * 0.97 else { continue }
            let floor = noiseFloor(around: p.offsetHz, fundamental: center, binHz: binHz)
            let ratio = max(p.power, 1e-300) / max(floor, 1e-300)
            let snr = 10 * log10(ratio)
            guard snr >= tuning.presentSNR else { continue }
            // A steady tone through this window has one shape: a bin either side of the
            // peak it is down to a quarter. Anything else is not a steady tone. Noise
            // bends that shape, by as much as the partial is faint.
            let shape = (power(offsetHz: p.offsetHz - binHz) + power(offsetHz: p.offsetHz + binHz)) / (2 * p.power)
            let bend = 1 / ratio.squareRoot()
            guard shape > 0.08 - bend, shape < (current.settled ? 0.6 : 0.9) + bend else { continue }
            // What noise alone does to a peak this far above it, over a window this long.
            let sigmaNoise = 1731.0 * 0.8 / (duration * ratio.squareRoot()) / expected
            let sigmaShape = 50.0 * max(0, abs(shape - 0.25) - 0.5 * bend)
            votes.append(Vote(
                k: k,
                cents: 1200 * log2((expected + p.offsetHz) / expected) + offset,
                snr: snr,
                power: p.power / (Double(length) * Double(length)),
                variance: sigmaNoise * sigmaNoise + sigmaShape * sigmaShape))
        }
        return votes
    }

    private static func combine(_ votes: [Vote]) -> Double {
        let total = votes.reduce(0) { $0 + $1.weight }
        return total > 0 ? votes.reduce(0) { $0 + $1.estimate * $1.weight } / total : 0
    }

    /// How far a vote sits from the consensus, in its own standard deviations, squared.
    private static func strain(_ vote: Vote, _ mean: Double) -> Double {
        (vote.estimate - mean) * (vote.estimate - mean) * vote.weight
    }

    // MARK: - Spectrum, evaluated only where it is needed

    private func cents(_ a: Double, _ b: Double) -> Double { 1200 * log2(a / b) }

    /// Copies the newest `length` samples, mean removed and Hann-windowed.
    private func prepare(history: ArraySlice<Float>, length: Int) {
        if window.count < length { window = [Double](repeating: 0, count: length) }
        windowLength = length
        let start = history.endIndex - length
        var mean = 0.0
        for i in 0..<length { mean += Double(history[start + i]) }
        mean /= Double(length)
        let scale = 2.0 * Double.pi / Double(length - 1)
        for i in 0..<length {
            window[i] = (Double(history[start + i]) - mean) * (0.5 - 0.5 * cos(scale * Double(i)))
        }
    }

    /// Shifts the windowed signal down so that `frequency` sits at zero, and sums it in
    /// blocks. Everything within `reach` Hz of that frequency survives intact, at a
    /// fraction of the length — so the many looks at the spectrum that one partial needs
    /// each cost a hundred-odd samples instead of several thousand.
    private func mixDown(to frequency: Double, reach: Double, sampleRate: Double) {
        let block = max(1, min(64, Int(0.25 * sampleRate / max(reach, 1))))
        let count = windowLength / block
        if bandReal.count < count {
            bandReal = [Double](repeating: 0, count: count)
            bandImaginary = [Double](repeating: 0, count: count)
        }
        bandCount = count
        bandStep = Double(block) / sampleRate
        let omega = 2.0 * Double.pi * frequency / sampleRate
        let stepCos = cos(omega), stepSin = sin(omega)
        window.withUnsafeBufferPointer { samples in
            for m in 0..<count {
                let start = m * block
                // Exact at the start of every block, so the rotation cannot drift.
                var c = cos(omega * Double(start)), s = -sin(omega * Double(start))
                var re = 0.0, im = 0.0
                for i in start..<(start + block) {
                    let x = samples[i]
                    re += x * c
                    im += x * s
                    let next = c * stepCos + s * stepSin
                    s = s * stepCos - c * stepSin
                    c = next
                }
                bandReal[m] = re
                bandImaginary[m] = im
            }
        }
    }

    /// Power of the signal at `offsetHz` from the frequency last mixed down to.
    private func power(offsetHz: Double) -> Double {
        let omega = 2.0 * Double.pi * offsetHz * bandStep
        let stepCos = cos(omega), stepSin = sin(omega)
        var c = 1.0, s = 0.0
        var re = 0.0, im = 0.0
        for m in 0..<bandCount {
            // (a + jb)(c - js)
            re += bandReal[m] * c + bandImaginary[m] * s
            im += bandImaginary[m] * c - bandReal[m] * s
            let next = c * stepCos - s * stepSin
            s = s * stepCos + c * stepSin
            c = next
        }
        return re * re + im * im
    }

    /// Where, within `spanHz` of the frequency mixed down to, the spectrum peaks.
    private func peak(spanHz: Double, binHz: Double) -> (offsetHz: Double, power: Double) {
        // A grid fine enough that the main lobe cannot fall between two points.
        let steps = max(5, min(25, Int((2 * spanHz / binHz).rounded(.up)))) | 1
        var best = 0
        var bestPower = -1.0
        for i in 0..<steps {
            let p = power(offsetHz: -spanHz + 2 * spanHz * Double(i) / Double(steps - 1))
            if p > bestPower { bestPower = p; best = i }
        }
        var low = -spanHz + 2 * spanHz * Double(max(0, best - 1)) / Double(steps - 1)
        var high = -spanHz + 2 * spanHz * Double(min(steps - 1, best + 1)) / Double(steps - 1)

        let golden = 0.6180339887498949
        var a = high - golden * (high - low), b = low + golden * (high - low)
        var pa = power(offsetHz: a), pb = power(offsetHz: b)
        let tolerance = binHz * 0.0005
        while high - low > tolerance {
            if pa > pb {
                high = b; b = a; pb = pa
                a = high - golden * (high - low); pa = power(offsetHz: a)
            } else {
                low = a; a = b; pa = pb
                b = low + golden * (high - low); pb = power(offsetHz: b)
            }
        }
        return ((low + high) / 2, max(pa, pb, bestPower))
    }

    /// The level just either side of a partial, clear of its own main lobe and of its
    /// neighbours. Measured locally because noise is not flat: a floor taken from across
    /// the spectrum flatters the low partials, which sit where the rumble is.
    private func noiseFloor(around offsetHz: Double, fundamental: Double, binHz: Double) -> Double {
        let near = min(3.5 * binHz, 0.33 * fundamental)
        let far = min(5.5 * binHz, 0.45 * fundamental)
        var probes = [
            power(offsetHz: offsetHz - far),
            power(offsetHz: offsetHz - near),
            power(offsetHz: offsetHz + near),
            power(offsetHz: offsetHz + far),
        ]
        probes.sort()
        return (probes[1] + probes[2]) / 2
    }
}
