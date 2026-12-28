// StrumKit/Algorithm/ReadingTracker.swift
import Foundation

/// Follows a measured pitch against the **Targets**: which one it belongs to, where the
/// needle should be, and whether the **String** is in tune.
///
/// The measurements that arrive here are already precise — the partial lock sees to that —
/// so this does not have to invent stability. It has three jobs.
///
/// *Which Target.* The nearest one, held with hysteresis so a string between two Targets
/// does not flicker, and changed only when a different one has been heard twice running.
///
/// *Where the needle is.* A three-hop median removes the odd wild hop, and what is left is
/// smoothed by a filter whose cutoff rises with how fast the pitch is moving: slow and
/// heavy while the string is still, so the needle rests; quick while the peg is being
/// turned, so it keeps up. That one rule replaces a set of special cases for small steps,
/// large steps, decays and re-plucks. A string at rest still wavers by a cent or two, and
/// the needle, once settled, all but ignores that.
///
/// *In tune.* A moment of continuous measurement within tolerance, as the glossary defines
/// it, and a longer one for the **String** to be done with. Once given, the verdict is kept until the needle has clearly left, so it does not
/// flash on and off at the edge.
final class ReadingTracker {
    struct Tuning: Sendable, Equatable {
        /// Cutoff of the needle's smoothing while the pitch is still, in Hz.
        var restCutoff: Double = 1.1
        /// How much the cutoff rises per cent-per-second of motion.
        var speedGain: Double = 0.085
        /// Cutoff of the smoothing applied to the speed estimate itself, in Hz.
        var speedCutoff: Double = 1.5
        /// Apparent motion slower than this, in cents per second, is taken for
        /// measurement noise and does not quicken the needle.
        var restSpeed: Double = 12
        /// A pitch this close to where the needle rests, in cents, barely stirs it: the
        /// cutoff falls with the square of the distance, down to `calmFloor` of what it was.
        /// A string's pitch breathes by a cent or two as it rings, and there is nothing the
        /// player can do about that; every bit of it that reaches the dial is only motion.
        var calmCents: Double = 2
        var calmFloor: Double = 0.1
        /// That starts only once the needle has caught up and been this long at rest (ms), so
        /// that the last cent of a turn arrives like the rest of it.
        var calmAfterMs: Double = 400
        /// Extra cutoff right after a **String** is picked up, so the needle arrives
        /// instead of creeping in, and how quickly that extra fades (ms).
        var arrivalCutoff: Double = 7.0
        var arrivalFadeMs: Double = 110
        /// A measurement this uncertain, in cents, moves the needle half as readily as a
        /// certain one; a worse one, less still.
        var halfTrustSigma: Double = 2.5
        /// After a gap, a reading that disagrees with where the needle was left by more than
        /// three times its own uncertainty has to go on doing so for this long to be
        /// believed. A note's last gasps come and go, and each comes back somewhere else.
        /// A fresh pluck is certain, and does not wait.
        var returnMs: Double = 220
        var certainSigma: Double = 1.5
        /// Tolerance for **In tune**, the margin for leaving it, how long it takes, and how long
        /// before the **String** counts as finished. The verdict is quick because the player is
        /// waiting for it; finishing is not, because a peg passing through is not done.
        var toleranceCents: Double = 5
        var releaseCents: Double = 6.5
        var confirmationMs: Double = 150
        var completionMs: Double = 400
        /// How far a single measurement may stray, as a multiple of the tolerance,
        /// without restarting a confirmation while the needle itself stays inside. A real
        /// string's pitch beats by a few cents; the needle averages that, and the
        /// verdict is about where the string is, not about each hop.
        var strayFactor: Double = 1.6
        /// A gap in measurement longer than this breaks an unfinished confirmation.
        var continuityMs: Double = 70
        /// With nothing measured for this long the smoothing starts afresh, and for this
        /// long the **String** itself is forgotten.
        var historyMs: Double = 300
        var identityMs: Double = 1000
        /// A pitch further than this from every **Target** belongs to none of them. A new string
        /// starts most of an octave slack, and the player needs to see it coming up.
        var rejectionCents: Double = 900
        /// Further than this it is a **String** only if it holds still for `loneMs`.
        var farCents: Double = 250
        var hysteresisCents: Double = 25
        /// What it takes to put a **String** on the screen. Every hop that hears it earns
        /// credit, a full point when the measurement is certain to `trustedSigma` cents and
        /// less in proportion when it is not: a pluck is up in two hops, and something
        /// half-heard has to keep it up for several times as long. A string's partials agree
        /// with one another, which makes it certain; a voice's or a knock's do not.
        var arrivalCredit: Double = 2
        var trustedSigma: Double = 2.5
        /// A pitch that moves further than this between two hops, in cents, is not a string
        /// coming to rest but something gliding, and starts from nothing.
        var glideCents: Double = 7
        /// While a **String** is first being picked up, its pitch has to stay within this of where
        /// it was first heard, for this long (ms). A voice slides through a note; a string is on
        /// it. Only from silence: a **String** already on screen is not asked again.
        var anchorCents: Double = 5
        var anchorMs: Double = 85
        /// Something fading faster than this, in dB per second, was knocked, not plucked, and is
        /// neither shown nor confirmed. A string loses 5 to 40; a tapped table or a mug, 100.
        /// Judged over `fadeMs`.
        var knockFade: Double = 60
        var fadeMs: Double = 170
        /// With this many partials plainly there, nothing is a knock.
        var stringPartials: Int = 3
        /// Once taken for a knock it stays one until it fades no faster than this, so that it
        /// does not come and go. A new pluck, which gets louder, ends it at once.
        var stringFade: Double = 35
        /// A single tone, with no second partial to vouch for it, might be anything that rings: it
        /// has to hold still this long (ms), and fade no faster than `loneFade`, to be shown.
        var loneMs: Double = 230
        var loneFade: Double = 45
        /// But only when it stands this far out of the noise (dB). Below that a string's other
        /// partials are not missing, they are buried.
        var loneSNR: Double = 30
        /// A note turned down as a knock this soon after it appeared (ms) should not have been
        /// shown, and is taken back rather than held.
        var retractMs: Double = 400
        /// When a string has faded this far from its loudest (dB, where it starts and where it is
        /// complete) and only one partial is left, that partial's own wandering is all there is to
        /// see. The needle then moves by `tailFloor` of what it would. Late on purpose: any earlier
        /// and it is slow to follow a peg turned while the note is still ringing.
        var tailFrom: Double = 32
        var tailTo: Double = 42
        var tailFloor: Double = 0.12
        /// Moving from one **Target** to another takes at least this long.
        var switchMs: Double = 60
    }

