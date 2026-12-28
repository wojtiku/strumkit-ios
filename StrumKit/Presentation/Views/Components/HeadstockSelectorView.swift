import SwiftUI

/// Native String controls surrounding a decorative, front-facing headstock.
struct HeadstockSelectorView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let targets: [StringTarget]
    let selectedIndex: Int?
    let mode: TunerMode
    let guidedProgress: [Bool]
    let activeToneIndex: Int?
    let isConfirmed: Bool
    let onToggleLock: (Int) -> Void
    let onUnlock: () -> Void
    let onSelectGuided: (Int) -> Void
    let onPlayTone: (Int) -> Void
    let onResetGuided: () -> Void
    var headstockHeight: CGFloat = 240

    private var caption: HeadstockPresentation.Caption {
        HeadstockPresentation.caption(mode: mode,
            selectedNumber: selectedIndex.flatMap { targets.indices.contains($0) ? targets[$0].number : nil },
            progress: guidedProgress, count: targets.count)
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(TunerArtworkLayout(artworkIndex: 1, artworkHeight: headstockHeight, spacing: 4))
        layout {
            HStack(spacing: 10) {
                Text(caption.text)
                    .font(.subheadline)
                    .foregroundStyle(TunerTheme.secondaryLabel)
                    .multilineTextAlignment(.center)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.6)
                if let action = caption.action {
                    Button(action == .unlock ? "Unlock" : "Restart",
                           action: action == .unlock ? onUnlock : onResetGuided)
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .fixedSize()
                }
            }
            .frame(minHeight: 44, maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : 44)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    ForEach(Array(targets.enumerated()), id: \.offset) { index, target in
                        stringButton(index: index, target: target, left: false,
                                     layout: HeadstockPresentation.StringLayout(scale: 1))
                    }
                }
            } else {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let scale = TunerPresentation.headstockScale(width: width, height: geometry.size.height)
                    let layout = HeadstockPresentation.StringLayout(scale: scale)
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(targets.enumerated()), id: \.offset) { index, target in
                            if let position = HeadstockPresentation.position(index: index, count: targets.count) {
                                stringButton(index: index, target: target, left: position.isLeft, layout: layout)
                                    .position(x: width / 2 + (position.isLeft ? -layout.centerOffset : layout.centerOffset),
                                              y: position.centerY * scale)
                            }
                        }
                    }
                    .frame(width: width, height: geometry.size.height)
                    .clipped()
                }
                .anchorPreference(key: HeadstockArtworkBounds.self, value: .bounds) { $0 }
            }

            ZStack {
                if let index = HeadstockPresentation.toneIndex(mode: mode, selectedIndex: selectedIndex, count: targets.count) {
                    Button { onPlayTone(index) } label: {
                        Label(HeadstockPresentation.toneLabel(note: targets[index].note, playing: activeToneIndex == index),
                              systemImage: activeToneIndex == index ? "stop.fill" : "speaker.wave.2")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 44)
                            .multilineTextAlignment(.center)
                            .background(TunerTheme.surfaceElevated, in: Capsule())
                    }
                }
            }
            .frame(minHeight: 48, maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : 48)
        }
        .buttonStyle(.plain)
        .foregroundStyle(TunerTheme.label)
        .padding(.horizontal, 16)
    }

    private func stringButton(index: Int, target: StringTarget, left: Bool, layout: HeadstockPresentation.StringLayout) -> some View {
        let state = HeadstockPresentation.stringState(mode: mode, index: index, selectedIndex: selectedIndex,
            target: target, completed: guidedProgress.indices.contains(index) && guidedProgress[index])
        let selected = state.selected
        let badge = state.badge
        let circleColor = selected ? (isConfirmed ? TunerTheme.inTune : TunerTheme.label) : TunerTheme.surfaceElevated
        return Button {
            switch state.tapAction {
            case .toggleLock: onToggleLock(index)
            case .playTone: onPlayTone(index)
            case .selectGuided: onSelectGuided(index)
            }
        } label: {
            if dynamicTypeSize.isAccessibilitySize {
                HStack {
                    Text("String \(target.number), \(target.note)")
                    Spacer(minLength: 8)
                    if let badge {
                        Image(systemName: badge == .locked ? "lock.fill" : "checkmark")
                    }
                }
                .font(.body)
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? TunerTheme.background : TunerTheme.label)
                .background(circleColor, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            } else {
                HStack(spacing: layout.spacing) {
                    if left && layout.showsNumbers { stringNumber(target.number, layout: layout) }
                    Text(state.noteName)
                        .font(.system(layout.scale > 1.2 ? .title : .title3, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(selected ? TunerTheme.background : TunerTheme.label)
                        .frame(width: layout.circleDiameter, height: layout.circleDiameter)
                        .background(circleColor, in: Circle())
                        .overlay(Circle().stroke(!selected && activeToneIndex == index ? TunerTheme.label : .clear, lineWidth: 2))
                        .overlay(alignment: .topTrailing) {
                            if let badge {
                                Image(systemName: badge == .locked ? "lock.fill" : "checkmark")
                                    .font(.system(size: layout.badgeIconSize, weight: .bold))
                                    .foregroundStyle(badge == .tuned ? TunerTheme.background : TunerTheme.label)
                                    .frame(width: layout.badgeDiameter, height: layout.badgeDiameter)
                                    .background(badge == .tuned ? TunerTheme.inTune : TunerTheme.background, in: Circle())
                                    .offset(x: layout.badgeOffset, y: -layout.badgeOffset)
                            }
                        }
                    if !left && layout.showsNumbers { stringNumber(target.number, layout: layout) }
                }
                .frame(width: layout.width, height: layout.height)
                .contentShape(Rectangle())
            }
        }
        .accessibilityLabel(state.accessibilityLabel)
        .accessibilityHint(state.accessibilityHint)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityValue(activeToneIndex == index ? "Reference tone playing" : "")
    }

    private func stringNumber(_ number: Int, layout: HeadstockPresentation.StringLayout) -> some View {
        Text("\(number)").font((layout.scale > 1.2 ? Font.body : .caption).weight(.medium))
            .lineLimit(1)
            .foregroundStyle(TunerTheme.secondaryLabel).frame(width: layout.numberWidth)
    }
}
