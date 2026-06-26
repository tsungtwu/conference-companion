import SwiftUI

// MARK: - Color from hex

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// MARK: - Theme (dark, modern — Linear/Raycast/NVIDIA-green派)

enum Theme {
    // Surfaces
    static let base       = Color(hex: 0x0B0C0E)   // near-black background
    static let surface1   = Color(hex: 0x15171A)   // cards
    static let surface2   = Color(hex: 0x1C1F23)   // popovers / elevated
    static let surface3   = Color(hex: 0x24282D)   // hover / pressed

    // Hairline borders
    static let border     = Color.white.opacity(0.08)
    static let borderStrong = Color.white.opacity(0.14)

    // Text
    static let text1      = Color(hex: 0xF2F3F5)
    static let text2      = Color(hex: 0x9BA1A8)
    static let text3      = Color(hex: 0x5C626B)

    // Brand / semantic — neutral indigo (brand-agnostic; works for any conference/meeting)
    static let accent     = Color(hex: 0x6366F1)   // indigo
    static let accentSoft = Color(hex: 0x6366F1, alpha: 0.18)
    static let rec        = Color(hex: 0xFF453A)   // recording red
    static let success    = Color(hex: 0x30D158)
    static let warning    = Color(hex: 0xFFD60A)
    static let info       = Color(hex: 0x0A84FF)
}

// MARK: - Spacing & radius scale

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let control: CGFloat = 4
    static let card: CGFloat = 6
    static let panel: CGFloat = 7
}

// MARK: - Reusable card surface

struct CardSurface: ViewModifier {
    var padding: CGFloat = Space.l
    var fill: Color = Theme.surface1
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = Space.l, fill: Color = Theme.surface1) -> some View {
        modifier(CardSurface(padding: padding, fill: fill))
    }
}

// MARK: - Section header label

struct SectionLabel: View {
    let text: LocalizedStringKey
    var systemImage: String? = nil
    var body: some View {
        HStack(spacing: Space.xs) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text).textCase(.uppercase)
        }
        .font(.system(size: 11, weight: .semibold))
        .tracking(0.6)
        .foregroundStyle(Theme.text3)
    }
}

// MARK: - Time formatting helpers

enum TimeFmt {
    /// 00:14:32 style
    static func clock(_ t: TimeInterval) -> String {
        guard t.isFinite, t >= 0 else { return "00:00" }
        let total = Int(t)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
