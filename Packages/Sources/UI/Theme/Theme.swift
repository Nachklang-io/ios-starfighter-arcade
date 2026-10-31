import Games
import SwiftUI

/// Original neon palette per game. Purely the app's own design; no arcade artwork.
public struct GameTheme: Sendable {
    public let primary: Color
    public let secondary: Color
    public let glow: Color

    public static func of(_ id: GameID) -> GameTheme {
        switch id {
        case .galaga: GameTheme(primary: Color(red: 0.25, green: 0.95, blue: 1.0),
                                secondary: Color(red: 1.0, green: 0.25, blue: 0.65),
                                glow: Color(red: 0.2, green: 0.6, blue: 1.0))
        case .galaga3a: GameTheme(primary: Color(red: 1.0, green: 0.72, blue: 0.2),
                                  secondary: Color(red: 0.62, green: 0.38, blue: 1.0),
                                  glow: Color(red: 1.0, green: 0.45, blue: 0.15))
        case .galaga88: GameTheme(primary: Color(red: 0.55, green: 1.0, blue: 0.35),
                                  secondary: Color(red: 0.25, green: 0.55, blue: 1.0),
                                  glow: Color(red: 0.2, green: 0.9, blue: 0.6))
        case .arkanoid: GameTheme(primary: Color(red: 1.0, green: 0.38, blue: 0.32),
                                  secondary: Color(red: 0.3, green: 0.8, blue: 1.0),
                                  glow: Color(red: 1.0, green: 0.2, blue: 0.3))
        case .arkanoid2: GameTheme(primary: Color(red: 0.72, green: 0.5, blue: 1.0),
                                   secondary: Color(red: 1.0, green: 0.8, blue: 0.3),
                                   glow: Color(red: 0.55, green: 0.3, blue: 1.0))
        case .outrun: GameTheme(primary: Color(red: 1.0, green: 0.45, blue: 0.75),
                                secondary: Color(red: 1.0, green: 0.78, blue: 0.2),
                                glow: Color(red: 1.0, green: 0.5, blue: 0.2))
        case .marble: GameTheme(primary: Color(red: 0.4, green: 0.92, blue: 0.72),
                                secondary: Color(red: 1.0, green: 0.55, blue: 0.3),
                                glow: Color(red: 0.2, green: 0.7, blue: 0.9))
        }
    }
}

enum Palette {
    static let background = Color(red: 0.02, green: 0.02, blue: 0.06)
    static let panel = Color(red: 0.06, green: 0.06, blue: 0.14)
}
