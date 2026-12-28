import Foundation

/// Pure presentation helper for tuning guidance, hold timeouts, and visual fading.
enum TunerPresentation: Sendable {
    /// Visual hold duration before an inactive reading expires from the display (1000 ms).
    static let displayHoldDuration: TimeInterval = 1.0

    /// Minimum needle/readout opacity at the end of the display hold window.
    static let minHoldOpacity: Double = 0.4

    /// Opacity used for a Reading backed by Sustained rather than Measured evidence.
    ///
    /// Sustained evidence extends a Note's life into the decay, but its cents error
    /// is larger than YIN's, so the value is shown de-emphasised and is never turned
    /// into tuning advice.
    static let sustainedOpacity: Double = 0.55

    /// Returns human-readable guidance text for the current reading and feedback state.
    ///
    /// Readings backed by Measured evidence display directional tuning advice
    /// ("In tune", "Hold the note…", "Tune up", "Tune down"). Held readings prompt for a new pluck,
    /// and Sustained readings decline to give advice at all, since
    /// their cents error is not precise enough to act on.
    ///
    /// A chromatic Reading is given no tuning advice either, for a different reason:
    /// there is no **String** for "turn the peg" to be about. It falls back to what the
    /// signal itself is saying, so the guidance stays a report of the sound rather than
    /// becoming an instruction the mode cannot justify.
    static func guidanceText(for reading: TunerReading?, feedback: SignalFeedbackState) -> String {
        guard let reading else { return feedback.advisoryMessage }
        if reading.freshness == .held {
            return "Last reading — pluck again"
        }
        if reading.evidence == .sustained {
            return "Still ringing — hold to check"
        }
        guard case .target(_, let inTune) = reading.aim else {
            return feedback.advisoryMessage
        }
        if inTune {
            return "In tune"
        } else if abs(reading.displayCents) <= 5.0 {
            return "Hold the note…"
        } else if reading.displayCents < 0 {
            return "Tune up"
        } else {
            return "Tune down"
        }
    }

    enum DialColor: Equatable, Sendable {
        case label, secondary, tertiary, inTune, inTuneDim, offPitch, tick
    }

    struct DialTick: Equatable, Sendable {
        let cents: Int
        let angle: Double
        let length: Double
        let color: DialColor
    }

    struct Dial: Sendable {
        let noteName: String
        let octave: String
        let stateColor: DialColor
        let noteColor: DialColor
        let guidanceColor: DialColor
        let guidance: String
        let icon: String?
        let centsText: String
        let hzText: String
        let ticks: [DialTick]
        let needleAngle: Double
        let needleVisible: Bool
        let opacity: Double

        var accessibilityValue: String {
            "\(noteName)\(octave), \(centsText), \(guidance)"
        }
    }