    let tuning: Tuning
    /// How far apart measurements arrive, in ms. At a low sample rate that alone can be
    /// longer than `continuityMs`, and a gap is only a gap if one was missed.
    var hopMs: Double = 21
    private var continuityMs: Double { max(tuning.continuityMs, 2.2 * hopMs) }

    var targets: [Target] = []
    /// Follow whichever **Target** is nearest, or stay on `selected`.
    var auto = true
    var selected = 0

    private(set) var current: Int?
    private var pending: (index: Int, credit: Double, since: Double, cents: Double, anchor: Double)?
    private var levels: [(time: Double, level: Double)] = []
    private var knocked = false
    /// The loudest the **String** has been since it was last plucked, in dB.
    private var loudest = -Double.infinity
    /// Set when what was just shown turned out not to be a string.
    private(set) var retracted = false
    private var recent: [Double] = []
    private var smoothed: Double?
    private var speed = 0.0
    private var previousMedian: Double?
    private var lastMeasured = -Double.infinity
    /// When anything last arrived, believed or not.
    private var lastHeard = -Double.infinity
    private var acquiredAt = -Double.infinity
    /// When the **String** on screen was put there.
    private var shownAt = -Double.infinity
    /// When the needle was last behind the string by more than the string's own wavering.
    private var movedAt = -Double.infinity
    private var withinSince: Double?
    private var confirmed = false
    /// Whether the **String** has been in tune for long enough to be finished with.
    private(set) var completed = false
    /// Where the needle was left, and since when something has been disagreeing with it.
    private var left: Double?
    private var disagreeingSince: Double?

