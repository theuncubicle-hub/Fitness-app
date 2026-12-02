import SwiftUI

/// The app's main color. She picks it in More › Theme and colors, separately from the seasonal theme.
enum AccentChoice: String, CaseIterable, Identifiable {
    case teal, forest, ocean, sage, plum, rose, slate, sunset
    var id: String { rawValue }
    var label: String {
        switch self {
        case .teal: return "Deep teal"
        case .forest: return "Forest green"
        case .ocean: return "Ocean blue"
        case .sage: return "Sage green"
        case .plum: return "Plum"
        case .rose: return "Rose"
        case .slate: return "Slate"
        case .sunset: return "Sunset orange"
        }
    }
    /// Light and dark mode shades, both readable on the app's backgrounds.
    var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .teal: return (0x0E7C7B, 0x3FB5B2)
        case .forest: return (0x40594B, 0x7FA38D)
        case .ocean: return (0x2563EB, 0x5B8DF6)
        case .sage: return (0x3F7A57, 0x6FB08A)
        case .plum: return (0x7B4FA8, 0xA886D6)
        case .rose: return (0xC2416B, 0xE77A9C)
        case .slate: return (0x44566B, 0x8EA2B8)
        case .sunset: return (0xE8552F, 0xFF6B47)
        }
    }
    var color: Color {
        let h = hex
        return Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? h.dark : h.light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// App-wide look settings, saved on the phone.
@Observable
final class AppAppearance {
    static let shared = AppAppearance()
    var accent: AccentChoice {
        didSet {
            UserDefaults.standard.set(accent.rawValue, forKey: "accentChoice")
            AppGroup.defaults.set(accent.rawValue, forKey: "accentChoice")
        }
    }
    private init() {
        accent = AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accentChoice") ?? "") ?? .teal
    }
}

extension Color {
    /// The main color she picked (deep teal unless she changes it).
    static var brand: Color { AppAppearance.shared.accent.color }
    static let canvas = Color("Canvas")
    static let card = Color("Card")
    static let cardRaised = Color("CardRaised")
    static let protein = Color("Protein")
    static let carbs = Color("Carbs")
    static let fat = Color("Fat")
    static let positive = Color("Positive")
}

extension Font {
    /// Rounded numerals used for every number in the app.
    static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

enum Metrics {
    static let corner: CGFloat = 22
    static let smallCorner: CGFloat = 14
    static let gutter: CGFloat = 16
}

// MARK: - Card

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }

    /// Standard screen background.
    func screenBackground() -> some View {
        background(Color.canvas.ignoresSafeArea())
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Color.brand
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(tint.opacity(isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var tint: Color = Color.brand
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .background(tint.opacity(0.12), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
}

// MARK: - Haptics

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}
