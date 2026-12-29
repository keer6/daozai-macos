import SwiftUI
import AppKit
import DaozaiCore

public enum DaozaiColors {
    public static let red = Color(red: 242/255, green: 48/255, blue: 70/255)
    public static let redTop = Color(red: 253/255, green: 104/255, blue: 92/255)
    public static let blue = Color(red: 62/255, green: 172/255, blue: 248/255)
    public static let link = Color(red: 10/255, green: 132/255, blue: 255/255)
    public static let cyan = Color(red: 102/255, green: 219/255, blue: 255/255)
    public static let green = Color(red: 48/255, green: 209/255, blue: 88/255)
    public static let sitGreen = Color(red: 70/255, green: 200/255, blue: 125/255)
    public static let yellow = Color(red: 255/255, green: 196/255, blue: 61/255)
    public static let orange = Color(red: 255/255, green: 138/255, blue: 61/255)
    public static let purple = Color(red: 162/255, green: 136/255, blue: 255/255)
    public static let mint = Color(red: 103/255, green: 233/255, blue: 208/255)

    public static func fromHex(_ hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    public static func accent(for page: IslandPage) -> Color {
        switch page {
        case .music: return Color(red: 250/255, green: 88/255, blue: 106/255)
        case .focus: return redTop
        case .health: return blue
        case .shelf: return purple
        case .todo: return green
        case .calendar: return blue
        case .weather: return cyan
        case .timeIsland: return yellow
        case .performance: return mint
        case .wireless: return cyan
        case .aiQuota: return purple
        case .mail: return blue
        case .workbench: return yellow
        case .toolbox: return cyan
        }
    }
}

public struct SkinPalette {
    public let skin: IslandSkin
    public let isLight: Bool
    public let primaryText: Color
    public let secondaryText: Color
    public let dimText: Color
    public let cardBackground: Color
    public let buttonBackground: Color
    public let buttonHover: Color
    public let trackBackground: Color
    public let strokeBorder: Color
    public let petInk: Color

    public init(skin: IslandSkin) {
        self.skin = skin
        self.isLight = skin.isLight
        switch skin {
        case .classicBlack:
            primaryText = .white
            secondaryText = Color(red: 178/255, green: 178/255, blue: 186/255)
            dimText = Color(red: 142/255, green: 142/255, blue: 153/255)
            cardBackground = Color(red: 22/255, green: 22/255, blue: 25/255)
            buttonBackground = Color(red: 40/255, green: 40/255, blue: 44/255)
            buttonHover = Color(red: 56/255, green: 56/255, blue: 62/255)
            trackBackground = Color(red: 36/255, green: 36/255, blue: 40/255)
            strokeBorder = Color.white.opacity(0.08)
            petInk = .white

        case .cream:
            primaryText = Color(red: 36/255, green: 31/255, blue: 27/255)
            secondaryText = Color(red: 108/255, green: 98/255, blue: 90/255)
            dimText = Color(red: 144/255, green: 134/255, blue: 124/255)
            cardBackground = Color(red: 240/255, green: 233/255, blue: 221/255)
            buttonBackground = Color(red: 228/255, green: 220/255, blue: 207/255)
            buttonHover = Color(red: 218/255, green: 209/255, blue: 194/255)
            trackBackground = Color(red: 222/255, green: 214/255, blue: 201/255)
            strokeBorder = Color.black.opacity(0.08)
            petInk = Color(red: 42/255, green: 36/255, blue: 32/255)

        case .frostedLight:
            primaryText = Color(red: 24/255, green: 24/255, blue: 28/255)
            secondaryText = Color(red: 72/255, green: 72/255, blue: 80/255)
            dimText = Color(red: 112/255, green: 112/255, blue: 122/255)
            cardBackground = Color.white.opacity(0.45)
            buttonBackground = Color.black.opacity(0.08)
            buttonHover = Color.black.opacity(0.14)
            trackBackground = Color.black.opacity(0.10)
            strokeBorder = Color.white.opacity(0.65)
            petInk = Color(red: 28/255, green: 28/255, blue: 34/255)

        case .frostedDark:
            primaryText = .white
            secondaryText = Color.white.opacity(0.76)
            dimText = Color.white.opacity(0.54)
            cardBackground = Color.white.opacity(0.09)
            buttonBackground = Color.white.opacity(0.14)
            buttonHover = Color.white.opacity(0.22)
            trackBackground = Color.white.opacity(0.12)
            strokeBorder = Color.white.opacity(0.18)
            petInk = .white

        case .liquidGlass:
            primaryText = .white
            secondaryText = Color.white.opacity(0.82)
            dimText = Color.white.opacity(0.58)
            cardBackground = Color.black.opacity(0.24)
            buttonBackground = Color.white.opacity(0.16)
            buttonHover = Color.white.opacity(0.26)
            trackBackground = Color.white.opacity(0.16)
            strokeBorder = Color.white.opacity(0.32)
            petInk = .white

        case .floatingCloud:
            primaryText = .white
            secondaryText = Color.white.opacity(0.78)
            dimText = Color.white.opacity(0.56)
            cardBackground = Color.white.opacity(0.10)
            buttonBackground = Color.white.opacity(0.15)
            buttonHover = Color.white.opacity(0.24)
            trackBackground = Color.white.opacity(0.14)
            strokeBorder = Color.white.opacity(0.22)
            petInk = .white

        case .snowfall:
            primaryText = Color(red: 244/255, green: 248/255, blue: 1.0)
            secondaryText = Color(red: 194/255, green: 210/255, blue: 234/255)
            dimText = Color(red: 146/255, green: 168/255, blue: 198/255)
            cardBackground = Color(red: 20/255, green: 30/255, blue: 48/255).opacity(0.62)
            buttonBackground = Color.white.opacity(0.14)
            buttonHover = Color.white.opacity(0.22)
            trackBackground = Color.white.opacity(0.14)
            strokeBorder = Color(red: 196/255, green: 224/255, blue: 1.0).opacity(0.24)
            petInk = Color(red: 244/255, green: 248/255, blue: 1.0)

        case .gentleRain:
            primaryText = Color(red: 238/255, green: 248/255, blue: 248/255)
            secondaryText = Color(red: 176/255, green: 204/255, blue: 210/255)
            dimText = Color(red: 132/255, green: 162/255, blue: 170/255)
            cardBackground = Color(red: 16/255, green: 30/255, blue: 36/255).opacity(0.64)
            buttonBackground = Color.white.opacity(0.13)
            buttonHover = Color.white.opacity(0.21)
            trackBackground = Color.white.opacity(0.13)
            strokeBorder = Color(red: 146/255, green: 218/255, blue: 228/255).opacity(0.22)
            petInk = Color(red: 238/255, green: 248/255, blue: 248/255)
        }
    }
}
