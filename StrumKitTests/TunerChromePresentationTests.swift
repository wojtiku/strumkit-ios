import Testing
import SwiftUI
@testable import StrumKit

@Suite("Tuner chrome presentation")
struct TunerChromePresentationTests {
    @Test func directionLabelsReserveTheWholeTuningInEveryStringMode() {
        let standard = Tuning.resolve(TunerPreferences()).targets
        let accidental = StringTarget(note: "G♯5", midi: 80, frequency: 830.6, number: 1)
        for mode: TunerMode in [.auto, .manual, .guided] {
            let metrics = TunerPresentation.DirectionLabelMetrics(targets: standard, mode: mode, labelFontSize: 12)
            #expect(metrics.noteWidth == standard.map { TunerPresentation.DirectionLabelMetrics.width(of: $0.note) }.max())
            #expect(metrics.mode(scale: 1) == .full)
            let wider = TunerPresentation.DirectionLabelMetrics(targets: standard + [accidental], mode: mode, labelFontSize: 12)
            #expect(wider.noteWidth > metrics.noteWidth)
            #expect(wider.noteWidth == TunerPresentation.DirectionLabelMetrics.width(of: accidental.note))
            for scale in [0.3, 0.6, 1] {
                let reversed = TunerPresentation.DirectionLabelMetrics(targets: Array(standard.reversed()), mode: mode,
                                                                       labelFontSize: 12)
                #expect(reversed.mode(scale: scale) == metrics.mode(scale: scale))
            }
        }
    }

    @Test func chromaticLabelsReserveAllSupportedNotesRegardlessOfTuning() {
        let standard = Tuning.resolve(TunerPreferences()).targets
        let metrics = TunerPresentation.DirectionLabelMetrics(targets: standard, mode: .chromatic, labelFontSize: 12)
        let empty = TunerPresentation.DirectionLabelMetrics(targets: [], mode: .chromatic, labelFontSize: 12)
        #expect(metrics.noteWidth == empty.noteWidth)
        for calibration in [TunerConstants.minCalibrationHz, TunerConstants.maxCalibrationHz] {
            for midi in 0...127 {
                let frequency = PitchMath.midiFrequency(midi, a4: calibration)
                if (TunerConstants.detectorMinHz...TunerConstants.detectorMaxHz).contains(frequency) {
                    #expect(metrics.noteWidth >= TunerPresentation.DirectionLabelMetrics.width(of: PitchMath.midiNoteName(midi)))
                }
            }
        }
    }

    @Test func dialTextNeverShrinksBelowElevenPoints() {
        let categories: [UIContentSizeCategory] = [.extraSmall, .small, .medium, .large, .extraLarge,
                                                  .extraExtraLarge, .extraExtraExtraLarge]
        for category in categories {
            let traits = UITraitCollection(preferredContentSizeCategory: category)
            for (style, base, preferred): (UIFont.TextStyle, Double, Double) in [(.footnote, 13, 0.8), (.title2, 22, 0.65)] {
                let size = UIFontMetrics(forTextStyle: style).scaledValue(for: base, compatibleWith: traits)
                let scale = TunerPresentation.minimumTextScale(fontSize: size, preferredScale: preferred)
                #expect(max(11, size) * scale >= 11 - 0.001)
                #expect(scale <= 1)
            }
        }
    }

    @Test func headstockMinimumSurvivesAnUndersizedArtworkBudget() {
        for count in [4, 6] {
            let sizing = TunerPresentation.screenSizing(availableHeight: 350, availableWidth: 375,
                heroChromeHeight: 150, stringsChromeHeight: 100, stringCount: count)
            #expect(sizing.dialHeight == 0)
            assertStringGeometry(sizing: sizing, width: 375, count: count)
        }
        let standard = TunerPresentation.screenSizing(availableHeight: 664, availableWidth: 390,
            heroChromeHeight: 120, stringsChromeHeight: 100)
        #expect(standard.dialHeight == 200)
        #expect(standard.headstockHeight == 240)
    }

    @MainActor
    @Test func unspecifiedScreenProposalUsesNaturalHeightAndPhoneWidth() {
        let host = UIHostingController(rootView: TunerScreenLayout {
            Color.clear.frame(height: 300)
            Color.clear.frame(height: 340)
        }.fixedSize())
        let size = host.sizeThatFits(in: CGSize(width: 1000, height: 2000))
        #expect(size.width == 390)
        #expect(size.height == 640)
    }

