import SwiftUI

struct HeadstockArtworkBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct TunerScreenContent<Hero: View, Strings: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var showsProblem = false
    var stringCount = 6
    @ViewBuilder var hero: Hero
    @ViewBuilder var strings: Strings

    var body: some View {
        GeometryReader { geometry in
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    VStack(spacing: 24) {
                        hero
                        strings
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: geometry.size.height)
                }
            } else {
                TunerScreenLayout(showsProblem: showsProblem, stringCount: stringCount) {
                    hero
                    strings
                }
            }
        }
    }
}

struct TunerScreenLayout: Layout {
    var showsProblem = false
    var stringCount = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 390
        let ideal = ProposedViewSize(width: width, height: nil)
        let height = subviews.map { $0.sizeThatFits(ideal).height }.reduce(0, +)
        return CGSize(width: width, height: proposal.height ?? height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else {
            assertionFailure("TunerScreenLayout requires exactly two subviews")
            return
        }
        let ideal = ProposedViewSize(width: bounds.width, height: nil)
        let hero = subviews[0].sizeThatFits(ideal)
        let strings = subviews[1].sizeThatFits(ideal)
        let sizing = TunerPresentation.screenSizing(
            availableHeight: bounds.height, availableWidth: bounds.width,
            heroChromeHeight: hero.height - (showsProblem ? 0 : 200),
            stringsChromeHeight: strings.height - 240, showsProblem: showsProblem, stringCount: stringCount)
        subviews[0].place(at: CGPoint(x: bounds.midX, y: bounds.minY + sizing.heroSpace / 2),
                          anchor: .center, proposal: .init(width: bounds.width, height: sizing.heroHeight))
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.minY + sizing.heroSpace),
                          anchor: .top, proposal: .init(width: bounds.width, height: sizing.stringsHeight))
    }
}

struct TunerArtworkLayout: Layout {
    let artworkIndex: Int
    let artworkHeight: CGFloat
    let spacing: CGFloat

    private func sizes(width: CGFloat?, subviews: Subviews) -> [CGSize] {
        subviews.enumerated().map { index, subview in
            index == artworkIndex ? CGSize(width: width ?? 358, height: artworkHeight)
                : subview.sizeThatFits(.init(width: width, height: nil))
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = sizes(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                      height: proposal.height ?? sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var sizes = sizes(width: bounds.width, subviews: subviews)
        let chromeHeight = sizes.enumerated().filter { $0.offset != artworkIndex }.map { $0.element.height }.reduce(0, +)
            + spacing * CGFloat(max(0, sizes.count - 1))
        sizes[artworkIndex].height = max(0, bounds.height - chromeHeight)
        var nextY = bounds.minY
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.midX, y: nextY), anchor: .top,
                          proposal: .init(width: bounds.width, height: sizes[index].height))
            nextY += sizes[index].height + spacing
        }
    }
}
