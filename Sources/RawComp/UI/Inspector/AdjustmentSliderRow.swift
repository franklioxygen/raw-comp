import SwiftUI

/// Slider whose track is filled from the neutral value, so a glance shows what was changed and
/// in which direction. The track can carry colors that hint at the effect.
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let neutral: Double
    var trackColors: [Color] = []
    var onEditingChanged: ((Bool) -> Void)?

    @Environment(\.isEnabled) private var isEnabled
    /// Gesture state also resets when the gesture is cancelled, so an edit always ends.
    @GestureState private var isDragging = false

    private static let knobSize: CGFloat = 13

    var body: some View {
        GeometryReader { proxy in
            let travel = max(proxy.size.width - Self.knobSize, 1)
            let knobX = Self.knobSize / 2 + travel * fraction(of: value)
            let neutralX = Self.knobSize / 2 + travel * fraction(of: neutral)
            let middle = proxy.size.height / 2

            ZStack {
                Capsule()
                    .fill(trackStyle)
                    .frame(height: 4)

                if trackColors.isEmpty {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: abs(knobX - neutralX), height: 4)
                        .position(x: (knobX + neutralX) / 2, y: middle)
                }

                if neutral > range.lowerBound, neutral < range.upperBound {
                    Rectangle()
                        .fill(Color.secondary)
                        .frame(width: 1, height: 8)
                        .position(x: neutralX, y: middle)
                }

                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 0.5)
                    .frame(width: Self.knobSize, height: Self.knobSize)
                    .position(x: knobX, y: middle)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDragging) { _, state, _ in
                        state = true
                    }
                    .onChanged { drag in
                        let position = (drag.location.x - Self.knobSize / 2) / travel
                        set(range.lowerBound + position * (range.upperBound - range.lowerBound))
                    }
            )
        }
        .frame(height: 18)
        .opacity(isEnabled ? 1 : 0.4)
        .onChange(of: isDragging) { _, dragging in
            onEditingChanged?(dragging)
        }
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: set(value - step)
            case .right, .up: set(value + step)
            @unknown default: break
            }
        }
        .accessibilityRepresentation {
            // A closure, not `set: set`: passing the method itself crashes the Swift 6.1 compiler.
            Slider(value: Binding(get: { value }, set: { set($0) }), in: range) {
                Text(title)
            }
        }
    }

    private var trackStyle: AnyShapeStyle {
        trackColors.isEmpty
            ? AnyShapeStyle(Color.primary.opacity(0.15))
            : AnyShapeStyle(LinearGradient(colors: trackColors, startPoint: .leading, endPoint: .trailing))
    }

    private func fraction(of value: Double) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        return CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
    }

    private func set(_ newValue: Double) {
        let stepped = (newValue / step).rounded() * step
        value = min(max(stepped, range.lowerBound), range.upperBound)
    }
}

struct AdjustmentSliderRow: View {
    let title: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let step: Double
    let neutral: Double
    var trackColors: [Color] = []
    /// Color of the band this row adjusts, shown in front of its name.
    var swatch: Color?
    let valueFormatter: (Double) -> String
    var parseValue: (String) -> Double? = ComparisonAdjustmentFormatting.parseNumber
    var onDragActiveChanged: ((Bool) -> Void)?

    @State private var textValue = ""
    @State private var isHoveringValue = false
    @FocusState private var valueFieldFocused: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 6) {
                if let swatch {
                    Circle()
                        .fill(swatch)
                        .frame(width: 9, height: 9)
                }
                Text(title)
                    .font(.callout)
                    // Single words shrink instead of breaking in the middle.
                    .lineLimit(title.contains(" ") ? 2 : 1)
                    .minimumScaleFactor(0.75)
            }
            .frame(width: 96, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                value.wrappedValue = neutral
            }
            .help(L10n.string("slider.reset_hint"))

            ValueSlider(
                title: title,
                value: value,
                range: range,
                step: step,
                neutral: neutral,
                trackColors: trackColors,
                onEditingChanged: onDragActiveChanged
            )

            TextField(title, text: $textValue)
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.callout.monospacedDigit())
                .foregroundStyle(value.wrappedValue == neutral ? .secondary : .primary)
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    Color.primary.opacity(valueFieldFocused || isHoveringValue ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius: 4)
                )
                .frame(width: 58)
                .onHover { isHoveringValue = $0 }
                .focused($valueFieldFocused)
                .onSubmit(commitTextValue)
                .onChange(of: value.wrappedValue) { _, newValue in
                    guard !valueFieldFocused else {
                        return
                    }

                    textValue = valueFormatter(newValue)
                }
                .onChange(of: valueFieldFocused) { _, focused in
                    if focused {
                        textValue = valueFormatter(value.wrappedValue)
                    } else {
                        commitTextValue()
                    }
                }
                .onAppear {
                    textValue = valueFormatter(value.wrappedValue)
                }
        }
    }

    private func commitTextValue() {
        guard let parsed = parseValue(textValue) else {
            textValue = valueFormatter(value.wrappedValue)
            return
        }

        let stepped = (parsed / step).rounded() * step
        value.wrappedValue = min(max(stepped, range.lowerBound), range.upperBound)
        textValue = valueFormatter(value.wrappedValue)
    }
}

struct AdjustmentToggleRow: View {
    let title: String
    let isOn: Binding<Bool>

    var body: some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}
