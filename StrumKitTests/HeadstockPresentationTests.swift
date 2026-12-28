import Testing
@testable import StrumKit

@Suite("Headstock presentation")
struct HeadstockPresentationTests {
    @Test func badgesShrinkWithTheHeadstockButKeepLegibleIcons() {
        for scale in [0.0, 0.64, 0.8, 1] {
            let layout = HeadstockPresentation.StringLayout(scale: scale)
            #expect(layout.badgeDiameter == max(16, 20 * scale))
            #expect(layout.badgeIconSize >= 10)
            #expect(layout.badgeDiameter < layout.circleDiameter / 2)
        }
    }
    @Test func compactCirclesRemainVisibleTouchTargets() {
        let layout = HeadstockPresentation.StringLayout(scale: 0.64)
        #expect(layout.circleDiameter >= 44)
    }

    @Test func stringTapsRespectModeAndLockedSelection() {
        let target = StringTarget(note: "E2", midi: 40, frequency: 82.4, number: 6)
        for selectedIndex in [nil, 0, 1] as [Int?] {
            for completed in [false, true] {
                for mode in [TunerMode.auto, .manual, .guided, .chromatic] {
                    let state = HeadstockPresentation.stringState(mode: mode, index: 0,
                        selectedIndex: selectedIndex, target: target, completed: completed)
                    switch mode {
                    case .auto:
                        #expect(state.tapAction == .toggleLock)
                        #expect(state.accessibilityHint == "Lock tuning to this string")
                    case .manual:
                        #expect(state.tapAction == .toggleLock)
                        #expect(state.accessibilityHint == (selectedIndex == 0
                            ? "Unlock this string and return to Auto" : "Lock tuning to this string"))
                    case .guided:
                        #expect(state.tapAction == .selectGuided)
                        #expect(state.accessibilityHint == (selectedIndex == 0
                            ? "This is the string to tune now" : "Tune this string next"))
                    case .chromatic:
                        #expect(state.tapAction == .playTone)
                        #expect(state.accessibilityHint == "Play or stop this string’s reference tone")
                    }
                }
            }
        }
    }

    @Test func stringNamesRemoveTheWholeOctaveOnly() {
        for (note, name) in [("E2", "E"), ("F♯3", "F♯"), ("B♭-1", "B♭"),
                             ("C10", "C"), ("A", "A"), ("", "")] {
            let target = StringTarget(note: note, midi: 40, frequency: 82.4, number: 6)
            let state = HeadstockPresentation.stringState(mode: .auto, index: 0,
                selectedIndex: nil, target: target, completed: false)
            #expect(state.noteName == name)
            #expect(state.accessibilityLabel == "String 6, \(note)")
        }
    }

    @Test func scaledStringControlsStayBesidePegsWithAccessibleHitAreas() {
        for screenWidth in [320.0, 375, 390, 402, 414, 430, 440] {
            let width = screenWidth - 32
            for height in [176.0, 194, 240] {
                let scale = TunerPresentation.headstockScale(width: width, height: height)
                let layout = HeadstockPresentation.StringLayout(scale: scale)
                #expect(layout.circleDiameter >= 44)
                #expect(layout.width >= 44)
                #expect(layout.height >= 44)
                #expect(abs(layout.width - (layout.numberWidth + layout.spacing + layout.circleDiameter)) < 0.0001)
                for count in [4, 6] {
                    for index in 0..<count {
                        let position = HeadstockPresentation.position(index: index, count: count)!
                        let centerX = width / 2 + (position.isLeft ? -layout.centerOffset : layout.centerOffset)
                        #expect(centerX - layout.width / 2 >= 0)
                        #expect(centerX + layout.width / 2 <= width)
                        #expect(position.centerY * scale - layout.height / 2 >= 0)
                        #expect(position.centerY * scale + layout.height / 2 <= height)
                        let circleOffset = (layout.numberWidth + layout.spacing) / 2
                        let innerCircleEdge = layout.centerOffset - circleOffset - layout.circleDiameter / 2
                        let outerPegEdge = (count == 6 ? 71.0 : 63.0) * scale
                        #expect(abs(innerCircleEdge - outerPegEdge - (count == 6 ? 8 : 16) * scale) < 0.0001)
                        let rowSpacing = (count == 6 ? 72.0 : 88.0) * scale
                        #expect(rowSpacing - layout.circleDiameter >= 4)
                    }
                }
            }
        }
        let minimum = HeadstockPresentation.StringLayout(scale: 0)
        #expect(minimum.width == 44)
        #expect(minimum.height == 44)
    }

    @Test func badgesFollowTheNoteCircleOnEitherSide() {
        let layout = HeadstockPresentation.StringLayout(scale: 1)
        let badgeDiameter = layout.badgeDiameter
        let rightCircleOrigin = 0.0
        let leftCircleOrigin = layout.numberWidth + layout.spacing
        let badgeOffsetFromCircle = layout.circleDiameter - badgeDiameter + layout.badgeOffset
        #expect(leftCircleOrigin + badgeOffsetFromCircle == 68)
        #expect(rightCircleOrigin + badgeOffsetFromCircle == 34)
    }

    @Test func guitarLayoutFacesThePlayer() {
        let positions = (0..<6).compactMap { HeadstockPresentation.position(index: $0, count: 6) }
        #expect(positions.map(\.isLeft) == [true, true, true, false, false, false])
        #expect(positions.map(\.row) == [2, 1, 0, 0, 1, 2])
        #expect(positions.map(\.centerY) == [180, 108, 36, 36, 108, 180])
    }

    @Test func ukuleleAndCustomTuningsUseStringCount() {
        let positions = (0..<4).compactMap { HeadstockPresentation.position(index: $0, count: 4) }
        #expect(positions.map(\.isLeft) == [true, true, false, false])
        #expect(positions.map(\.row) == [1, 0, 0, 1])
        #expect(positions.map(\.centerY) == [160, 72, 72, 160])
        #expect(HeadstockPresentation.position(index: -1, count: 6) == nil)
        #expect(HeadstockPresentation.position(index: 6, count: 6) == nil)
        #expect(HeadstockPresentation.position(index: 0, count: 0) == nil)
    }

    @Test func captionsFollowModeAndProgress() {
        #expect(HeadstockPresentation.caption(mode: .auto, selectedNumber: 6, progress: [], count: 6) == .init(text: "Tap a string to lock onto it", action: nil))
        #expect(HeadstockPresentation.caption(mode: .manual, selectedNumber: 6, progress: [], count: 6) == .init(text: "Locked on string 6", action: .unlock))
        #expect(HeadstockPresentation.caption(mode: .guided, selectedNumber: 6, progress: [true, false, true, false], count: 4) == .init(text: "2 of 4 tuned", action: .restart))
        #expect(HeadstockPresentation.caption(mode: .chromatic, selectedNumber: nil, progress: [], count: 6) == .init(text: "Tap a string to hear its reference tone", action: nil))
    }

    @Test func badgesNeverLeakAcrossModes() {
        for mode in [TunerMode.auto, .manual, .guided, .chromatic] {
            for selected in [true, false] {
                for completed in [true, false] {
                    let expected: HeadstockPresentation.Badge? = mode == .guided && completed ? .tuned : mode == .manual && selected ? .locked : nil
                    #expect(HeadstockPresentation.badge(mode: mode, selected: selected, completed: completed) == expected)
                }
            }
        }
    }

    @Test func voiceOverNamesStringPitchAndBadge() {
        let target = StringTarget(note: "E2", midi: 40, frequency: 82.4, number: 6)
        let locked = HeadstockPresentation.stringState(mode: .manual, index: 0, selectedIndex: 0, target: target, completed: true)
        #expect(locked.selected)
        #expect(locked.accessibilityLabel == "String 6, E2, locked")
        let tuned = HeadstockPresentation.stringState(mode: .guided, index: 0, selectedIndex: 1, target: target, completed: true)
        #expect(!tuned.selected)
        #expect(tuned.accessibilityLabel == "String 6, E2, tuned")
        let chromatic = HeadstockPresentation.stringState(mode: .chromatic, index: 0, selectedIndex: 0, target: target, completed: true)
        #expect(!chromatic.selected)
        #expect(chromatic.badge == nil)
    }

    @Test func confirmationRequiresFreshMeasuredEvidenceForThisString() {
        let target = StringTarget(note: "E2", midi: 40, frequency: 82.4, number: 6)
        let other = StringTarget(note: "A2", midi: 45, frequency: 110, number: 5)
        for freshness in [TunerReading.Freshness.fresh, .held] {
            for evidence in [Evidence.measured, .sustained] {
                let reading = TunerReading(at: 10, lastFreshAt: 10, frequency: 82.4,
                    aim: .target(target, inTune: true), cents: 0, displayCents: 0,
                    freshness: freshness, evidence: evidence)
                #expect(HeadstockPresentation.confirmed(reading: reading, target: target) == (freshness == .fresh && evidence == .measured))
                #expect(!HeadstockPresentation.confirmed(reading: reading, target: other))
            }
        }
        #expect(!HeadstockPresentation.confirmed(reading: nil, target: target))
        let three = TunerReading(at: 10, lastFreshAt: 10, frequency: 82.5, aim: .target(target, inTune: true),
                                 cents: 3, displayCents: 3, freshness: .fresh, evidence: .measured)
        #expect(HeadstockPresentation.confirmed(reading: three, target: target))
        #expect(!HeadstockPresentation.confirmed(reading: three, target: target, precision: true),
                "The headstock must not go green while the fine dial is amber")
    }

    @Test func toneRowOnlyOffersLockedOrGuidedString() {
        #expect(HeadstockPresentation.toneIndex(mode: .auto, selectedIndex: 0, count: 6) == nil)
        #expect(HeadstockPresentation.toneIndex(mode: .chromatic, selectedIndex: 0, count: 6) == nil)
        #expect(HeadstockPresentation.toneIndex(mode: .manual, selectedIndex: 0, count: 6) == 0)
        #expect(HeadstockPresentation.toneIndex(mode: .guided, selectedIndex: 3, count: 4) == 3)
        #expect(HeadstockPresentation.toneIndex(mode: .guided, selectedIndex: 4, count: 4) == nil)
        #expect(HeadstockPresentation.toneLabel(note: "E2", playing: false) == "Play E2 reference tone")
        #expect(HeadstockPresentation.toneLabel(note: "E2", playing: true) == "Stop E2 tone")
    }
}
