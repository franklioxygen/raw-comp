import SwiftUI

/// Histogram and pixel values of the selected image. Stays in view while the adjustments scroll.
struct HistogramPanel: View {
    var store: WorkspaceStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HistogramChartView(
                histogram: store.activeHistogram,
                displayMode: store.adjustments.inspector.histogramDisplayMode
            )
            .frame(height: 92)
            .overlay(alignment: .topLeading) {
                clipIndicator(
                    isClipping: store.activeHistogram?.hasShadowClipping == true,
                    color: .blue,
                    titleKey: "histogram.clip.shadow"
                )
            }
            .overlay(alignment: .topTrailing) {
                clipIndicator(
                    isClipping: store.activeHistogram?.hasHighlightClipping == true,
                    color: .red,
                    titleKey: "histogram.clip.highlight"
                )
            }

            HStack(alignment: .top, spacing: 8) {
                readout
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                optionsMenu
            }
        }
        .padding(12)
    }

    // MARK: - Clipping

    private func clipIndicator(isClipping: Bool, color: Color, titleKey: String) -> some View {
        let showsOverlay = store.activeCompareMode == .clippingOverlay
        let isLit = isClipping || store.emphasizesClippingIndicators

        return Button {
            store.setCompareMode(showsOverlay ? .normal : .clippingOverlay)
        } label: {
            Image(systemName: isLit ? "triangle.fill" : "triangle")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(isLit ? color : Color.white.opacity(0.45))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L10n.string(titleKey) + "\n" + L10n.string("histogram.clip.toggle_hint"))
        .accessibilityLabel(L10n.string(titleKey))
        .accessibilityValue(isClipping ? L10n.string("inspector.badge.active") : "")
    }

    // MARK: - Readout

    @ViewBuilder
    private var readout: some View {
        if let active = store.activePixelReadout, active != .empty {
            VStack(alignment: .leading, spacing: 3) {
                readoutRow(number: (store.activePane?.slot ?? 0) + 1, active)

                if let reference = store.referencePixelReadout, reference != .empty {
                    HStack(spacing: 8) {
                        readoutRow(number: store.activePane?.slot == 0 ? 2 : 1, reference)
                        if let deltaE = store.activePixelDeltaE {
                            Text("ΔE \(deltaE, specifier: "%.1f")")
                                .fontWeight(.semibold)
                                .help(L10n.string("histogram.readout.delta_e"))
                        }
                    }
                }
            }
            .font(.caption.monospacedDigit())
            .textSelection(.enabled)
        } else {
            L10n.text("histogram.readout.empty")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readoutRow(number: Int, _ readout: PixelReadout) -> some View {
        HStack(spacing: 8) {
            Text("\(number)")
                .foregroundStyle(.secondary)
            channel("R", readout.red)
            channel("G", readout.green)
            channel("B", readout.blue)
            channel("L", readout.luma)
        }
        .fixedSize()
    }

    private func channel(_ name: String, _ value: Int) -> some View {
        HStack(spacing: 3) {
            Text(name)
                .foregroundStyle(.secondary)
            Text("\(value)")
                .frame(width: 23, alignment: .leading)
        }
    }

    // MARK: - Options

    private var optionsMenu: some View {
        Menu {
            Picker(L10n.string("histogram.display.label"), selection: Binding(
                get: { store.adjustments.inspector.histogramDisplayMode },
                set: { store.setHistogramDisplayMode($0) }
            )) {
                ForEach(HistogramDisplayMode.allCases, id: \.self) { mode in
                    L10n.text(mode.titleKey).tag(mode)
                }
            }
            .pickerStyle(.inline)

            Picker(L10n.string("histogram.sample.label"), selection: Binding(
                get: { store.adjustments.inspector.pixelSampleSize },
                set: { store.setPixelSampleSize($0) }
            )) {
                ForEach(PixelSampleSize.allCases, id: \.self) { size in
                    L10n.text(size.titleKey).tag(size)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.string("histogram.options"))
        .accessibilityLabel(L10n.string("histogram.options"))
    }
}

private struct HistogramChartView: View {
    let histogram: ImageHistogram?
    let displayMode: HistogramDisplayMode

    var body: some View {
        Canvas { context, size in
            guard let histogram else {
                return
            }

            switch displayMode {
            case .rgb:
                let channels: [([Int], Color)] = [
                    (histogram.red, Color(red: 0.95, green: 0.25, blue: 0.22)),
                    (histogram.green, Color(red: 0.2, green: 0.78, blue: 0.35)),
                    (histogram.blue, Color(red: 0.2, green: 0.45, blue: 1)),
                ]
                let peak = channels.map { Self.peak(of: $0.0) }.max() ?? 1
                // Overlapping channels add up to their mixed color, as in other photo apps.
                context.blendMode = .plusLighter
                for (bins, color) in channels {
                    context.fill(Self.area(of: bins, peak: peak, in: size), with: .color(color.opacity(0.75)))
                }
            case .luma:
                context.fill(
                    Self.area(of: histogram.luma, peak: Self.peak(of: histogram.luma), in: size),
                    with: .color(.white.opacity(0.75))
                )
            }
        }
        .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityLabel(L10n.string("histogram.display.label"))
    }

    /// A few spikes, such as a black border, must not flatten everything else.
    private static func peak(of bins: [Int]) -> Int {
        let sorted = bins.sorted()
        return max(sorted[min(sorted.count * 98 / 100, sorted.count - 1)], 1)
    }

    private static func area(of bins: [Int], peak: Int, in size: CGSize) -> Path {
        Path { path in
            let headroom = size.height * 0.92
            path.move(to: CGPoint(x: 0, y: size.height))
            for (index, count) in bins.enumerated() {
                let height = min(CGFloat(count) / CGFloat(peak), 1.08) * headroom
                path.addLine(to: CGPoint(
                    x: CGFloat(index) / CGFloat(bins.count - 1) * size.width,
                    y: size.height - height
                ))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
    }
}
