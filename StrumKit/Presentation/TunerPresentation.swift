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
        holdFade: Double, readoutCents: Double?,
        tuned: Set<StringTarget> = [], allTuned: Bool = false,
        playingTone: StringTarget? = nil, status: EngineStatus = .listening
    ) -> Dial {
        // The tuner does not listen while it plays, so nothing else can be true at once.
        let reading = playingTone == nil ? reading : nil
        let tolerance = tolerance(precision: precision)
        let aimed = mode != .chromatic
        let near = reading.map { isNear($0, precision: precision) } ?? false
        let elsewhere = mode == .guided && !allTuned
            && isElsewhere(reading, near: near, selectedTarget: selectedTarget, tuned: tuned)
        // The fine zone is stricter than the verdict, and a dial must not contradict itself.
        let confirmed = reading?.inTune == true && reading?.freshness == .fresh
            && reading?.evidence == .measured && (near || !precision) && !elsewhere
        let state: DialColor = reading?.aim.target == nil || elsewhere ? .label
            : near || confirmed ? .inTune : .offPitch
        // Naming a String to lock onto is not hearing it: nothing to remember once unlocked.
        let lastTone = lastTone?.source == .target ? nil : lastTone
        // A held reading fades from where it was. It is always backed by Sustained
        // evidence too, and dropping it to that opacity at once made the dial blink.
        let opacity = reading?.freshness == .held ? holdFade
            : reading?.evidence == .sustained ? sustainedOpacity : 1
        let note = PitchMath.splitNoteName(playingTone?.note ?? reading?.note
            ?? selectedTarget?.note ?? lastTone?.note ?? "–")
        var guidance = selectedTarget.map { "Play string \($0.number)" } ?? "Play one string and let it ring"
        var icon: String?
        var guideColor: DialColor = .secondary
        var centsText = " "
        var hzText = frequencyLine(for: reading, selectedTarget: selectedTarget, mode: mode)
        if let playingTone {
            guidance = "Listen, then match it"
            centsText = "Reference tone"
            hzText = formatHz(playingTone.frequency)
        } else if status == .requesting {
            guidance = "Waiting for the microphone"
            hzText = "StrumKit listens to your strings to tune them"
        } else if let reading, let selectedTarget, elsewhere {
            // Either the wrong String, or the right one a long way off. Cents from some
            // other String would be advice about the wrong peg.
            guideColor = .label
            guidance = "Aim for \(selectedTarget.note)"
            centsText = "Heard \(reading.note)"
            hzText = "Heard \(formatHz(reading.frequency)) · Target \(formatHz(selectedTarget.frequency))"
        } else if let reading {
            centsText = centsLabel(readoutCents ?? reading.displayCents, precision: precision)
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
        } else if allTuned {
            guidance = "All strings tuned"
            icon = "checkmark"
            guideColor = .inTune
            hzText = "Tap a string to check it again"
        } else if selectedTarget == nil, let lastTone {
            centsText = lastTone.source == .detected ? "Last note" : "Reference tone"
            hzText = formatHz(lastTone.frequency)
        }
        let ticks = (precision ? Array(stride(from: -20, through: 20, by: 2)) : standardTicks).map { cents in
            DialTick(cents: cents, angle: dialAngle(cents: Double(cents), precision: precision),
                     length: cents == 0 ? 24 : (precision ? [10, 20] : [20, 50, 100, 200]).contains(abs(cents)) ? 18 : 12,
                     color: aimed && abs(Double(cents)) <= tolerance
                        ? (confirmed ? .inTune : .inTuneDim) : .tick)
        }
        return Dial(noteName: note.name, octave: note.octave, stateColor: state,
                    noteColor: playingTone != nil ? .label : reading == nil ? .tertiary : state, guidanceColor: guideColor,
                    guidance: guidance, icon: icon, centsText: centsText, hzText: hzText,
                    ticks: ticks, needleAngle: dialAngle(cents: reading?.displayCents ?? 0, precision: precision),
                    needleVisible: reading != nil && !elsewhere, opacity: opacity)
    }

    static func tolerance(precision: Bool) -> Double { precision ? 2 : 5 }

    static func isNear(_ reading: TunerReading, precision: Bool) -> Bool {
        abs(reading.displayCents) <= tolerance(precision: precision)
    }

    /// Whether a guided **Reading** is about some other **String** than the one being asked
    /// for. One just completed may go on ringing in tune; that is still good news, not a
    /// mistake.
    private static func isElsewhere(_ reading: TunerReading?, near: Bool, selectedTarget: StringTarget?,
                                    tuned: Set<StringTarget>) -> Bool {
        guard let heard = reading?.aim.target, let selectedTarget, heard != selectedTarget else { return false }
        return !(near && tuned.contains(heard))
    }

    private static func centsLabel(_ cents: Double, precision: Bool) -> String {
        let amount = String(format: precision ? "%.1f" : "%.0f", abs(cents))
        // Judged as printed: a fifth of a cent prints as 0, and 0 has no direction.
        let sign = Double(amount) == 0 ? "" : cents > 0 ? "+" : "−"
        return sign + amount + (amount == "1" ? " cent" : " cents")
    }

    private static let standardTicks: [Int] = {
        let sharp = [5, 10, 15, 20, 30, 40, 50, 75, 100, 150, 200]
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
