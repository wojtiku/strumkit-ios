import Foundation
import UIKit

extension TunerPresentation {
    struct CalibrationPreset: Identifiable, Equatable {
        let hz: Double
        let name: String
        var id: Double { hz }
    }

    static let calibrationPresets = [
        CalibrationPreset(hz: 415, name: "Baroque"),
        CalibrationPreset(hz: 432, name: "Verdi"),
        CalibrationPreset(hz: 440, name: "Standard"),
        CalibrationPreset(hz: 442, name: "Orchestra")
    ]

    struct CustomStringRow: Identifiable, Equatable {
        let id: Int
        let target: StringTarget
        let midi: Int
    }

    static func customStringRows(config: TunerConfig, targets: [StringTarget]) -> [CustomStringRow] {
        zip(targets, config.customMidi).enumerated().map { index, pair in
            CustomStringRow(id: index, target: pair.0, midi: pair.1)
        }
    }

    static func highlightedStringIndex(config: TunerConfig, targets: [StringTarget],
                                       guidedTargetIndex: Int, reading: TunerReading?) -> Int? {
        guard !targets.isEmpty else { return nil }
        switch config.mode {
        case .guided: return max(0, min(guidedTargetIndex, targets.count - 1))
        case .manual: return max(0, min(config.selectedString, targets.count - 1))
        case .auto, .chromatic:
            guard case .target(let target, _) = reading?.aim else { return nil }
            return targets.firstIndex(of: target)
        }
    }

    struct TuningRow: Identifiable, Equatable {
        let id: String
        let name: String
        let subtitle: String
        let selected: Bool
    }

    static func presetName(_ preset: TuningPreset) -> String {
        preset.label.components(separatedBy: " · ")[0]
    }

    static func tuningTitle(instrument: InstrumentCategory, tuningId: String) -> String {
        let name = tuningId == Tuning.customTuningId ? "Custom"
            : Presets.presets(for: instrument).first(where: { $0.id == tuningId }).map(presetName) ?? "Tuning"
        return "\(instrument.label) · \(name)"
    }

    static func tuningSubtitle(midi: [Int]) -> String {
        midi.map { PitchMath.splitNoteName(PitchMath.midiNoteName($0)).name }.joined(separator: "  ")
    }

    static func tuningRows(config: TunerConfig, customMidi: [Int]) -> [TuningRow] {
        let custom = Tuning.resolve(instrument: config.instrument, tuningId: Tuning.customTuningId,
            customMidi: customMidi, mode: config.mode, a4: config.a4)
        return Presets.presets(for: config.instrument).map {
            TuningRow(id: $0.id, name: presetName($0), subtitle: tuningSubtitle(midi: $0.midi),
                      selected: config.tuningId == $0.id)
        } + [TuningRow(id: Tuning.customTuningId, name: "Custom",
                      subtitle: tuningSubtitle(midi: custom.config.customMidi),
                      selected: config.tuningId == Tuning.customTuningId)]
    }

    /// What VoiceOver says when a guided **String** is completed, or `nil` if none was.
    static func guidedAnnouncement(from old: [Bool], to new: [Bool], targets: [StringTarget], nextIndex: Int) -> String? {
        guard old.count == new.count, new.count == targets.count,
              let done = new.indices.first(where: { new[$0] && !old[$0] }) else { return nil }
        if new.allSatisfy({ $0 }) { return "All strings tuned" }
        let finished = "String \(targets[done].number) tuned."
        guard targets.indices.contains(nextIndex) else { return finished }
        return finished + " Next, string \(targets[nextIndex].number), \(targets[nextIndex].note)"
    }

    static func selectedMode(_ mode: TunerMode) -> TunerMode {
        mode == .manual ? .auto : mode
    }

    struct MicrophoneProblem: Equatable {
        let icon: String
        let title: String
        let explanation: String
        let opensSettings: Bool
        /// Whether trying again could help. Denied permission cannot be retried from here.
        var canRetry: Bool { !opensSettings }
    }

    static func microphoneProblem(status: EngineStatus) -> MicrophoneProblem? {
        guard let explanation = status.guidanceError else { return nil }
        return MicrophoneProblem(icon: status == .denied ? "mic.slash" : "mic.badge.xmark",
            title: status == .denied ? "Microphone access is off" : status.displayTitle,
            explanation: status == .denied
                ? "StrumKit needs the microphone to hear your instrument. Reference tones still work without it."
                : explanation + " Reference tones still work.",
            opensSettings: status == .denied)
    }

    struct ScreenSizing: Equatable {
        let dialHeight: Double
        let headstockHeight: Double
        let heroHeight: Double
        let stringsHeight: Double
        let heroSpace: Double
    }

