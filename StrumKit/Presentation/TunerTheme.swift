import SwiftUI

/// Dark-only semantic palette shared by the tuner and its controls.
enum TunerTheme {
    static let background = color(hex: 0x000000)
    static let surface = color(hex: 0x1C1C1E)
    static let surfaceElevated = color(hex: 0x2C2C2E)
    static let label = Color.white
    static let secondaryLabel = color(hex: 0xA1A1A8)
    static let tertiaryLabel = color(hex: 0x5A5A5F)
    static let tick = color(hex: 0x48484A)
    static let separator = color(hex: 0x38383A)
    static let inTune = color(hex: 0x30D158)
    static let inTuneDim = color(hex: 0x1E6B33)
    static let offPitch = color(hex: 0xFF9F0A)

    static func color(_ role: TunerPresentation.DialColor) -> Color {
        switch role {
        case .label: label
        case .secondary: secondaryLabel
        case .tertiary: tertiaryLabel
        case .inTune: inTune
        case .inTuneDim: inTuneDim
        case .offPitch: offPitch
        case .tick: tick
        }
    }

    private static func color(hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }
}
