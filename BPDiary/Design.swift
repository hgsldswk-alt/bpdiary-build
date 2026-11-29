import SwiftUI
enum Palette {
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        func ui(_ x: UInt32) -> UIColor { UIColor(red: CGFloat((x >> 16) & 255) / 255, green: CGFloat((x >> 8) & 255) / 255, blue: CGFloat(x & 255) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
    static let background = adaptive(0xF7F6F0, 0x111C21)
    static let card = adaptive(0xFFFFFF, 0x1D2B31)
    static let ink = adaptive(0x152B33, 0xF1F5F3)
    static let teal = adaptive(0x075466, 0x9CD6DC)
    static let sub = adaptive(0x5E6E73, 0xB8C7CB)
    static let line = adaptive(0xE7E3D8, 0x41535A)
    static let tealSoft = adaptive(0xE3EEF0, 0x294047)
    static let secondaryLine = adaptive(0x7FA7B0, 0xB4D0D6)
    static let empty = adaptive(0xC5CBCC, 0x6C7C82)
    static let selected = Color(red: 7 / 255, green: 84 / 255, blue: 102 / 255)
    static func grade(_ g: BPGrade) -> Color { [adaptive(0x365C48, 0xB2D1BB), adaptive(0x755311, 0xE5C482), adaptive(0x86422B, 0xE4B39E), adaptive(0x783834, 0xE7B1AD), adaptive(0x783834, 0xE7B1AD), adaptive(0x365C48, 0xB2D1BB)][g.rawValue] }
    static func gradeSoft(_ g: BPGrade) -> Color {
        switch g {
        case .normal, .optimal: return adaptive(0xE4EEE7, 0x293E32)
        case .elevated: return adaptive(0xF5ECD9, 0x413821)
        case .stage1: return adaptive(0xF5E6DE, 0x453229)
        case .stage2, .stage3: return adaptive(0xF3E3E1, 0x452D2C)
        }
    }
}
extension DiaryTheme {
    var accent: Color {
        switch self {
        case .standard: return Palette.teal
        case .ocean: return Palette.adaptive(0x294D80, 0xB4CCF1)
        case .terracotta: return Palette.adaptive(0x873D2C, 0xF2B5A4)
        }
    }
    var background: Color {
        switch self {
        case .standard: return Palette.background
        case .ocean: return Palette.adaptive(0xF0F4FA, 0x151E2E)
        case .terracotta: return Palette.adaptive(0xFAF2ED, 0x281C1A)
        }
    }
    var label: String {
        switch self {
        case .standard: return L.t("默认深青")
        case .ocean: return L.t("海岸蓝")
        case .terracotta: return L.t("陶土红")
        }
    }
}
private struct DiaryThemeKey: EnvironmentKey { static let defaultValue = DiaryTheme.standard }
extension EnvironmentValues {
    var diaryTheme: DiaryTheme {
        get { self[DiaryThemeKey.self] }
        set { self[DiaryThemeKey.self] = newValue }
    }
}
struct LargeButton: ButtonStyle {
    @Environment(\.diaryTheme) private var theme
    var primary = false
    var height: CGFloat = 66
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: height).padding(.horizontal, 12)
            .foregroundStyle(primary ? theme.background : theme.accent)
            .background(primary ? theme.accent : Palette.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.accent, lineWidth: primary ? 0 : 1.5)).opacity(configuration.isPressed ? 0.75 : 1)
    }
}
extension View {
    func card() -> some View { padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Palette.card, in: RoundedRectangle(cornerRadius: 24)) }
}
struct PillButton: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 14).frame(minHeight: 48)
            .foregroundStyle(selected ? Color.white : Palette.teal)
            .background(selected ? Palette.selected : Palette.card, in: Capsule())
            .overlay(Capsule().stroke(selected ? Palette.selected : Palette.line, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
struct SheetFrame<Content: View>: View {
    let title: String
    var close: (() -> Void)? = nil
    var compactClose = false
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.diaryTheme) private var theme
    var body: some View {
        NavigationStack { content().background(theme.background).foregroundStyle(Palette.ink).navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let close { close() } else { dismiss() }
                    } label: {
                        if compactClose { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44) }
                        else { Text(L.t("关闭")).frame(minWidth: 60, minHeight: 60) }
                    }.accessibilityLabel(L.t("关闭")).accessibilityIdentifier("closeSheet")
                }
            } }
    }
}
struct IconTile: View {
    let icon: String
    let tint: Color
    var body: some View {
        Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(tint)
            .frame(width: 40, height: 40).background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}
struct PremiumCardSurface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.line.opacity(0.6)))
            .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
    }
}
