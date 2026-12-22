import AppKit
import SwiftUI

struct InspectorView: View {
    private enum Tab: Hashable {
        case adjust
        case info
    }

    var store: WorkspaceStore
    @State private var tab = Tab.adjust
    @State private var presetName = ""
    @State private var isNamingPreset = false
    @State private var showsColorMixer = false
    @State private var mixerComponent = MixerComponent.hue
    @State private var toneCurveChannel: ToneCurveChannel = .master

    private static let adjustmentSections: [AdjustmentSectionID] = [
        .light, .toneCurve, .color, .blackAndWhite, .presence, .noise, .optics, .geometry,
    ]

    var body: some View {
        VStack(spacing: 0) {
            HistogramPanel(store: store)

            Picker(L10n.string("inspector.title"), selection: $tab) {
                L10n.text("inspector.tab.adjust").tag(Tab.adjust)
                L10n.text("inspector.tab.info").tag(Tab.info)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            Divider()

            switch tab {
            case .adjust:
                adjustHeader
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Self.adjustmentSections, id: \.self) { section in
                            sectionView(section)
                        }
                    }
                }
            case .info:
                ScrollView {
                    ImageInfoView(store: store)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .alert(L10n.string("presets.save"), isPresented: $isNamingPreset) {
            TextField(L10n.string("presets.name_placeholder"), text: $presetName)
            Button(L10n.string("common.cancel"), role: .cancel) {}
            Button(L10n.string("common.save")) {
                store.saveCurrentAdjustmentsAsPreset(named: presetName)
            }
        }
    }

    // MARK: - Header

    private var adjustHeader: some View {
        HStack(spacing: 4) {
            Button {
                store.setBypassAllAdjustments(!store.adjustments.inspector.bypassAllAdjustments)
            } label: {
                Label(L10n.string("adjustments.show_original"), systemImage: "eye")
            }
            .buttonStyle(BarButtonStyle(isSelected: store.adjustments.inspector.bypassAllAdjustments))
            .accessibilityAddTraits(store.adjustments.inspector.bypassAllAdjustments ? .isSelected : [])
            .help(L10n.string("adjustments.bypass_hold_hint"))

            Spacer(minLength: 0)

            presetsMenu

            Button {
                if NSEvent.modifierFlags.contains(.option) {
                    store.resetAllAdjustmentsIncludingInspector()
                } else {
                    store.resetAllAdjustments()
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(BarButtonStyle())
            .disabled(store.adjustments.imageAdjustmentsAreNeutral)
            .help(L10n.string("adjustments.reset_all") + "\n" + L10n.string("adjustments.reset_option_hint"))
            .accessibilityLabel(L10n.string("adjustments.reset_all"))
        }
        .font(.callout)
        .padding(.horizontal, 8)
        .frame(height: InterfaceStyle.barHeight)
    }

    private var presetsMenu: some View {
        Menu {
            if !store.savedPresets.isEmpty {
                ForEach(store.savedPresets) { preset in
                    Button(preset.name) {
                        store.loadPreset(preset)
                    }
                }
                Divider()
            }
            Button(L10n.string("presets.save_as")) {
                presetName = ""
                isNamingPreset = true
            }
            if !store.savedPresets.isEmpty {
                Menu(L10n.string("presets.delete_menu")) {
                    ForEach(store.savedPresets) { preset in
                        Button(preset.name, role: .destructive) {
                            store.deletePreset(preset)
                        }
                    }
                }
            }
            Divider()
            Button(L10n.string("presets.copy_all"), action: store.copyAdjustmentsToPasteboard)
            Button(L10n.string("presets.paste_all"), action: store.pasteAdjustmentsFromPasteboard)
        } label: {
            L10n.text("presets.menu")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Sections

    private func sectionView(_ section: AdjustmentSectionID) -> some View {
        let presentation = store.adjustments.inspector

        return AdjustmentAccordionSection(
            section: section,
            isExpanded: presentation.expandedSections.contains(section),
            isEnabled: presentation.enabledSections.contains(section),
            isActive: store.adjustments.sectionDiffers(section, from: .neutral),
            onToggleExpanded: {
                store.toggleSectionExpanded(section, optionKey: NSEvent.modifierFlags.contains(.option))
            },
            onToggleEnabled: { store.toggleSectionEnabled(section) },
            onReset: {
                store.resetSection(section, optionKey: NSEvent.modifierFlags.contains(.option))
            },
            onCopySection: { store.copySectionAdjustments(section) },
            onPasteSection: { store.pasteSectionAdjustments() }
        ) {
            switch section {
            case .light:
                lightSectionContent
            case .toneCurve:
                toneCurveSectionContent
            case .color:
                colorSectionContent
            case .blackAndWhite:
                blackAndWhiteSectionContent
            case .presence:
                presenceSectionContent
            case .noise:
                noiseSectionContent
            case .optics:
                opticsSectionContent(pane: store.activePane)
            case .geometry:
                geometrySectionContent
            case .histogram, .compareMode, .metadata:
                EmptyView()
            }
        }
    }

    private var lightSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(L10n.string("light.auto_tone")) {
                store.autoLightToneFromActivePane()
            }
            .controlSize(.small)
            .disabled(store.activePane?.loadedImage == nil)

            slider(\.light.exposureEV, titleKey: "adjustments.exposure", range: -4...4, step: 0.05) {
                String(format: L10n.string("format.ev"), $0)
            }
            slider(\.light.brightness, titleKey: "adjustments.brightness", range: -0.5...0.5, step: 0.01) {
                String(format: "%.2f", $0)
            }
            slider(\.light.contrast, titleKey: "adjustments.contrast", range: 0.5...2.5, step: 0.01) {
                String(format: "%.2f", $0)
            }
            slider(\.light.highlights, titleKey: "adjustments.highlights", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.light.shadows, titleKey: "adjustments.shadows", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            clippingAwareSlider(\.light.whites, titleKey: "adjustments.whites", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            clippingAwareSlider(\.light.blacks, titleKey: "adjustments.blacks", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.light.gamma, titleKey: "adjustments.gamma", range: 0.4...2.5, step: 0.01) {
                String(format: "%.2f", $0)
            }
        }
    }

    private var toneCurveSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(L10n.string("tone_curve.channel.label"), selection: $toneCurveChannel) {
                ForEach(ToneCurveChannel.allCases, id: \.self) { channel in
                    L10n.text(channel.titleKey).tag(channel)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker(L10n.string("tone_curve.preset.label"), selection: toneCurveBinding) {
                ForEach(ToneCurvePreset.allCases, id: \.self) { preset in
                    L10n.text(preset.titleKey).tag(preset)
                }
            }
            .pickerStyle(.menu)

            ToneCurveEditorView(
                points: toneCurvePointsBinding,
                showsCustomBadge: store.adjustments.toneCurve.usesCustomCurve(for: toneCurveChannel),
                color: toneCurveColor
            )

            HStack(spacing: 6) {
                Button(L10n.string("tone_curve.reset_master")) {
                    store.resetToneCurveMaster()
                }
                Button(L10n.string("tone_curve.reset_rgb")) {
                    store.resetToneCurveRGB()
                }
            }
            .controlSize(.small)
        }
    }

    private var colorSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button(L10n.string("color.reset_basic")) {
                    store.mutateAdjustments { $0.resetColorBasic() }
                }
                .controlSize(.small)

                Button(L10n.string("color.auto_balance")) {
                    store.autoBalanceColorFromActivePane()
                }
                .controlSize(.small)
                .disabled(store.activePane?.loadedImage == nil)
            }

            slider(\.color.temperature, titleKey: "adjustments.temperature", range: -100...100, step: 1, trackColors: [.orange, Color(white: 0.75), .blue]) {
                String(format: "%.0f", $0)
            }
            slider(\.color.tint, titleKey: "adjustments.tint", range: -100...100, step: 1, trackColors: [.pink, Color(white: 0.75), .green]) {
                String(format: "%.0f", $0)
            }
            slider(\.color.vibrance, titleKey: "adjustments.vibrance", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.color.saturationPercent, titleKey: "adjustments.saturation", range: 0...200, step: 1, trackColors: [Color(white: 0.6), .red]) {
                String(format: "%.0f%%", $0)
            }
            slider(\.color.hueShiftDegrees, titleKey: "adjustments.hue_shift", range: -180...180, step: 1, trackColors: Self.hueColors) {
                String(format: "%.0f°", $0)
            }

            DisclosureGroup(isExpanded: $showsColorMixer) {
                VStack(alignment: .leading, spacing: 8) {
                    Picker(L10n.string("color_mixer.title"), selection: $mixerComponent) {
                        ForEach(MixerComponent.allCases, id: \.self) { component in
                            L10n.text(component.titleKey).tag(component)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    ForEach(ColorBandID.allCases, id: \.self) { band in
                        AdjustmentSliderRow(
                            title: L10n.string(band.titleKey),
                            value: colorMixerBinding(band: band, keyPath: mixerComponent.keyPath),
                            range: -100...100,
                            step: 1,
                            neutral: 0,
                            swatch: band.swatch,
                            valueFormatter: { String(format: "%.0f", $0) },
                            onDragActiveChanged: { store.setAdjustmentDragActive($0) }
                        )
                    }

                    Button(L10n.string("color_mixer.reset")) {
                        store.mutateAdjustments { $0.resetColorMixer() }
                    }
                    .controlSize(.small)
                    .disabled(store.adjustments.color.mixer.isNeutral)
                }
                .padding(.top, 6)
            } label: {
                L10n.text("color_mixer.title")
                    .font(.callout.weight(.medium))
            }
        }
        .disabled(store.adjustments.blackAndWhite.monochromeCompare)
    }

    private static let hueColors: [Color] = stride(from: -180.0, through: 180, by: 30).map { degrees in
        Color(hue: (degrees + 360).truncatingRemainder(dividingBy: 360) / 360, saturation: 0.75, brightness: 0.9)
    }

    private func colorMixerBinding(
        band: ColorBandID,
        keyPath: WritableKeyPath<ColorBandMixer, Double>
    ) -> Binding<Double> {
        Binding(
            get: {
                store.adjustments.color.mixer.mixer(for: band)[keyPath: keyPath]
            },
            set: { newValue in
                store.mutateAdjustments { adjustments in
                    var mixer = adjustments.color.mixer.mixer(for: band)
                    mixer[keyPath: keyPath] = newValue
                    adjustments.color.mixer.setMixer(mixer, for: band)
                }
            }
        )
    }

    private var blackAndWhiteSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            AdjustmentToggleRow(
                title: L10n.string("adjustments.monochrome"),
                isOn: Binding(
                    get: { store.adjustments.blackAndWhite.monochromeCompare },
                    set: { store.setMonochromeCompare($0) }
                )
            )

            if store.adjustments.blackAndWhite.monochromeCompare {
                Divider()
                HStack {
                    L10n.text("bw_mixer.title")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button(L10n.string("bw_mixer.reset")) {
                        store.mutateAdjustments { $0.resetBlackAndWhiteMixer() }
                    }
                    .controlSize(.small)
                }

                ForEach(ColorBandID.allCases, id: \.self) { band in
                    AdjustmentSliderRow(
                        title: L10n.string(band.titleKey),
                        value: bwLuminanceBinding(band),
                        range: 0...200,
                        step: 1,
                        neutral: 100,
                        swatch: band.swatch,
                        valueFormatter: { String(format: "%.0f", $0) },
                        onDragActiveChanged: { store.setAdjustmentDragActive($0) }
                    )
                }
            }
        }
    }

    private func bwLuminanceBinding(_ band: ColorBandID) -> Binding<Double> {
        Binding(
            get: { store.adjustments.blackAndWhite.luminance(for: band) },
            set: { newValue in
                store.mutateAdjustments { $0.blackAndWhite.setLuminance(newValue, for: band) }
            }
        )
    }

    private var noiseSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.activePaneIsBelowActualPixels {
                zoomHint
            }

            slider(\.noise.luminanceNR, titleKey: "adjustments.luminance_nr", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.luminanceDetail, titleKey: "adjustments.luminance_detail", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.luminanceContrast, titleKey: "adjustments.luminance_contrast", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.colorNR, titleKey: "adjustments.color_nr", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.colorDetail, titleKey: "adjustments.color_detail", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.colorSmoothness, titleKey: "adjustments.color_smoothness", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.defringePurple, titleKey: "adjustments.defringe_purple", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.noise.defringeGreen, titleKey: "adjustments.defringe_green", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }

            AdjustmentToggleRow(
                title: L10n.string("adjustments.noise_emphasis_preview"),
                isOn: Binding(
                    get: { store.adjustments.noise.noiseEmphasisPreview },
                    set: { store.setNoiseEmphasisPreview($0) }
                )
            )
        }
    }