    static func dial(
        reading: TunerReading?, lastTone: ToneMemory?, feedback: SignalFeedbackState,
        precision: Bool, selectedTarget: StringTarget?, mode: TunerMode,
        holdFade: Double, readoutCents: Double?
    ) -> Dial {
        let tolerance = precision ? 2.0 : 5.0
        let aimed = mode != .chromatic
        let near = reading.map { abs($0.displayCents) <= tolerance } ?? false
        let confirmed = reading?.inTune == true && reading?.freshness == .fresh
            && reading?.evidence == .measured
        let state: DialColor = reading?.aim.target != nil ? (near ? .inTune : .offPitch) : .label
        // A held reading fades from where it was. It is always backed by Sustained
        // evidence too, and dropping it to that opacity at once made the dial blink.
        let opacity = reading?.freshness == .held ? holdFade
            : reading?.evidence == .sustained ? sustainedOpacity : 1
        let note = PitchMath.splitNoteName(reading?.note ?? lastTone?.note ?? selectedTarget?.note ?? "–")
        var guidance = "Play one string and let it ring"
        var icon: String?
        var guideColor: DialColor = .secondary
        var centsText = " "
        var hzText = frequencyLine(for: reading, selectedTarget: selectedTarget, mode: mode)
        if let reading {
            let cents = readoutCents ?? reading.displayCents
            let sign = cents > 0 ? "+" : cents < 0 ? "−" : ""
            centsText = sign + String(format: precision ? "%.1f" : "%.0f", abs(cents)) + " cents"
            guideColor = .label
            if reading.freshness == .held || reading.evidence == .sustained {
                guidance = guidanceText(for: reading, feedback: feedback)
            } else if reading.aim.target == nil {
                guidance = near ? "On pitch" : reading.displayCents < 0 ? "Flat" : "Sharp"
            } else if confirmed {
                guidance = "In tune"
                icon = "checkmark"
                guideColor = .inTune
            } else if near {
                guidance = "Hold it…"
                guideColor = .inTune
            } else {
                guidance = reading.displayCents < 0 ? "Tune up" : "Tune down"
                icon = reading.displayCents < 0 ? "arrow.up" : "arrow.down"
            }
        } else if let lastTone {
            switch lastTone.source {
            case .reference: centsText = "Reference tone"
            case .target: centsText = "Target tone"
            case .detected: centsText = "Last note"
            }
            hzText = "\(lastTone.note) · \(formatHz(lastTone.frequency)) · \(hzText)"
        }
        let ticks = (precision ? Array(stride(from: -20, through: 20, by: 2)) : standardTicks).map { cents in
            DialTick(cents: cents, angle: dialAngle(cents: Double(cents), precision: precision),
                     length: cents == 0 ? 24 : (precision ? [10, 20] : [20, 50, 100, 200]).contains(abs(cents)) ? 18 : 12,
                     color: aimed && abs(Double(cents)) <= tolerance
                        ? (confirmed ? .inTune : .inTuneDim) : .tick)
        }
        return Dial(noteName: note.name, octave: note.octave, stateColor: state,
                    noteColor: reading == nil ? .tertiary : state, guidanceColor: guideColor,
                    guidance: guidance, icon: icon, centsText: centsText, hzText: hzText,
                    ticks: ticks, needleAngle: dialAngle(cents: reading?.displayCents ?? 0, precision: precision),
                    needleVisible: reading != nil, opacity: opacity)
    }

    private static let standardTicks: [Int] = {
        let sharp = [5, 10, 15, 20, 30, 40, 50, 100, 150, 200]
        return sharp.reversed().map { -$0 } + [0] + sharp
    }()

    /// Where on the dial a deviation sits, in degrees from upright.
    ///
    /// The standard dial reaches two semitones, so that a slack **String** moves the needle from
    /// the first turn of the peg instead of leaving it against the stop, and it is drawn finest
    /// around the middle, where the player finishes. Even there a cent is under three points: a
    /// string is never stiller than a cent or so, and a dial that magnifies that looks nervous.
    /// The fine dial is even, for whoever asks for it.
    static func dialAngle(cents: Double, precision: Bool) -> Double {
        if precision { return max(-20, min(20, cents)) * 3.9 }
        let clamped = max(-200, min(200, cents))
        return 78 * asinh(clamped / 40) / asinh(5)
    }

    /// Names the Reading's actual aim, never a previously selected String. Without
    /// a Reading, describes the selected Target or what the current mode listens for.
    static func frequencyLine(
        for reading: TunerReading?,
        selectedTarget: StringTarget?,
        mode: TunerMode
    ) -> String {
        if let reading {
            switch reading.aim {
            case .target(let target, _):
                return "Heard \(formatHz(reading.frequency)) · Target \(formatHz(target.frequency))"
            case .note(let note):
                return "Heard \(formatHz(reading.frequency)) · Equal temperament \(formatHz(note.frequency))"
            }
        }
        if mode == .chromatic { return "Names the nearest note" }
        if let selectedTarget { return "Target \(formatHz(selectedTarget.frequency))" }
        return "Listening for any open string"
    }

    private static func formatHz(_ frequency: Double) -> String {
        String(format: "%.1f", frequency) + " Hz"
    }

    /// Computes needle/readout opacity: full until the reading becomes a held one, then
    /// fading to 0.4 by the end of the display hold, so the fade never starts with a step.
    /// Clamped to [minHoldOpacity, 1.0]. Fresh readings always return 1.0.
    static func holdOpacity(for reading: TunerReading?, now: TimeInterval) -> Double {
        guard let reading else { return 1.0 }
        guard reading.freshness == .held else { return 1.0 }
        let elapsed = max(0.0, now - reading.lastFreshAt)
        let start = ReadingEngine.heldAfter
        let progress = min(1.0, max(0.0, elapsed - start) / (displayHoldDuration - start))
        let opacity = 1.0 - (1.0 - minHoldOpacity) * progress
        return max(minHoldOpacity, min(1.0, opacity))
    }
}
