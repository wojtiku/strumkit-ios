import Foundation

/// Headstock decisions depend on String position, never on the pitches in a Tuning.
enum HeadstockPresentation {
    static func minimumHeight(count: Int) -> Double {
        let rowSpacing = count == 4 ? 88.0 : 72.0
        return max(160, 240 * (44 + 4) / rowSpacing)
    }

    struct StringLayout {
        let scale: Double

        var circleDiameter: Double { max(44, 50 * scale) }
        var showsNumbers: Bool { scale >= 2.0 / 3.0 }
        var numberWidth: Double { showsNumbers ? max(18, 24 * scale) : 0 }
        var spacing: Double { showsNumbers ? 10 * scale : 0 }
        var width: Double { circleDiameter + numberWidth + spacing }
        var height: Double { max(44, 52 * scale) }
        var centerOffset: Double { 79 * scale + width / 2 }
        var badgeOffset: Double { min(4 * scale, max(0, 36 * scale - height / 2)) }
        var badgeDiameter: Double { max(16, 20 * scale) }
        var badgeIconSize: Double { max(10, 11 * scale) }
    }

    struct Position: Equatable {
        let isLeft: Bool
        let row: Int
        let centerY: Double
    }

    static func position(index: Int, count: Int) -> Position? {
        guard [4, 6].contains(count), (0..<count).contains(index) else { return nil }
        let half = count / 2
        let left = index < half
        let row = left ? half - 1 - index : index - half
        return Position(isLeft: left, row: row,
                        centerY: count == 6 ? 36 + Double(row) * 72 : 72 + Double(row) * 88)
    }

    /// `precision` narrows the verdict to the fine green zone, so that the headstock never
    /// says in tune while the dial does not.
    static func confirmed(reading: TunerReading?, target: StringTarget?, precision: Bool = false) -> Bool {
        guard let reading, let target, case .target(let measuredTarget, let inTune) = reading.aim else { return false }
        if precision && !TunerPresentation.isNear(reading, precision: true) { return false }
        return measuredTarget == target && inTune && reading.freshness == .fresh && reading.evidence == .measured
    }

    enum Action: Equatable { case unlock, restart }
    struct Caption: Equatable {
        let text: String
        let action: Action?
    }

    static func caption(mode: TunerMode, selectedNumber: Int?, progress: [Bool], count: Int) -> Caption {
        switch mode {
        case .auto: Caption(text: "Tap a string to lock onto it", action: nil)
        case .manual: Caption(text: selectedNumber.map { "Locked on string \($0)" } ?? "", action: selectedNumber == nil ? nil : .unlock)
        case .guided: Caption(text: "\(progress.prefix(count).filter { $0 }.count) of \(count) tuned", action: .restart)
        case .chromatic: Caption(text: "Tap a string to hear its reference tone", action: nil)
        }
    }

    struct StringState {
        let selected: Bool
        let badge: Badge?
        let noteName: String
        let tapAction: TapAction
        let accessibilityLabel: String
        let accessibilityHint: String
    }

    enum TapAction: Equatable { case toggleLock, selectGuided, playTone }

    static func stringState(mode: TunerMode, index: Int, selectedIndex: Int?, target: StringTarget, completed: Bool) -> StringState {
        let selected = mode != .chromatic && selectedIndex == index
        let badge = badge(mode: mode, selected: selected, completed: completed)
        let suffix = badge == .locked ? ", locked" : badge == .tuned ? ", tuned" : ""
        let tapAction: TapAction
        let hint: String
        switch mode {
        case .auto:
            tapAction = .toggleLock
            hint = "Lock tuning to this string"
        case .manual:
            tapAction = .toggleLock
            hint = selected ? "Unlock this string and return to Auto" : "Lock tuning to this string"
        case .guided:
            tapAction = .selectGuided
            hint = selected ? "This is the string to tune now" : "Tune this string next"
        case .chromatic:
            tapAction = .playTone
            hint = "Play or stop this string’s reference tone"
        }
        return StringState(selected: selected, badge: badge,
                           noteName: PitchMath.splitNoteName(target.note).name, tapAction: tapAction,
                           accessibilityLabel: "String \(target.number), \(target.note)" + suffix,
                           accessibilityHint: hint)
    }

    enum Badge: Equatable { case locked, tuned }
    static func badge(mode: TunerMode, selected: Bool, completed: Bool) -> Badge? {
        if mode == .guided && completed { return .tuned }
        if mode == .manual && selected { return .locked }
        return nil
    }

    static func toneIndex(mode: TunerMode, selectedIndex: Int?, count: Int) -> Int? {
        guard mode == .manual || mode == .guided,
              let selectedIndex, (0..<count).contains(selectedIndex) else { return nil }
        return selectedIndex
    }

    static func toneLabel(note: String, playing: Bool) -> String {
        playing ? "Stop \(note) tone" : "Play \(note) reference tone"
    }
}