    private func opticsSectionContent(pane: ImagePaneState?) -> some View {
        let hasLens = store.hasLensMetadata(for: pane)

        return VStack(alignment: .leading, spacing: 8) {
            if !hasLens {
                L10n.text("optics.no_lens_profile")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            AdjustmentToggleRow(
                title: L10n.string("adjustments.lens_profile"),
                isOn: boolBinding(\.optics.lensProfileCorrection)
            )
            .disabled(!hasLens)

            if hasLens {
                L10n.text("optics.lens_profile_estimate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            slider(\.optics.distortionAmount, titleKey: "adjustments.distortion", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            .disabled(!hasLens)

            slider(\.optics.vignettingAmount, titleKey: "adjustments.vignetting", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }

            AdjustmentToggleRow(
                title: L10n.string("adjustments.chromatic_aberration"),
                isOn: boolBinding(\.optics.chromaticAberrationRemoval)
            )

            AdjustmentToggleRow(
                title: L10n.string("adjustments.flat_field"),
                isOn: boolBinding(\.optics.flatFieldCorrection)
            )

            L10n.text(store.hasLensMetadata(for: pane) ? "optics.flat_field_raw" : "optics.flat_field_standard")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var presenceSectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.activePaneIsBelowActualPixels {
                zoomHint
            }

            slider(\.presence.clarity, titleKey: "adjustments.clarity", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.presence.texture, titleKey: "adjustments.texture", range: -100...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.presence.sharpenAmount, titleKey: "adjustments.sharpen_amount", range: 0...200, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.presence.sharpenRadius, titleKey: "adjustments.sharpen_radius", range: 0.5...3.0, step: 0.1) {
                String(format: "%.1f px", $0)
            }
            slider(\.presence.sharpenDetail, titleKey: "adjustments.sharpen_detail", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }
            slider(\.presence.sharpenMasking, titleKey: "adjustments.sharpen_masking", range: 0...100, step: 1) {
                String(format: "%.0f", $0)
            }

            AdjustmentToggleRow(
                title: L10n.string("adjustments.edge_map_preview"),
                isOn: Binding(
                    get: { store.adjustments.presence.edgeMapPreview },
                    set: { value in
                        store.mutateAdjustments { $0.presence.edgeMapPreview = value }
                    }
                )
            )
        }
    }

    private var geometrySectionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            slider(\.geometry.fineRotateDegrees, titleKey: "adjustments.fine_rotate", range: -5...5, step: 0.1) {
                String(format: "%.1f°", $0)
            }

            AdjustmentToggleRow(
                title: L10n.string("adjustments.flip_horizontal"),
                isOn: boolBinding(\.geometry.flipHorizontal)
            )
            AdjustmentToggleRow(
                title: L10n.string("adjustments.flip_vertical"),
                isOn: boolBinding(\.geometry.flipVertical)
            )

            AdjustmentToggleRow(
                title: L10n.string("adjustments.aspect_lock"),
                isOn: boolBinding(\.geometry.aspectLock)
            )

            AdjustmentToggleRow(
                title: L10n.string("adjustments.crop_overlay"),
                isOn: boolBinding(\.geometry.showCropOverlay)
            )

            if store.adjustments.geometry.showCropOverlay {
                Text(L10n.string("geometry.crop_hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(L10n.string("geometry.reset_crop")) {
                    store.resetCropRect()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
    }

    private var zoomHint: some View {
        HStack(spacing: 6) {
            L10n.text("adjustments.zoom_hint")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(L10n.string("adjustments.zoom_hint_action")) {
                store.actualPixels()
            }
            .controlSize(.small)
            .buttonStyle(.link)
        }
    }

    private func slider(
        _ keyPath: WritableKeyPath<ComparisonAdjustments, Double>,
        titleKey: String,
        range: ClosedRange<Double>,
        step: Double,
        trackColors: [Color] = [],
        valueFormatter: @escaping (Double) -> String
    ) -> some View {
        AdjustmentSliderRow(
            title: L10n.string(titleKey),
            value: binding(keyPath),
            range: range,
            step: step,
            neutral: ComparisonAdjustments.neutral[keyPath: keyPath],
            trackColors: trackColors,
            valueFormatter: valueFormatter,
            onDragActiveChanged: { active in
                store.setAdjustmentDragActive(active)
            }
        )
    }

    private func clippingAwareSlider(
        _ keyPath: WritableKeyPath<ComparisonAdjustments, Double>,
        titleKey: String,
        range: ClosedRange<Double>,
        step: Double,
        trackColors: [Color] = [],
        valueFormatter: @escaping (Double) -> String
    ) -> some View {
        AdjustmentSliderRow(
            title: L10n.string(titleKey),
            value: binding(keyPath),
            range: range,
            step: step,
            neutral: ComparisonAdjustments.neutral[keyPath: keyPath],
            trackColors: trackColors,
            valueFormatter: valueFormatter,
            onDragActiveChanged: { active in
                store.setAdjustmentDragActive(active)
                store.setLightClippingPreviewActive(active)
            }
        )
    }

    private func binding(_ keyPath: WritableKeyPath<ComparisonAdjustments, Double>) -> Binding<Double> {
        Binding(
            get: { store.adjustments[keyPath: keyPath] },
            set: { store.updateAdjustmentValue(keyPath, to: $0) }
        )
    }

    private func boolBinding(_ keyPath: WritableKeyPath<ComparisonAdjustments, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.adjustments[keyPath: keyPath] },
            set: { store.updateAdjustmentFlag(keyPath, to: $0) }
        )
    }

    private var toneCurveBinding: Binding<ToneCurvePreset> {
        Binding(
            get: { store.adjustments.toneCurve.preset(for: toneCurveChannel) },
            set: { store.setToneCurvePreset($0, channel: toneCurveChannel) }
        )
    }

    private var toneCurvePointsBinding: Binding<ToneCurvePoints> {
        Binding(
            get: { store.adjustments.toneCurve.resolvedPoints(for: toneCurveChannel) },
            set: { store.setToneCurveCustomPoints($0, channel: toneCurveChannel) }
        )
    }

    private var toneCurveColor: Color {
        switch toneCurveChannel {
        case .master: .accentColor
        case .red: .red
        case .green: .green
        case .blue: .blue
        }
    }
}

private enum MixerComponent: String, CaseIterable {
    case hue
    case saturation
    case luminance

    var titleKey: String {
        "color_mixer.\(rawValue)"
    }

    var keyPath: WritableKeyPath<ColorBandMixer, Double> {
        switch self {
        case .hue: \.hue
        case .saturation: \.saturation
        case .luminance: \.luminance
        }
    }
}

private extension ColorBandID {
    var swatch: Color {
        Color(hue: centerHueDegrees / 360, saturation: 0.8, brightness: 0.92)
    }
}