    @Test func calibrationPresetsMatchApprovedNamesAndAllowedRange() {
        let presets = TunerPresentation.calibrationPresets
        #expect(presets.map(\.hz) == [415, 432, 440, 442])
        #expect(presets.map(\.name) == ["Baroque", "Verdi", "Standard", "Orchestra"])
        #expect(Set(presets.map(\.id)).count == 4)
        #expect(presets.allSatisfy { (TunerConstants.minCalibrationHz...TunerConstants.maxCalibrationHz).contains($0.hz) })
    }

    @Test func customEditorPairsEachStringWithItsResolvedMidiAndIndex() {
        for instrument in InstrumentCategory.allCases {
            let resolved = Tuning.resolve(instrument: instrument, tuningId: Tuning.customTuningId,
                customMidi: instrument == .guitar ? [38, 45, 50, 55, 59, 64] : [67, 60, 64, 69], mode: .auto, a4: 432)
            let rows = TunerPresentation.customStringRows(config: resolved.config, targets: resolved.targets)
            #expect(rows.count == resolved.targets.count)
            for row in rows {
                #expect(row.target == resolved.targets[row.id])
                #expect(row.midi == resolved.config.customMidi[row.id])
                #expect(row.target.midi == row.midi)
            }
        }
    }

    @Test func highlightedStringsClampLockedAndGuidedPositions() {
        let resolved = Tuning.resolve(TunerPreferences())
        for mode in [TunerMode.manual, .guided] {
            for index in [-5, 0, 3, 99] {
                var config = resolved.config
                config.mode = mode
                config.selectedString = index
                #expect(TunerPresentation.highlightedStringIndex(config: config, targets: resolved.targets,
                    guidedTargetIndex: index, reading: nil) == max(0, min(index, resolved.targets.count - 1)))
                #expect(TunerPresentation.highlightedStringIndex(config: config, targets: [],
                    guidedTargetIndex: index, reading: nil) == nil)
            }
        }
    }

    @Test func tuningTitlesSeparateInstrumentAndPresetName() {
        #expect(TunerPresentation.tuningTitle(instrument: .guitar, tuningId: "standard") == "Guitar · Standard")
        #expect(TunerPresentation.tuningTitle(instrument: .ukulele, tuningId: "high-g") == "Ukulele · High G")
        #expect(TunerPresentation.tuningTitle(instrument: .ukulele, tuningId: "d-tuning") == "Ukulele · D tuning")
        #expect(TunerPresentation.tuningTitle(instrument: .guitar, tuningId: "custom") == "Guitar · Custom")
        #expect(TunerPresentation.tuningTitle(instrument: .guitar, tuningId: "missing") == "Guitar · Tuning")
    }

    @Test func everyPresetHasSeparateNameAndNoteSubtitle() {
        for instrument in InstrumentCategory.allCases {
            let config = Tuning.resolve(instrument: instrument, tuningId: "custom", customMidi: [],
                                        mode: .auto, a4: 440).config
            let rows = TunerPresentation.tuningRows(config: config, customMidi: config.customMidi)
            #expect(rows.count == Presets.presets(for: instrument).count + 1)
            #expect(rows.last?.name == "Custom")
            #expect(rows.filter(\.selected).map(\.id) == ["custom"])
            for (row, preset) in zip(rows, Presets.presets(for: instrument)) {
                #expect(!row.name.contains(" · "))
                #expect(row.subtitle == TunerPresentation.tuningSubtitle(midi: preset.midi))
            }
        }
        #expect(TunerPresentation.tuningSubtitle(midi: [39, 44, 49, 54, 58, 63]) == "D♯  G♯  C♯  F♯  A♯  D♯")
    }

    @Test func customSubtitleUsesSavedCustomTuningNotSelectedPreset() {
        let config = TunerPreferences().activeConfig()
        let rows = TunerPresentation.tuningRows(config: config, customMidi: [38, 45, 50, 55, 59, 64])
        #expect(rows.last?.subtitle == "D  A  D  G  B  E")
        #expect(rows.filter(\.selected).map(\.id) == ["standard"])
        let invalid = TunerPresentation.tuningRows(config: config, customMidi: [999])
        #expect(invalid.last?.subtitle == "E  A  D  G  B  E")
    }

    @Test func lockedIsAutoSelection() {
        #expect(TunerPresentation.selectedMode(.manual) == .auto)
        #expect(TunerPresentation.selectedMode(.auto) == .auto)
        #expect(TunerPresentation.selectedMode(.guided) == .guided)
        #expect(TunerPresentation.selectedMode(.chromatic) == .chromatic)
    }

    @Test func microphoneProblemsReplaceDialOnlyForGuidanceErrors() {
        for status in [EngineStatus.paused, .requesting, .listening] {
            #expect(TunerPresentation.microphoneProblem(status: status) == nil)
        }
        for status in [EngineStatus.denied, .missing, .busy, .interrupted, .failed] {
            let problem = TunerPresentation.microphoneProblem(status: status)
            #expect(problem != nil)
            #expect(problem?.opensSettings == (status == .denied))
            #expect(problem?.canRetry == (status != .denied))
            #expect(problem?.explanation.contains("Reference tones still work") == true)
            if status != .denied {
                #expect(problem?.title == status.displayTitle)
                #expect(problem?.explanation.contains(status.guidanceError!) == true)
            }
        }
        #expect(TunerPresentation.microphoneProblem(status: .denied)?.title == "Microphone access is off")
    }

    @Test func screenBlocksShrinkWithoutShrinkingControlsOrText() {
        for (width, height) in [(375.0, 555.0), (390, 664), (440, 768)] {
            let sizing = TunerPresentation.screenSizing(availableHeight: height, availableWidth: width,
                heroChromeHeight: 120, stringsChromeHeight: 100)
            #expect(sizing.heroHeight + sizing.stringsHeight <= height + 0.001)
            #expect(sizing.dialHeight / 200 <= sizing.headstockHeight / 240 + 0.001)
            #expect(sizing.dialHeight <= 200)
            #expect(sizing.headstockHeight <= 240)
            #expect(abs(sizing.heroSpace + sizing.stringsHeight - height) < 0.001)
            #expect(sizing.heroSpace >= sizing.heroHeight)
            #expect(sizing.headstockHeight / 240 * 72 >= 44)
        }
    }

    @MainActor
    @Test func measuredStandardTextAndAllStringModesFitSmallestPhone() {
        let sizes: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge]
        for instrument in InstrumentCategory.allCases {
            let resolved = Tuning.resolve(instrument: instrument, tuningId: instrument == .guitar ? "standard" : "high-g",
                                         customMidi: [], mode: .auto, a4: 440)
            for textSize in sizes {
                for mode: TunerMode in [.auto, .manual, .guided, .chromatic] {
                    let dial = TunerPresentation.dial(reading: nil,
                        lastTone: ToneMemory(note: "F♯3", frequency: 184.997, source: .detected), feedback: .ready,
                        precision: false, selectedTarget: mode == .auto ? nil : resolved.targets.first,
                        mode: mode, holdFade: 1, readoutCents: nil)
                    let hero = UIHostingController(rootView: TunerDialView(dial: dial, targets: resolved.targets, mode: mode)
                        .padding(.horizontal, 16).environment(\.dynamicTypeSize, textSize).fixedSize(horizontal: false, vertical: true))
                    for playing in [false, true] {
                        let strings = UIHostingController(rootView: HeadstockSelectorView(
                            targets: resolved.targets, selectedIndex: 0, mode: mode,
                            guidedProgress: Array(repeating: false, count: resolved.targets.count), activeToneIndex: playing ? 0 : nil,
                            isConfirmed: false, onToggleLock: { _ in }, onUnlock: {}, onSelectGuided: { _ in }, onPlayTone: { _ in }, onResetGuided: {})
                            .environment(\.dynamicTypeSize, textSize).fixedSize(horizontal: false, vertical: true))
                        for (width, height) in [(375.0, 555.0), (390, 664), (440, 768)] {
                            let heroHeight = hero.sizeThatFits(in: CGSize(width: width, height: 2000)).height
                            let stringsHeight = strings.sizeThatFits(in: CGSize(width: width, height: 2000)).height
                            let sizing = TunerPresentation.screenSizing(availableHeight: height, availableWidth: width,
                                heroChromeHeight: heroHeight - 200, stringsChromeHeight: stringsHeight - 240,
                                stringCount: resolved.targets.count)
                            #expect(sizing.heroHeight + sizing.stringsHeight <= height + 0.001)
                            assertStringGeometry(sizing: sizing, width: width, count: resolved.targets.count)
                            assertDirectionLabels(sizing: sizing, textSize: textSize, width: width,
                                                  targets: resolved.targets, mode: mode)
                            #expect(abs(stringsHeight - 340) < 0.001)
                            for status: EngineStatus in [.denied, .missing, .busy, .interrupted, .failed] {
                                let problem = TunerPresentation.microphoneProblem(status: status)!
                                let problemHost = UIHostingController(rootView: TunerMicrophoneProblemView(problem: problem)
                                    .environment(\.dynamicTypeSize, textSize))
                                let problemHeight = problemHost.sizeThatFits(in: CGSize(width: width, height: 2000)).height
                                let problemSizing = TunerPresentation.screenSizing(availableHeight: height, availableWidth: width,
                                    heroChromeHeight: problemHeight, stringsChromeHeight: stringsHeight - 240,
                                    showsProblem: true, stringCount: resolved.targets.count)
                                #expect(problemSizing.heroHeight + problemSizing.stringsHeight <= height + 0.001)
                                assertStringGeometry(sizing: problemSizing, width: width, count: resolved.targets.count)
                            }
                        }
                    }
                }
            }
        }
    }

    private func assertStringGeometry(sizing: TunerPresentation.ScreenSizing, width: Double, count: Int) {
        #expect(sizing.headstockHeight >= HeadstockPresentation.minimumHeight(count: count))
        let scale = TunerPresentation.headstockScale(width: width - 32, height: sizing.headstockHeight)
        let layout = HeadstockPresentation.StringLayout(scale: scale)
        #expect(layout.circleDiameter >= 44)
        #expect(layout.width >= 44 && layout.height >= 44)
        let positions = (0..<count).compactMap { HeadstockPresentation.position(index: $0, count: count) }
        for position in positions {
            let centerX = (width - 32) / 2 + (position.isLeft ? -layout.centerOffset : layout.centerOffset)
            #expect(centerX - layout.width / 2 >= 0)
            #expect(centerX + layout.width / 2 <= width - 32)
            #expect(position.centerY * scale - layout.height / 2 >= 0)
            #expect(position.centerY * scale - layout.circleDiameter / 2 - layout.badgeOffset >= 0)
            #expect(position.centerY * scale + layout.height / 2 <= sizing.headstockHeight)
            for neighbour in positions where neighbour.isLeft == position.isLeft && neighbour.row == position.row + 1 {
                #expect((neighbour.centerY - position.centerY) * scale - layout.circleDiameter >= 4 - 0.001)
                #expect((neighbour.centerY - position.centerY) * scale >= layout.height)
            }
        }
    }

    @MainActor
    private func assertDirectionLabels(sizing: TunerPresentation.ScreenSizing, textSize: DynamicTypeSize, width: Double,
                                       targets: [StringTarget], mode tunerMode: TunerMode) {
        let categories: [DynamicTypeSize: UIContentSizeCategory] = [
            .xSmall: .extraSmall, .small: .small, .medium: .medium, .large: .large,
            .xLarge: .extraLarge, .xxLarge: .extraExtraLarge, .xxxLarge: .extraExtraExtraLarge
        ]
        let traits = UITraitCollection(preferredContentSizeCategory: categories[textSize]!)
        let fontSize = UIFontMetrics(forTextStyle: .caption1).scaledValue(for: 12, compatibleWith: traits)
        let scale = TunerPresentation.dialScale(width: width - 32, height: sizing.dialHeight)
        let metrics = TunerPresentation.DirectionLabelMetrics(targets: targets, mode: tunerMode, labelFontSize: fontSize)
        for target in targets {
            #expect(metrics.noteWidth >= TunerPresentation.DirectionLabelMetrics.width(of: target.note))
            let mode = metrics.mode(scale: scale)
            let space = (282 - metrics.noteWidth) * scale / 2
            switch mode {
            case .full:
                #expect(space - metrics.fullLabelWidth >= 12)
            case .symbols:
                #expect(space - metrics.fullLabelWidth < 12)
                #expect(space - metrics.symbolWidth >= 12)
            case .hidden:
                #expect(space - metrics.symbolWidth < 12)
            }
            if width == 390 && textSize == .large && tunerMode != .chromatic {
                #expect(mode == .full, "Normal-phone full labels for the entire Tuning")
            }
        }
    }

    @Test func headstockKeepsCircleClearanceWhenDialMustShrinkFurther() {
        let sizing = TunerPresentation.screenSizing(availableHeight: 555, availableWidth: 375,
            heroChromeHeight: 240, stringsChromeHeight: 100)
        #expect(sizing.headstockHeight == 160)
        #expect(sizing.dialHeight == 55)
        #expect(sizing.heroHeight + sizing.stringsHeight == 555)
        for count in [4, 6] { assertStringGeometry(sizing: sizing, width: 375, count: count) }
    }

    @MainActor
    @Test func directionLabelMeasurementsIncludeRoundedAccidentalsAndOctave() {
        for name in ["F♯", "A♯"] {
            for octave in ["3", "10"] {
                let noteWidth = TunerPresentation.DirectionLabelMetrics.width(of: name + octave)
                let note = UIHostingController(rootView: HStack(alignment: .top, spacing: 2) {
                    Text(name).font(.system(size: 104, weight: .bold, design: .rounded)).tracking(-2)
                    Text(octave).font(.system(size: 34, weight: .bold, design: .rounded))
                }.fixedSize())
                let measuredWidth = note.sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
                #expect(noteWidth >= measuredWidth)
                #expect(noteWidth - measuredWidth < 2)
            }
        }
    }

    @Test func directionLabelsRespectMeasuredClearanceBoundaries() {
        #expect(TunerPresentation.directionLabelMode(availableWidth: 200, noteWidth: 80,
            fullLabelWidth: 48, symbolWidth: 12) == .full)
        #expect(TunerPresentation.directionLabelMode(availableWidth: 199, noteWidth: 80,
            fullLabelWidth: 48, symbolWidth: 12) == .symbols)
        #expect(TunerPresentation.directionLabelMode(availableWidth: 128, noteWidth: 80,
            fullLabelWidth: 48, symbolWidth: 12) == .symbols)
        #expect(TunerPresentation.directionLabelMode(availableWidth: 127, noteWidth: 80,
            fullLabelWidth: 48, symbolWidth: 12) == .hidden)
        #expect(TunerPresentation.directionLabelMode(availableWidth: 0, noteWidth: 80,
            fullLabelWidth: 48, symbolWidth: 12) == .hidden)
    }

    @MainActor
    @Test func measuredReadingStatesKeepStringHitAreasSeparated() {
        let target = StringTarget(note: "F♯3", midi: 54, frequency: 184.997, number: 1)
        var readings: [TunerReading] = [-12.0, 0, 12].map { cents in
            TunerReading(at: 10, lastFreshAt: 10, frequency: 185,
                         aim: .target(target, inTune: cents == 0), cents: cents, displayCents: cents,
                         freshness: .fresh, evidence: .measured)
        }
        readings.append(TunerReading(at: 10, lastFreshAt: 9, frequency: 185,
            aim: .target(target, inTune: false), cents: 0, displayCents: 0, freshness: .held, evidence: .measured))
        readings.append(TunerReading(at: 10, lastFreshAt: 10, frequency: 185,
            aim: .target(target, inTune: false), cents: 0, displayCents: 0, freshness: .fresh, evidence: .sustained))
        readings.append(TunerReading(at: 10, lastFreshAt: 10, frequency: 185,
            aim: .note(MusicalNote(midiNoteNumber: 54)), cents: 0, displayCents: 0, freshness: .fresh, evidence: .measured))
        for textSize in DynamicTypeSize.allCases where !textSize.isAccessibilitySize {
            for reading in readings {
                let dial = TunerPresentation.dial(reading: reading, lastTone: nil, feedback: .checking,
                    precision: true, selectedTarget: target, mode: reading.aim.target == nil ? .chromatic : .auto,
                    holdFade: 1, readoutCents: nil)
                let host = UIHostingController(rootView: TunerDialView(dial: dial).padding(.horizontal, 16)
                    .environment(\.dynamicTypeSize, textSize).fixedSize(horizontal: false, vertical: true))
                for (width, height) in [(375.0, 555.0), (390, 664), (440, 768)] {
                    let heroHeight = host.sizeThatFits(in: CGSize(width: width, height: 2000)).height
                    let sizing = TunerPresentation.screenSizing(availableHeight: height, availableWidth: width,
                        heroChromeHeight: heroHeight - 200, stringsChromeHeight: 100)
                    #expect(sizing.heroHeight + sizing.stringsHeight <= height + 0.001)
                    #expect(sizing.headstockHeight / 240 * 72 >= 44)
                }
            }
        }
    }

    @MainActor
    @Test func scrollingExistsOnlyAtAccessibilityTextSizes() {
        for textSize: DynamicTypeSize in [.xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
                                          .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5] {
            let host = UIHostingController(rootView: TunerScreenContent {
                Color.clear.frame(height: 300)
            } strings: {
                Color.clear.frame(height: 340)
            }.environment(\.dynamicTypeSize, textSize))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            #expect(containsScrollView(host.view) == textSize.isAccessibilitySize)
            window.isHidden = true
        }
    }

    @MainActor
    private func containsScrollView(_ view: UIView) -> Bool {
        view is UIScrollView || view.subviews.contains(where: containsScrollView)
    }

    @Test func artworkGrowsOnlyWhereThereIsAnIPadsWidth() {
        #expect(TunerPresentation.dialScale(width: 408, height: 900) == 1)
        #expect(TunerPresentation.dialScale(width: 802, height: 900) == 1.6)
        #expect(TunerPresentation.headstockScale(width: 802, height: 300) == 1.25)
        for (width, height) in [(744.0, 980.0), (834, 1050), (1210, 700), (1376, 900)] {
            let sizing = TunerPresentation.screenSizing(availableHeight: height, availableWidth: width,
                heroChromeHeight: 130, stringsChromeHeight: 100)
            #expect(sizing.dialHeight >= 200)
            #expect(sizing.heroHeight + sizing.stringsHeight <= height + 0.001)
        }
    }

    @Test func calibrationIsNoticedOnlyWhenItIsNotStandard() {
        #expect(TunerPresentation.calibrationNotice(a4: 440) == nil)
        #expect(TunerPresentation.calibrationNotice(a4: 432) == "A4 432")
    }

    @Test func voiceOverHearsEachGuidedStringCompleted() {
        let targets = Tuning.resolve(instrument: .ukulele, tuningId: "high-g", customMidi: [], mode: .guided, a4: 440).targets
        func message(_ old: [Bool], _ new: [Bool], _ next: Int) -> String? {
            TunerPresentation.guidedAnnouncement(from: old, to: new, targets: targets, nextIndex: next)
        }
        #expect(message([false, false, false, false], [true, false, false, false], 1) == "String 4 tuned. Next, string 3, C4")
        #expect(message([true, true, true, false], [true, true, true, true], 3) == "All strings tuned")
        #expect(message([true, false, false, false], [false, false, false, false], 0) == nil)
        #expect(message([], [true, false, false, false], 1) == nil)
    }

    @Test func dialFitsBothDimensions() {
        #expect(TunerPresentation.dialScale(width: 358, height: 200) == 1)
        #expect(TunerPresentation.dialScale(width: 358, height: 120) == 0.6)
        #expect(TunerPresentation.dialScale(width: 179, height: 200) == 0.5)
        #expect(TunerPresentation.dialScale(width: 500, height: 500) == 1)
        #expect(TunerPresentation.dialScale(width: 0, height: 0) == 0)
    }

    @Test func neckUsesAvailableSpaceOnSmallAndTallPhones() {
        for (nutY, modeSwitchTop) in [(543.6, 619.0), (682.0, 762.0)] {
            let length = TunerPresentation.neckLength(nutY: nutY, modeSwitchTop: modeSwitchTop)
            #expect(length >= 0)
            #expect(length <= modeSwitchTop - nutY)
            #expect(nutY + length == modeSwitchTop)
        }
        #expect(TunerPresentation.neckLength(nutY: 619, modeSwitchTop: 619) == 0)
        #expect(TunerPresentation.neckLength(nutY: 650, modeSwitchTop: 619) == 0)
    }

    @Test func headstockFitsBothDimensionsWithoutScalingItsButtons() {
        #expect(TunerPresentation.headstockScale(width: 358, height: 240) == 1)
        #expect(TunerPresentation.headstockScale(width: 358, height: 180) == 0.75)
        #expect(TunerPresentation.headstockScale(width: 179, height: 240) == 0.5)
        #expect(TunerPresentation.headstockScale(width: 500, height: 500) == 1)
        #expect(TunerPresentation.headstockScale(width: 0, height: 0) == 0)
    }
}
