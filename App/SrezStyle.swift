import SwiftUI
import UIKit

enum SrezStyle {
    static let canvas = adaptive(0xD8D0C0, 0x090A0C)
    static let card = adaptive(0xF5EFE4, 0x0F1115)
    static let raised = adaptive(0xECE4D7, 0x15181E)
    static let divider = adaptive(0xB2A894, 0x1C2028)
    static let border = adaptive(0x828A66, 0x282E3A)
    static let oliveBorder = adaptive(0x4A5032, 0x47563F)
    static let olive = adaptive(0x6B724B, 0x9BB88B)
    static let ink = adaptive(0x101620, 0xF5EFE6)
    static let accent = adaptive(0x9C1F2F, 0xF25159)
    static let action = Color(uiColor: rgb(0xA4182A))
    static let selectedInk = adaptive(0xFFFFFF, 0x090A0C)
    static let positive = adaptive(0x08634A, 0x34D399)
    static let danger = adaptive(0x9C1F2F, 0xFB7185)
    static let header = adaptive(0x4A5032, 0x090A0C)
    static let headerInk = adaptive(0xFAF6EE, 0xF5EFE6)
    static let headerDivider = adaptive(0x30361E, 0x1C2028)

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            rgb(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func rgb(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}

extension View {
    func srezPanel(radius: CGFloat = 16, fill: Color = SrezStyle.card, border: Color = SrezStyle.border,
                   lineWidth: CGFloat = 1) -> some View {
        background(fill, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: lineWidth)
                    .allowsHitTesting(false)
            }
    }

    /// Softly dissolves the sides of a horizontal strip, including its frame
    /// and any content that scrolls into the edge.
    func srezEdgeFade(left: CGFloat, right: CGFloat) -> some View {
        mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(0, left))
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(0, right))
            }
        }
    }

    fileprivate func srezPressFeedback(_ pressed: Bool) -> some View {
        modifier(SrezPressFeedback(pressed: pressed))
    }

    func srezField() -> some View {
        font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 12)
            .frame(minHeight: 43)
            .srezPanel(radius: 12, fill: SrezStyle.raised, lineWidth: 2)
    }
}

struct SrezButtonStyle: ButtonStyle {
    var primary = false

    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(primary ? Color.white : SrezStyle.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .srezPanel(radius: 12, fill: primary ? SrezStyle.action : SrezStyle.card,
                       border: primary ? SrezStyle.action : SrezStyle.border)
            .opacity(enabled ? 1 : 0.55)
            .srezPressFeedback(configuration.isPressed)
    }
}

struct SrezPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.srezPressFeedback(configuration.isPressed)
    }
}

private struct SrezPressFeedback: ViewModifier {
    let pressed: Bool

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: Bool { enabled && pressed }

    func body(content: Content) -> some View {
        content
            .scaleEffect(active && !reduceMotion ? 0.97 : 1)
            .opacity(active ? 0.75 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: active ? 0.09 : 0.18), value: active)
            .sensoryFeedback(.impact(weight: .light), trigger: active) { _, active in active }
    }
}

struct SrezReportCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: icon).foregroundStyle(SrezStyle.accent)
                Text(title.uppercased()).foregroundStyle(SrezStyle.ink)
            }
            .font(.system(size: 14, weight: .heavy))
            Divider()
            content.font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .srezPanel(lineWidth: 2)
    }
}
