import SwiftUI

/// One group of adjustments. At rest it is just its name; a dot marks groups that change the
/// images, and the rarely used actions live in a menu.
struct AdjustmentAccordionSection<Content: View>: View {
    let section: AdjustmentSectionID
    let isExpanded: Bool
    let isEnabled: Bool
    let isActive: Bool
    let onToggleExpanded: () -> Void
    let onToggleEnabled: () -> Void
    let onReset: () -> Void
    let onCopySection: () -> Void
    let onPasteSection: () -> Void
    @ViewBuilder var content: () -> Content

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    content()
                }
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 14)
                .opacity(isActive && !isEnabled ? 0.5 : 1)
            }

            Divider()
        }
        .onHover { isHovering = $0 }
        .contextMenu {
            menuItems
        }
    }

    private var header: some View {
        HStack(spacing: 2) {
            Button(action: onToggleExpanded) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 10)

                    L10n.text(section.titleKey)
                        .font(.body.weight(.medium))

                    if isActive {
                        Circle()
                            .fill(isEnabled ? Color.accentColor : Color.secondary)
                            .frame(width: 6, height: 6)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isActive ? L10n.string("inspector.badge.active") : "")

            if isActive {
                Button(action: onToggleEnabled) {
                    Image(systemName: isEnabled ? "eye" : "eye.slash")
                }
                .buttonStyle(BarButtonStyle())
                .help(L10n.string("section.enabled"))
                .accessibilityLabel(L10n.string("section.enabled"))
                .accessibilityAddTraits(isEnabled ? .isSelected : [])

                Button(action: onReset) {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(BarButtonStyle())
                .help(L10n.string("section.reset"))
                .accessibilityLabel(L10n.string("section.reset"))
            }

            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 24)
            .opacity(isHovering || isExpanded ? 1 : 0)
            .help(L10n.string("section.options"))
            .accessibilityLabel(L10n.string("section.options"))
        }
        .font(.callout)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 36)
    }

    @ViewBuilder
    private var menuItems: some View {
        Toggle(L10n.string("section.enabled"), isOn: Binding(get: { isEnabled }, set: { _ in onToggleEnabled() }))
        Divider()
        Button(L10n.string("section.copy"), action: onCopySection)
        Button(L10n.string("section.paste"), action: onPasteSection)
        Divider()
        Button(L10n.string("section.reset"), action: onReset)
            .disabled(!isActive)
    }
}