    init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    func reset() {
        current = nil
        pending = nil
        left = nil
        levels = []
        knocked = false
        loudest = -.infinity
        shownAt = -.infinity
        forgetMotion()
        lastMeasured = -.infinity
    }

    private func forgetMotion() {
        recent = []
        smoothed = nil
        speed = 0
        previousMedian = nil
        withinSince = nil
        confirmed = false
        disagreeingSince = nil
    }

    /// - Parameters:
    ///   - frequency: the measured pitch on this hop, or `nil` when nothing was measured.
    ///   - sigma: how uncertain it is, in cents.
    ///   - level: how loud the string itself is, in dB, or `nil` if that is not known.
    ///   - plain: how many of its partials are plainly there.
    ///   - snr: how far the clearest stands above the noise, in dB.
    ///   - time: stream time in milliseconds.
    func push(frequency: Double?, sigma: Double = 0, level: Double? = nil, plain: Int = 2, snr: Double = 0, rms: Double = 0, time: Double) -> FaithfulReading? {
        retracted = false
        completed = false
        if time - lastMeasured > tuning.identityMs {
            current = nil
            left = nil
        }
        if time - lastMeasured > max(tuning.historyMs, continuityMs), smoothed != nil {
            // Once, on entering the gap: whatever has been disagreeing since goes on counting.
            forgetMotion()
        }

        guard let frequency, frequency > 0, !targets.isEmpty else {
            pending = nil
            if time - lastHeard > continuityMs { disagreeingSince = nil }
            // A dropout may hold a verdict already given; it cannot finish one.
            if !confirmed { withinSince = nil }
            return nil
        }

        lastHeard = time
        let lone = plain < 2 && snr >= tuning.loneSNR
        let fading = isKnock(level, lone: lone && current == nil, time: time)
        // Several partials in step are a string however fast it dies, and one that has been on
        // screen for a while has already shown what it is.
        if fading, plain < tuning.stringPartials, current == nil || time - shownAt <= tuning.retractMs {
            pending = nil
            confirmed = false
            withinSince = nil
            if current != nil, lone, time - shownAt <= tuning.retractMs {
                retracted = true
                current = nil
                left = nil
                forgetMotion()
            }
            return nil
        }

        // Which Target.
        var index = min(max(selected, 0), targets.count - 1)
        var far = false
        if auto {
            var nearest = 0
            var distance = Double.infinity
            for (i, target) in targets.enumerated() {
                let d = abs(centsBetween(frequency: frequency, reference: target.frequency))
                if d < distance { distance = d; nearest = i }
            }
            guard distance <= tuning.rejectionCents else {
                pending = nil
                if !confirmed { withinSince = nil }
                return nil
            }
            index = nearest
            far = distance > tuning.farCents
            if let current, index != current {
                let held = abs(centsBetween(frequency: frequency, reference: targets[current].frequency))
                if held < distance + tuning.hysteresisCents { index = current }
            }
        }

        if index != current {
            let certainty = tuning.trustedSigma / max(sigma, tuning.trustedSigma)
            let cents = centsBetween(frequency: frequency, reference: targets[index].frequency)
            if let p = pending, p.index == index, abs(cents - p.cents) <= tuning.glideCents {
                pending = (index, p.credit + certainty * certainty, p.since, cents, p.anchor)
                if current == nil, abs(cents - p.anchor) > tuning.anchorCents {
                    pending = (index, certainty * certainty, time, cents, cents)
                }
            } else {
                pending = (index, certainty * certainty, time, cents, cents)
            }
            let ready = pending!.credit >= tuning.arrivalCredit
                && time - pending!.since >= (current == nil ? (lone || far ? tuning.loneMs : tuning.anchorMs) - hopMs : tuning.switchMs)
            guard ready else { return nil }
            if current == nil { shownAt = time }
            current = index
            pending = nil
            left = nil
            forgetMotion()
        } else {
            pending = nil
        }

        let heard = centsBetween(frequency: frequency, reference: targets[index].frequency)
        if let left, sigma > tuning.certainSigma, abs(heard - left) > 3 * sigma,
           disagreeingSince != nil || time - lastMeasured > continuityMs {
            if disagreeingSince == nil { disagreeingSince = time }
            if time - disagreeingSince! < tuning.returnMs { return nil }
            forgetMotion()
        }
        disagreeingSince = nil

        var tail = 0.0
        if let level {
            loudest = max(loudest, level)
            if plain < 2 { tail = max(0, min(1, (loudest - level - tuning.tailFrom) / (tuning.tailTo - tuning.tailFrom))) }
        }

        let elapsed = lastMeasured.isFinite ? max(1.0, min(continuityMs, time - lastMeasured)) : 21.0
        let gap = time - lastMeasured
        lastMeasured = time

        recent.append(heard)
        if recent.count > 3 { recent.removeFirst() }
        let median = recent.sorted()[recent.count / 2]

        // Where the needle is.
        let value: Double
        if let previous = smoothed {
            let dt = elapsed / 1000
            let rawSpeed = (median - (previousMedian ?? median)) / dt
            speed += Self.gain(cutoff: tuning.speedCutoff, dt: dt) * (rawSpeed - speed)
            var cutoff = tuning.restCutoff + tuning.speedGain * max(0, abs(speed) - tuning.restSpeed)
            let away = abs(median - previous) / tuning.calmCents
            if away > 1 { movedAt = time }
            let calm = min(1, max(0, (time - movedAt) / tuning.calmAfterMs - 1))
            cutoff *= 1 - calm * (1 - min(1, max(tuning.calmFloor, away * away)))
            let doubt = sigma / tuning.halfTrustSigma
            cutoff /= 1 + doubt * doubt
            cutoff *= 1 - tail * (1 - tuning.tailFloor)
            cutoff += tuning.arrivalCutoff * exp(-(time - acquiredAt) / tuning.arrivalFadeMs)
            value = previous + Self.gain(cutoff: cutoff, dt: dt) * (median - previous)
        } else {
            acquiredAt = time
            movedAt = time
            speed = 0
            value = median
        }
        smoothed = value
        left = value
        previousMedian = median

        // In tune.
        if confirmed {
            if abs(value) > tuning.releaseCents || abs(median) > tuning.releaseCents * 1.5 {
                confirmed = false
                withinSince = nil
            }
        } else if abs(median) <= tuning.toleranceCents * tuning.strayFactor && abs(value) <= tuning.toleranceCents {
            if withinSince == nil || gap > continuityMs { withinSince = time }
            if time - withinSince! >= tuning.confirmationMs { confirmed = true }
        } else {
            withinSince = nil
        }

        if confirmed, let withinSince { completed = time - withinSince >= tuning.completionMs }

        let target = targets[index]
        return FaithfulReading(
            frequency: target.frequency * pow(2.0, value / 1200.0),
            cents: value,
            index: index,
            note: target.note,
            inTune: confirmed,
            rms: rms,
            stringNumber: target.stringNumber ?? (targets.count - index)
        )
    }

