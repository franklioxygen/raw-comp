import SwiftUI

/// The ways to compare the images, always one click away above them.
struct CompareBar: View {
    var store: WorkspaceStore

    var body: some View {
        HStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                modeButtons(showsAllTitles: true)
                modeButtons(showsAllTitles: false)
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            modeControls
                .fixedSize()
                .layoutPriority(2)
        }
        .padding(.horizontal, 10)
        .frame(height: InterfaceStyle.barHeight)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func modeButtons(showsAllTitles: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(CompareMode.imageComparisons, id: \.self) { mode in
                modeButton(mode, showsTitle: showsAllTitles)
            }

            Divider()
                .frame(height: 16)
                .padding(.horizontal, 6)

            ForEach(CompareMode.analysisViews, id: \.self) { mode in
                modeButton(mode, showsTitle: showsAllTitles)
            }
        }
        .fixedSize()
    }

    private func modeButton(_ mode: CompareMode, showsTitle: Bool) -> some View {
        let isSelected = store.activeCompareMode == mode
        let needsTwoPanes = mode.requiresTwoPanes && store.layout != .two

        return Button {
            // Clicking the current mode again goes back to the plain images.
            store.setCompareMode(isSelected ? .normal : mode)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.symbolName)
                if showsTitle || isSelected {
                    L10n.text(mode.shortTitleKey)
                }
            }
            .font(.callout)
        }
        .buttonStyle(BarButtonStyle(isSelected: isSelected))
        .disabled(!store.canUseCompareMode(mode))
        .help(L10n.string(needsTwoPanes ? "compare.needs_two_panes" : mode.titleKey))
        .accessibilityLabel(L10n.string(mode.titleKey))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var modeControls: some View {
        let mode = store.activeCompareMode

        HStack(spacing: 10) {
            if mode == .blink {
                compactSlider(
                    \.compareMode.blinkIntervalSeconds,
                    titleKey: "compare.blink_interval",
                    range: 0.25...2,
                    step: 0.05
                ) { String(format: "%.2f s", $0) }
            } else if mode.usesAnalysisGain {
                compactSlider(
                    \.compareMode.analysisGain,
                    titleKey: "compare.analysis_gain",
                    range: 0.5...2,
                    step: 0.05
                ) { String(format: "%.2f×", $0) }
            }

            if store.showsTwoPaneDeltaReadout {
                Button(action: store.swapFirstTwoPanes) {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .buttonStyle(BarButtonStyle())
                .help(L10n.string("compare.swap"))
                .accessibilityLabel(L10n.string("compare.swap"))
            }
        }
    }

    private func compactSlider(
        _ keyPath: WritableKeyPath<ComparisonAdjustments, Double>,
        titleKey: String,
        range: ClosedRange<Double>,
        step: Double,
        format: (Double) -> String
    ) -> some View {
        let value = store.adjustments[keyPath: keyPath]

        return HStack(spacing: 8) {
            L10n.text(titleKey)
                .font(.caption)
                .foregroundStyle(.secondary)
            ValueSlider(
                title: L10n.string(titleKey),
                value: Binding(get: { value }, set: { store.updateAdjustmentValue(keyPath, to: $0) }),
                range: range,
                step: step,
                neutral: ComparisonAdjustments.neutral[keyPath: keyPath],
                onEditingChanged: store.setAdjustmentDragActive
            )
            .frame(width: 100)
            Text(format(value))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
    }
}

extension CompareMode {
    /// Modes that put the two images against each other.
    static let imageComparisons: [CompareMode] = [.normal, .wipe, .blink, .absoluteDifference, .deltaE]
    /// Modes that show every image in another way.
    static let analysisViews: [CompareMode] = [.lumaOnly, .clippingOverlay, .falseColor, .edgeMap, .noiseEmphasis]

    var shortTitleKey: String {
        "compare.short.\(rawValue)"
    }

    var symbolName: String {
        switch self {
        case .normal: "rectangle.split.2x1"
        case .wipe: "square.lefthalf.filled"
        case .blink: "rectangle.on.rectangle"
        case .absoluteDifference: "plusminus"
        case .deltaE: "thermometer.medium"
        case .lumaOnly: "circle.lefthalf.filled"
        case .clippingOverlay: "exclamationmark.triangle"
        case .falseColor: "paintpalette"
        case .edgeMap: "scribble.variable"
        case .noiseEmphasis: "aqi.medium"
        }
    }

    var usesAnalysisGain: Bool {
        switch self {
        case .falseColor, .edgeMap, .noiseEmphasis, .absoluteDifference, .deltaE: true
        default: false
        }
    }
}