    static func screenSizing(availableHeight: Double, availableWidth: Double,
                             heroChromeHeight: Double, stringsChromeHeight: Double,
                             showsProblem: Bool = false, stringCount: Int = 6) -> ScreenSizing {
        let artworkHeight = showsProblem ? 240.0 : 440.0
        let remaining = max(0, availableHeight - heroChromeHeight - stringsChromeHeight)
        let scale = max(0, min(artworkLimit(width: availableWidth - 32), (availableWidth - 32) / 358, remaining / artworkHeight))
        let dialHeight = showsProblem ? 0 : 200 * scale
        let minimumHeadstockHeight = HeadstockPresentation.minimumHeight(count: stringCount)
        let headstockHeight = max(minimumHeadstockHeight, min(remaining, max(160, 240 * scale)))
        let fittedDialHeight = min(dialHeight, max(0, remaining - headstockHeight))
        let heroHeight = heroChromeHeight + fittedDialHeight
        let stringsHeight = stringsChromeHeight + headstockHeight
        return ScreenSizing(dialHeight: fittedDialHeight, headstockHeight: headstockHeight,
                            heroHeight: heroHeight, stringsHeight: stringsHeight,
                            heroSpace: max(heroHeight, availableHeight - stringsHeight))
    }

    /// How far the dial and headstock may grow past their phone size. An iPad is read from a
    /// music stand, and phone-sized artwork is lost on it.
    static func artworkLimit(width: Double) -> Double {
        width >= 560 ? 1.6 : 1
    }

    /// Shown beside Settings when **Calibration** is not the usual 440 Hz: it moves every
    /// **Target**, so it must not be possible to forget it is on.
    static func calibrationNotice(a4: Double) -> String? {
        a4 == TunerConstants.defaultA4Hz ? nil : "A4 \(Int(a4))"
    }

    static func dialScale(width: Double, height: Double) -> Double {
        max(0, min(artworkLimit(width: width), width / 358, height / 200))
    }

    enum DirectionLabelMode: Equatable { case full, symbols, hidden }

    static func minimumTextScale(fontSize: Double, preferredScale: Double) -> Double {
        min(1, max(preferredScale, 11 / max(11, fontSize)))
    }

    struct DirectionLabelMetrics {
        let noteWidth: Double
        let fullLabelWidth: Double
        let symbolWidth: Double

        init(targets: [StringTarget], mode: TunerMode, labelFontSize: Double) {
            let names: [String]
            if mode == .chromatic {
                let lowest = Int(floor(69 + 12 * log2(TunerConstants.detectorMinHz / TunerConstants.maxCalibrationHz)))
                let highest = Int(ceil(69 + 12 * log2(TunerConstants.detectorMaxHz / TunerConstants.minCalibrationHz)))
                names = (lowest...highest).map(PitchMath.midiNoteName)
            } else {
                names = targets.map(\.note)
            }
            noteWidth = (names + ["–"]).map(Self.width(of:)).max() ?? 0
            let labelFont = UIFont.systemFont(ofSize: labelFontSize, weight: .semibold)
            fullLabelWidth = ceil(["♭ Flat", "Sharp ♯"].map {
                ($0 as NSString).size(withAttributes: [.font: labelFont]).width
            }.max() ?? 0)
            symbolWidth = ceil(["♭", "♯"].map {
                ($0 as NSString).size(withAttributes: [.font: labelFont]).width
            }.max() ?? 0)
        }

        static func width(of note: String) -> Double {
            let (noteName, octave) = PitchMath.splitNoteName(note)
            let noteFont = UIFont.systemFont(ofSize: 104, weight: .bold)
            let roundedNoteFont = UIFont(descriptor: noteFont.fontDescriptor.withDesign(.rounded) ?? noteFont.fontDescriptor, size: 104)
            let octaveFont = UIFont.systemFont(ofSize: 34, weight: .bold)
            let roundedOctaveFont = UIFont(descriptor: octaveFont.fontDescriptor.withDesign(.rounded) ?? octaveFont.fontDescriptor, size: 34)
            return ceil((noteName as NSString).size(withAttributes: [.font: roundedNoteFont, .kern: -2]).width)
                + ceil((octave as NSString).size(withAttributes: [.font: roundedOctaveFont]).width) + 2
        }

        func mode(scale: Double) -> DirectionLabelMode {
            directionLabelMode(availableWidth: 282 * scale, noteWidth: noteWidth * scale,
                               fullLabelWidth: fullLabelWidth, symbolWidth: symbolWidth)
        }
    }

    static func directionLabelMode(availableWidth: Double, noteWidth: Double,
                                   fullLabelWidth: Double, symbolWidth: Double,
                                   clearance: Double = 12) -> DirectionLabelMode {
        let space = (availableWidth - noteWidth) / 2 - clearance
        if fullLabelWidth <= space { return .full }
        if symbolWidth <= space { return .symbols }
        return .hidden
    }

    static func headstockScale(width: Double, height: Double) -> Double {
        max(0, min(artworkLimit(width: width), width / 358, height / 240))
    }

    static func neckLength(nutY: Double, modeSwitchTop: Double) -> Double {
        max(0, modeSwitchTop - nutY)
    }
}