    /// Whether what is sounding is dying away faster than a string does.
    private func isKnock(_ level: Double?, lone: Bool, time: Double) -> Bool {
        guard let level else { return false }
        levels.removeAll { time - $0.time > tuning.fadeMs }
        if let quietest = levels.map(\.level).min(), level > quietest + 6 {
            // Something was struck just now. What faded before it says nothing about it.
            levels = []
            knocked = false
            loudest = level
        }
        if levels.isEmpty { knocked = false }
        levels.append((time, level))
        guard levels.count >= 4, time - levels[0].time >= tuning.fadeMs * 0.6 else { return knocked }
        // The slope of a line through them: one uneven hop does not decide it.
        let n = Double(levels.count)
        let t = levels.reduce(0) { $0 + $1.time } / n, l = levels.reduce(0) { $0 + $1.level } / n
        var across = 0.0, along = 0.0
        for p in levels { across += (p.time - t) * (p.level - l); along += (p.time - t) * (p.time - t) }
        let slope = along > 0 ? across / along * 1000 : 0
        knocked = slope < -(knocked ? tuning.stringFade : lone ? tuning.loneFade : tuning.knockFade)
        return knocked
    }

    /// The share of the remaining distance a one-pole low-pass covers in `dt` seconds.
    private static func gain(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 - exp(-dt / tau)
    }
}
