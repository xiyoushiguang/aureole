import SwiftUI
import AureoleCore

/// Each provider wears the colours of its own app's icon, so it is known at a glance: Claude's orange, Codex's
/// blue cloud, Google's four colours (Antigravity, Gemini).
enum Theme {
    static let claude = Color(red: 0.87, green: 0.49, blue: 0.36)
    /// Codex's app icon is a blue cloud (#3B52FF to #B5A3FF). (Until 0.9 it was ChatGPT's old teal.)
    static let codex = Color(hex: 0x6E8FFF)
    static let amber = Color(red: 1.00, green: 0.73, blue: 0.32)
    static let red = Color(red: 1.00, green: 0.38, blue: 0.36)
    /// A session finished a task you have not looked at. White: blue is Codex's.
    static let done = Color(hex: 0xEEF1F7)
    /// Lanes reported by scripts.
    static let task = Color(red: 0.72, green: 0.62, blue: 1.00)
    static let dim = Color.white.opacity(0.42)
    static let faint = Color.white.opacity(0.22)

    /// Google's (Gemini CLI, Antigravity) where one colour has to do: text, the spend chart.
    static let gemini = Color(hex: 0x4CC47A)
    /// Google's four colours, for marks that can carry them all (dots, keys, lanes).
    static let googleStops: [Color] = [Color(hex: 0x4285F4), Color(hex: 0x34A853), Color(hex: 0xFBBC05), Color(hex: 0xEA4335)]

    /// A provider drawn in several colours, or nil for one colour (`accent`).
    static func stops(_ p: ProviderID) -> [Color]? {
        switch p {
        case .gemini, .antigravity: return googleStops
        default: return nil
        }
    }
    static let opencode = Color(hex: 0xB8C4D6)

    static func accent(_ p: ProviderID) -> Color {
        switch p {
        case .claude: return claude
        case .codex: return codex
        // Google's colour in Aureole, as for Gemini CLI.
        case .antigravity: return gemini
        case .task: return task
        case .gemini: return gemini
        case .opencode: return opencode
        }
    }

    /// Colour for a window given how much is used and whether it is ahead of the clock.
    static func state(for window: UsageWindow, accent: Color) -> Color {
        if window.usedPercent >= 95 { return red }
        if window.usedPercent >= 80 { return amber }
        // Ahead of the clock only matters once there is something at stake; early bursts are normal.
        if window.usedPercent >= 35, let delta = window.paceDelta(), delta > 15 { return amber }
        return accent
    }

    static let mono = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
}

/// A provider's dot: its colour, or Google's four colours turning round it.
struct ProviderMark: View {
    let provider: ProviderID
    var size: CGFloat = 6

    var body: some View {
        if let stops = Theme.stops(provider) {
            Circle().fill(AngularGradient(colors: stops + [stops[0]], center: .center)).frame(width: size, height: size)
        } else {
            Circle().fill(Theme.accent(provider)).frame(width: size, height: size)
        }
    }
}
