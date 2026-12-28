// Draws the app icon: the headstock from the tuner screen, with one string in tune.
//
//     make icon
//
// Writes the standard and tinted 1024 px images into the asset catalog's icon set.
import AppKit

struct Palette {
    let backgroundTop, backgroundBottom, wood, peg, post, string: UInt32
}

let icons: [(name: String, palette: Palette)] = [
    // The standard icon and the dark one: the app is dark always, and so is its icon.
    ("AppIcon", Palette(backgroundTop: 0x141415, backgroundBottom: 0x000000,
                        wood: 0x3A3A3C, peg: 0x7C7C82, post: 0x7C7C82, string: 0x30D158)),
    // iOS colours this one itself, from its brightness alone.
    ("AppIcon-Tinted", Palette(backgroundTop: 0x000000, backgroundBottom: 0x000000,
                               wood: 0x4A4A4A, peg: 0x8C8C8C, post: 0x8C8C8C, string: 0xFFFFFF))
]

let side: CGFloat = 1024
let centre = side / 2
let pegRows: [CGFloat] = [276, 456, 636]

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func dot(_ context: CGContext, x: CGFloat, y: CGFloat, radius: CGFloat) {
    context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

func draw(_ palette: Palette, in context: CGContext) {
    let background = CGGradient(colorsSpace: nil, colors: [color(palette.backgroundTop), color(palette.backgroundBottom)] as CFArray,
                                locations: [0, 1])!
    context.drawLinearGradient(background, start: .zero, end: CGPoint(x: 0, y: side), options: [])

    // Tuning pegs, three a side.
    context.setFillColor(color(palette.peg))
    for y in pegRows {
        for direction in [-1.0, 1.0] as [CGFloat] {
            let peg = CGRect(x: centre + direction * 318 - 60, y: y - 58, width: 120, height: 116)
            context.addPath(CGPath(roundedRect: peg, cornerWidth: 36, cornerHeight: 36, transform: nil))
            context.fillPath()
            context.fill(CGRect(x: centre + direction * 235 - 40, y: y - 17, width: 80, height: 34))
        }
    }

    // Headstock, narrowing into a neck that runs off the bottom edge.
    let half: CGFloat = 204, neck: CGFloat = 112, top: CGFloat = 142, corner: CGFloat = 96
    let wood = CGMutablePath()
    wood.move(to: CGPoint(x: centre - neck, y: side + 40))
    wood.addLine(to: CGPoint(x: centre - neck, y: 876))
    wood.addLine(to: CGPoint(x: centre - half, y: 784))
    wood.addArc(tangent1End: CGPoint(x: centre - half, y: top), tangent2End: CGPoint(x: centre, y: top), radius: corner)
    wood.addArc(tangent1End: CGPoint(x: centre + half, y: top), tangent2End: CGPoint(x: centre + half, y: 784), radius: corner)
    wood.addLine(to: CGPoint(x: centre + half, y: 784))
    wood.addLine(to: CGPoint(x: centre + neck, y: 876))
    wood.addLine(to: CGPoint(x: centre + neck, y: side + 40))
    wood.closeSubpath()
    context.setFillColor(color(palette.wood))
    context.setStrokeColor(color(palette.wood))
    context.setLineWidth(20)
    context.setLineJoin(.round)
    context.addPath(wood)
    context.drawPath(using: .fillStroke)

    let postOffset: CGFloat = 142
    context.setFillColor(color(palette.post))
    for y in pegRows {
        dot(context, x: centre - postOffset, y: y, radius: 20)
        dot(context, x: centre + postOffset, y: y, radius: 20)
    }

    // The one string that is in tune.
    let start = CGPoint(x: centre - postOffset, y: pegRows[0])
    context.setStrokeColor(color(palette.string))
    context.setFillColor(color(palette.string))
    context.setLineWidth(36)
    context.setLineCap(.round)
    context.addLines(between: [start, CGPoint(x: centre, y: 784), CGPoint(x: centre, y: side + 40)])
    context.strokePath()
    dot(context, x: start.x, y: start.y, radius: 42)
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for icon in icons {
    // No alpha channel: the App Store rejects an icon that has one.
    let context = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.translateBy(x: 0, y: side)
    context.scaleBy(x: 1, y: -1)
    draw(icon.palette, in: context)
    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: folder.appendingPathComponent(icon.name + ".png"))
}
