import SwiftUI

/// Geometry transcribed from the approved 150 × 320 headstock drawings.
struct HeadstockDrawing: View {
    let count: Int
    let selectedIndex: Int?
    let isConfirmed: Bool

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 150
            let neckEnd = scale > 0 ? max(212, size.height / scale) : 212
            context.scaleBy(x: scale, y: scale)
            if count == 6 {
                context.fill(Path(roundedRect: CGRect(x: 4, y: 28, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 18.0, y: 36.0))
                    p.addLine(to: CGPoint(x: 26.0, y: 36.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 132, y: 28, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 124.0, y: 36.0))
                    p.addLine(to: CGPoint(x: 132.0, y: 36.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 4, y: 100, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 18.0, y: 108.0))
                    p.addLine(to: CGPoint(x: 26.0, y: 108.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 132, y: 100, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 124.0, y: 108.0))
                    p.addLine(to: CGPoint(x: 132.0, y: 108.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 4, y: 172, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 18.0, y: 180.0))
                    p.addLine(to: CGPoint(x: 26.0, y: 180.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 132, y: 172, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 124.0, y: 180.0))
                    p.addLine(to: CGPoint(x: 132.0, y: 180.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 44.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 44.0, y: 212.0))
                    p.addLine(to: CGPoint(x: 26.0, y: 196.0))
                    p.addLine(to: CGPoint(x: 26.0, y: 30.0))
                    p.addQuadCurve(to: CGPoint(x: 46.0, y: 10.0), control: CGPoint(x: 26.0, y: 10.0))
                    p.addLine(to: CGPoint(x: 104.0, y: 10.0))
                    p.addQuadCurve(to: CGPoint(x: 124.0, y: 30.0), control: CGPoint(x: 124.0, y: 10.0))
                    p.addLine(to: CGPoint(x: 124.0, y: 196.0))
                    p.addLine(to: CGPoint(x: 106.0, y: 212.0))
                    p.addLine(to: CGPoint(x: 106.0, y: neckEnd))
                    p.closeSubpath()
                    context.fill(p, with: .color(TunerTheme.surface))
                    context.stroke(p, with: .color(TunerTheme.separator), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 44, y: 206, width: 62, height: 6), cornerRadius: 2), with: .color(TunerTheme.secondaryLabel))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 50.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 50.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 46.0, y: 180.0))
                    context.stroke(p, with: .color(lineColor(0)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 61.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 61.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 46.0, y: 108.0))
                    context.stroke(p, with: .color(lineColor(1)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 72.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 72.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 46.0, y: 36.0))
                    context.stroke(p, with: .color(lineColor(2)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 78.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 78.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 104.0, y: 36.0))
                    context.stroke(p, with: .color(lineColor(3)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 89.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 89.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 104.0, y: 108.0))
                    context.stroke(p, with: .color(lineColor(4)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 100.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 100.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 104.0, y: 180.0))
                    context.stroke(p, with: .color(lineColor(5)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(ellipseIn: CGRect(x: 41, y: 175, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 41, y: 103, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 41, y: 31, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 99, y: 31, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 99, y: 103, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 99, y: 175, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
            } else if count == 4 {
                context.fill(Path(roundedRect: CGRect(x: 12, y: 64, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 26.0, y: 72.0))
                    p.addLine(to: CGPoint(x: 34.0, y: 72.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 124, y: 64, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 116.0, y: 72.0))
                    p.addLine(to: CGPoint(x: 124.0, y: 72.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 12, y: 152, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 26.0, y: 160.0))
                    p.addLine(to: CGPoint(x: 34.0, y: 160.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 124, y: 152, width: 14, height: 16), cornerRadius: 4), with: .color(TunerTheme.surfaceElevated))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 116.0, y: 160.0))
                    p.addLine(to: CGPoint(x: 124.0, y: 160.0))
                    context.stroke(p, with: .color(TunerTheme.tick), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 50.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 50.0, y: 212.0))
                    p.addLine(to: CGPoint(x: 34.0, y: 198.0))
                    p.addLine(to: CGPoint(x: 34.0, y: 44.0))
                    p.addQuadCurve(to: CGPoint(x: 56.0, y: 22.0), control: CGPoint(x: 34.0, y: 22.0))
                    p.addLine(to: CGPoint(x: 94.0, y: 22.0))
                    p.addQuadCurve(to: CGPoint(x: 116.0, y: 44.0), control: CGPoint(x: 116.0, y: 22.0))
                    p.addLine(to: CGPoint(x: 116.0, y: 198.0))
                    p.addLine(to: CGPoint(x: 100.0, y: 212.0))
                    p.addLine(to: CGPoint(x: 100.0, y: neckEnd))
                    p.closeSubpath()
                    context.fill(p, with: .color(TunerTheme.surface))
                    context.stroke(p, with: .color(TunerTheme.separator), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(roundedRect: CGRect(x: 50, y: 206, width: 50, height: 6), cornerRadius: 2), with: .color(TunerTheme.secondaryLabel))
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 57.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 57.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 52.0, y: 160.0))
                    context.stroke(p, with: .color(lineColor(0)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 69.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 69.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 52.0, y: 72.0))
                    context.stroke(p, with: .color(lineColor(1)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 81.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 81.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 98.0, y: 72.0))
                    context.stroke(p, with: .color(lineColor(2)), style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                }
                do {
                    var p = Path()
                    p.move(to: CGPoint(x: 93.0, y: neckEnd))
                    p.addLine(to: CGPoint(x: 93.0, y: 209.0))
                    p.addLine(to: CGPoint(x: 98.0, y: 160.0))
                    context.stroke(p, with: .color(lineColor(3)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                context.fill(Path(ellipseIn: CGRect(x: 47, y: 155, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 47, y: 67, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 93, y: 67, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
                context.fill(Path(ellipseIn: CGRect(x: 93, y: 155, width: 10, height: 10)), with: .color(TunerTheme.secondaryLabel))
            }
        }
    }

    private func lineColor(_ index: Int) -> Color {
        selectedIndex == index ? (isConfirmed ? TunerTheme.inTune : TunerTheme.label) : TunerTheme.tick
    }
}
