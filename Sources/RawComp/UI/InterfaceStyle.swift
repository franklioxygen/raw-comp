import AppKit
import SwiftUI

enum InterfaceStyle {
    /// Neutral gray around the images, so the surroundings don't tint how colors are judged.
    static let canvas = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(white: isDark ? 0.11 : 0.80, alpha: 1)
    })

    static let barHeight: CGFloat = 36
}

/// Borderless button with a hover state, used in the bars around the canvas.
struct BarButtonStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        BarButtonBody(configuration: configuration, isSelected: isSelected)
    }

    private struct BarButtonBody: View {
        let configuration: Configuration
        let isSelected: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .padding(.horizontal, 7)
                .frame(minWidth: 26, minHeight: 24)
                .background(background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { isHovering = $0 }
        }

        private var background: Color {
            if isSelected {
                return Color.accentColor.opacity(0.18)
            }
            return Color.primary.opacity(configuration.isPressed ? 0.16 : (isHovering && isEnabled ? 0.08 : 0))
        }
    }
}
