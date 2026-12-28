import SwiftUI

/// Geometry follows the approved 358 × 200 dial; all display policy is pure presentation data.
struct TunerDialView: View {
    let dial: TunerPresentation.Dial
    var targets: [StringTarget] = []
    var mode: TunerMode = .chromatic
    var dialHeight: CGFloat = 200
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .caption) private var directionFontSize = 12.0
    @ScaledMetric(relativeTo: .footnote) private var frequencyFontSize = 13.0
    @ScaledMetric(relativeTo: .title2) private var phoneGuidanceFontSize = 26.0
    /// Larger beside an iPad's larger dial, which is read from further away.
    private var guidanceFontSize: Double { phoneGuidanceFontSize * (horizontalSizeClass == .regular ? 1.3 : 1) }

    var body: some View {
        TunerArtworkLayout(artworkIndex: 0, artworkHeight: dialHeight, spacing: 10) {
            GeometryReader { geometry in
                let scale = TunerPresentation.dialScale(width: geometry.size.width, height: geometry.size.height)
                ZStack(alignment: .topLeading) {
                    ForEach(dial.ticks, id: \.cents) { tick in
                        Capsule()
                            .fill(TunerTheme.color(tick.color))
                            .frame(width: 3, height: tick.length)
                            .frame(width: 3, height: 175, alignment: .top)
                            .rotationEffect(.degrees(tick.angle), anchor: .bottom)
                            .position(x: 179, y: 112.5)
                    }
                    Capsule()
                        .fill(TunerTheme.color(dial.stateColor))
                        .frame(width: 5, height: 58)
                        .frame(width: 5, height: 187, alignment: .top)
                        .rotationEffect(.degrees(dial.needleAngle), anchor: .bottom)
                        .position(x: 179, y: 106.5)
                        .opacity(dial.needleVisible ? dial.opacity : 0)
                        .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0), value: dial.needleAngle)
                    HStack(alignment: .top, spacing: 2) {
                        Text(dial.noteName)
                            .font(.system(size: 104, weight: .bold, design: .rounded))
                            // The dash has no neighbour to be tightened against, and is clipped by it.
                            .tracking(dial.noteName == "–" ? 0 : -2)
                        Text(dial.octave)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .padding(.top, 12)
                    }
                    .foregroundStyle(TunerTheme.color(dial.noteColor))
                    .opacity(dial.opacity)
                    .frame(width: 358, height: 112, alignment: .bottom)
                    .offset(y: 88)
                }
                .frame(width: 358, height: 200)
                .scaleEffect(scale, anchor: .top)
                .frame(width: geometry.size.width, alignment: .top)
                .overlay(alignment: .top) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        directionLabels(mode: directionLabelMode(scale: scale))
                            .frame(width: 282 * scale)
                            .offset(y: 152 * scale)
                    }
                }
            }

            if dynamicTypeSize.isAccessibilitySize { directionLabels(mode: .full) }

            Text(dial.centsText)
                .font(.title3.weight(.medium).monospacedDigit())
                .foregroundStyle(TunerTheme.secondaryLabel)
                .opacity(dial.opacity)
            HStack(spacing: 8) {
                if let icon = dial.icon { Image(systemName: icon) }
                Text(dial.guidance)
            }
            .font(.system(size: max(11, guidanceFontSize), weight: .bold))
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(TunerPresentation.minimumTextScale(fontSize: guidanceFontSize, preferredScale: 0.65))
            .foregroundStyle(TunerTheme.color(dial.guidanceColor))
            .multilineTextAlignment(.center)
            .opacity(dial.opacity)
            Text(dial.hzText)
                .font(.system(size: max(11, frequencyFontSize)).monospacedDigit())
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(TunerPresentation.minimumTextScale(fontSize: frequencyFontSize, preferredScale: 0.8))
                .truncationMode(.middle)
                .foregroundStyle(TunerTheme.secondaryLabel)
                .multilineTextAlignment(.center)
                .opacity(dial.opacity)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tuner dial")
        .accessibilityValue(dial.accessibilityValue)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func directionLabelMode(scale: Double) -> TunerPresentation.DirectionLabelMode {
        TunerPresentation.DirectionLabelMetrics(targets: targets, mode: mode,
                                               labelFontSize: directionFontSize).mode(scale: scale)
    }

    private func directionLabels(mode: TunerPresentation.DirectionLabelMode) -> some View {
        HStack {
            if mode != .hidden {
                Text(mode == .full ? "♭ Flat" : "♭")
                Spacer()
                Text(mode == .full ? "Sharp ♯" : "♯")
            }
        }
        .font(.system(size: directionFontSize, weight: .semibold))
        .foregroundStyle(TunerTheme.secondaryLabel)
    }
}
