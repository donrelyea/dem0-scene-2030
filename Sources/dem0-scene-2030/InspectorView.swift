import SwiftUI
import Dem0Core

struct InspectorView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(InspectorTab.allCases) { tab in
                    Button(tab.rawValue) {
                        model.inspectorTab = tab
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(model.inspectorTab == tab ? Theme.cyan.opacity(0.18) : Color.clear)
                    .foregroundColor(model.inspectorTab == tab ? Theme.cyan : Theme.muted)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            Divider().background(Theme.stroke)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    switch model.inspectorTab {
                    case .scene: sceneTab
                    case .palette: paletteTab
                    case .audio: audioTab
                    case .glitch: glitchTab
                    case .export: exportTab
                    }
                    presetBlock
                }
                .padding(.bottom, 16)
            }
        }
        .padding(12)
        .background(Theme.panel)
    }

    private var sceneTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Generator")
            Picker("Scene", selection: $model.preset.scene.scene) {
                ForEach(SceneKind.allCases) { scene in
                    Text(scene.title).tag(scene)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)

            DarkSlider(title: "Camera Speed", value: $model.preset.scene.cameraSpeed)
            DarkSlider(title: "Warp / Fold", value: $model.preset.scene.warpFold)
            DarkSlider(title: "Pulsate / Zoom", value: $model.preset.scene.pulsateZoom)
            DarkSlider(title: "Glow", value: $model.preset.scene.glow)
            DarkSlider(title: "Fold Recursion", value: $model.preset.scene.foldRecursion)
            DarkSlider(title: "Tube Radius", value: $model.preset.scene.tubeRadius)
            DarkSlider(title: "Twist", value: $model.preset.scene.twist)
            DarkSlider(title: "Mandelbulb Power", value: $model.preset.scene.mandelbulbPower, range: 4...12, digits: 1)
            DarkSlider(title: "IFS Mode 0-2", value: $model.preset.scene.ifsMode, range: 0...2, digits: 0)
            DarkSlider(title: "Ferrofluid Spikes", value: $model.preset.scene.ferrofluidSpikePulse)
            DarkSlider(title: "Ferrofluid Core", value: $model.preset.scene.ferrofluidCorePulse)
            if !VisualizerPreset.recommendedGroove(for: model.preset.scene.scene).isEmpty {
                Button("Recommended Audio Groove") {
                    model.applyRecommendedGroove()
                }
                .buttonStyle(ChromeButtonStyle())
            }

            SectionLabel(text: "Scene Sequencer")
            DarkSlider(title: "Crossfade", value: $model.preset.sequencer.crossfadeSeconds, range: 0.5...4, digits: 1)
            Toggle("Auto-Cycle", isOn: $model.preset.sequencer.autoCycle)
                .toggleStyle(.checkbox)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.text)
            DarkSlider(title: "Cycle Interval", value: $model.preset.sequencer.intervalSeconds, range: 8...60, digits: 0)
            ForEach(SceneKind.allCases) { scene in
                Toggle(scene.title, isOn: sceneListBinding(scene))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(Theme.muted)
            }

            SectionLabel(text: "Framing")
            Picker("Aspect", selection: $model.preset.aspect) {
                ForEach(ExportAspect.allCases) { aspect in
                    Text(aspect.rawValue).tag(aspect)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var paletteTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Live Gradient")
            GradientStrip(palette: model.preset.palette)
            SectionLabel(text: "Presets")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(PalettePreset.allCases) { item in
                    Button(item.rawValue) {
                        model.applyPalettePreset(item)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(model.preset.palettePreset == item ? Theme.magenta.opacity(0.25) : Theme.panelAlt)
                    .foregroundColor(Theme.text)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            if !model.customPalettes.isEmpty {
                SectionLabel(text: "Saved Palettes")
                ForEach(model.customPalettes) { saved in
                    HStack {
                        Button(saved.name) {
                            model.applyCustomPalette(saved)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Theme.cyan)
                        Spacer()
                        Button("Delete") {
                            model.deleteCustomPalette(saved)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Theme.magenta)
                    }
                }
            }
            SectionLabel(text: "Custom Palette Creator")
            TextField("Palette name", text: $model.customPaletteName)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("Randomize") { model.randomizePalette() }
                    .buttonStyle(ChromeButtonStyle())
                Button("New / Save Palette") { model.saveCustomPalette() }
                    .buttonStyle(ChromeButtonStyle())
            }
            DarkSlider(title: "Cycle Speed", value: $model.preset.palette.cycleSpeed, range: 0...1)
            DarkSlider(title: "Phase Offset", value: $model.preset.palette.phaseOffset, range: 0...1)
            DarkSlider(title: "Gradient Frequency", value: $model.preset.palette.gradientFrequency, range: 0.2...3)
            DarkSlider(title: "Saturation", value: $model.preset.palette.saturation, range: 0...2)
            DarkSlider(title: "Contrast", value: $model.preset.palette.contrast, range: 0.4...2)
            DarkSlider(title: "Gamma", value: $model.preset.palette.gamma, range: 0.4...2.2)
            DarkSlider(title: "Audio Color Shift", value: $model.preset.palette.audioColorShift, range: 0...1.5)
            rgbGroup("Bias A", r: $model.preset.palette.a.r, g: $model.preset.palette.a.g, b: $model.preset.palette.a.b)
            rgbGroup("Amplitude B", r: $model.preset.palette.b.r, g: $model.preset.palette.b.g, b: $model.preset.palette.b.b)
            rgbGroup("Frequency C", r: $model.preset.palette.c.r, g: $model.preset.palette.c.g, b: $model.preset.palette.c.b, range: 0...2)
            rgbGroup("Phase D", r: $model.preset.palette.d.r, g: $model.preset.palette.d.g, b: $model.preset.palette.d.b)
        }
    }

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "5-Band Meters")
            BandMeters(levels: model.audio.levels)
            LoudnessMeter(levels: model.audio.levels)
            Text("Onset \(Dem0Format.percent(model.audio.levels.onset))   RMS \(Dem0Format.percent(model.audio.levels.rms))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.muted)
            SectionLabel(text: "Modulation Routing")
            DarkSlider(title: "Warp / Fold", value: $model.preset.modulation.warpFold)
            DarkSlider(title: "Camera Speed", value: $model.preset.modulation.cameraSpeed)
            DarkSlider(title: "Pulsate / Zoom", value: $model.preset.modulation.pulsateZoom)
            DarkSlider(title: "Palette Cycle", value: $model.preset.modulation.paletteCycle)
            DarkSlider(title: "Glow", value: $model.preset.modulation.glow)
            DarkSlider(title: "Glitch Trigger", value: $model.preset.modulation.glitchTrigger)
            DarkSlider(title: "Sensitivity", value: $model.preset.modulation.sensitivity, range: 0.2...2.5)
            DarkSlider(title: "Smoothing", value: $model.preset.modulation.smoothing)
            DarkSlider(title: "Master Motion Damping", value: $model.preset.motionDamping, range: 0...1)
            SectionLabel(text: "Parameter Modulation Matrix")
            HStack {
                Button("+ Add Route") {
                    model.preset.audioRoutes.append(ParameterRoute())
                }
                .buttonStyle(ChromeButtonStyle())
                Button("+ Mandelbulb dB Duck") {
                    model.preset.audioRoutes.append(.mandelbulbDBDuck())
                }
                .buttonStyle(ChromeButtonStyle())
            }
            ForEach($model.preset.audioRoutes) { $route in
                routeEditor($route)
            }
            Button("Use Demo Pulse") {
                model.audio.useDemo()
            }
            .buttonStyle(ChromeButtonStyle())
        }
    }

    private func routeEditor(_ route: Binding<ParameterRoute>) -> some View {
        let live = model.preset.modulatedValue(for: route.wrappedValue.target, levels: model.audio.levels)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("Enabled", isOn: route.enabled)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Theme.text)
                Spacer()
                Button("Delete") {
                    model.preset.audioRoutes.removeAll { $0.id == route.wrappedValue.id }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(Theme.magenta)
            }
            Picker("Source", selection: route.source) {
                ForEach(ModulationSource.allCases) { source in
                    Text(source.title).tag(source)
                }
            }
            .pickerStyle(.menu)
            Picker("Target", selection: route.target) {
                ForEach(ModulationTarget.allCases) { target in
                    Text(target.title).tag(target)
                }
            }
            .pickerStyle(.menu)
            .onChange(of: route.wrappedValue.target) { newTarget in
                var next = route.wrappedValue
                next.minValue = newTarget.defaultRange.lowerBound
                next.maxValue = newTarget.defaultRange.upperBound
                route.wrappedValue = next
            }
            Picker("Mode", selection: route.mode) {
                ForEach(ModulationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
            Toggle("Invert (Loud ↓ / Quiet ↑)", isOn: route.invert)
                .toggleStyle(.checkbox)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.text)
            DarkSlider(title: "Amount", value: route.amount)
            if route.wrappedValue.mode != .direct {
                DarkSlider(title: "Drift Speed", value: route.driftRate, range: 0.05...2.0)
            }
            DarkSlider(title: "Attack ms", value: route.attackMs, range: 10...400, digits: 0)
            DarkSlider(title: "Release ms", value: route.releaseMs, range: 50...2000, digits: 0)
            DarkSlider(
                title: "Min",
                value: route.minValue,
                range: route.wrappedValue.target.defaultRange,
                digits: route.wrappedValue.target == .mandelbulbPower ? 1 : 2
            )
            DarkSlider(
                title: "Max",
                value: route.maxValue,
                range: route.wrappedValue.target.defaultRange,
                digits: route.wrappedValue.target == .mandelbulbPower ? 1 : 2
            )
            Text("Live \(route.wrappedValue.target.title) \(Dem0Format.fixed(live, digits: 2))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.cyan)
        }
        .padding(8)
        .background(Theme.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var glitchTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Glitch & Distress")
            Toggle("Glitch & Tear FX", isOn: $model.preset.glitch.glitchFXEnabled)
                .toggleStyle(.checkbox)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.text)
            SectionLabel(text: "Feedback")
            DarkSlider(title: "Trails / Ghosting", value: $model.preset.glitch.feedback)
            DarkSlider(title: "Feedback Zoom", value: $model.preset.glitch.feedbackZoom)
            DarkSlider(title: "Feedback Rotate", value: $model.preset.glitch.feedbackRotate)
            SectionLabel(text: "Analog Distress")
            DarkSlider(title: "Chromatic Aberration", value: $model.preset.glitch.chromatic)
            DarkSlider(title: "CRT Scanlines", value: $model.preset.glitch.scanlines)
            DarkSlider(title: "Screen Curvature", value: $model.preset.glitch.curvature)
            DarkSlider(title: "Vignette", value: $model.preset.glitch.vignette)
            DarkSlider(title: "VHS Sync Tear", value: $model.preset.glitch.vhsTear)
            DarkSlider(title: "Tracking Jitter", value: $model.preset.glitch.tracking)
            SectionLabel(text: "Digital Distress")
            DarkSlider(title: "Block Displacement", value: $model.preset.glitch.blockDisplace)
            DarkSlider(title: "Datamosh Burst", value: $model.preset.glitch.datamosh)
            DarkSlider(title: "Bit-Crush", value: $model.preset.glitch.bitCrush)
            DarkSlider(title: "Dither", value: $model.preset.glitch.dither)
            DarkSlider(title: "Film Grain", value: $model.preset.glitch.grain)
            DarkSlider(title: "Bloom / Glow", value: $model.preset.glitch.bloom)
        }
    }

    private var exportTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Offline Export")
            Picker("Resolution", selection: $model.exportSettings.resolution) {
                ForEach(ExportResolution.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Aspect", selection: $model.exportSettings.aspect) {
                ForEach(ExportAspect.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Frame Rate", selection: $model.exportSettings.frameRate) {
                ForEach(ExportFrameRate.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Codec", selection: $model.exportSettings.codec) {
                ForEach(ExportCodec.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)

            let size = model.exportSettings.pixelSize
            Text("\(size.width) x \(size.height)  ·  \(model.exportSettings.frameRate.rawValue) fps")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.muted)

            if model.exporter.isExporting {
                ProgressView(value: model.exporter.progress)
                    .tint(Theme.cyan)
                Text("\(Dem0Format.percent(Float(model.exporter.progress)))  \(model.exporter.etaText)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Theme.text)
                Text(model.exporter.status)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Theme.muted)
                Button("Cancel") { model.exporter.cancel() }
                    .buttonStyle(ChromeButtonStyle())
            } else {
                Button("Export Video") { model.exportVideo() }
                    .buttonStyle(ChromeButtonStyle())
                if !model.exporter.status.isEmpty {
                    Text(model.exporter.status)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Theme.muted)
                }
            }
        }
    }

    private var presetBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "JSON Presets")
            TextField("Preset name", text: $model.presetName)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("Save") { model.savePreset() }
                    .buttonStyle(ChromeButtonStyle())
                Button("Refresh") { model.refreshPresets() }
                    .buttonStyle(ChromeButtonStyle())
            }
            ForEach(model.savedPresets, id: \.path) { url in
                Button(url.deletingPathExtension().lastPathComponent) {
                    model.loadPreset(url: url)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.cyan)
            }
        }
    }

    private func sceneListBinding(_ scene: SceneKind) -> Binding<Bool> {
        Binding(
            get: { model.preset.sequencer.sceneList.contains(scene) },
            set: { enabled in
                var list = model.preset.sequencer.sceneList
                if enabled {
                    if !list.contains(scene) { list.append(scene) }
                } else {
                    list.removeAll { $0 == scene }
                }
                model.preset.sequencer.sceneList = list.isEmpty ? [scene] : list
            }
        )
    }

    private func rgbGroup(
        _ title: String,
        r: Binding<Float>,
        g: Binding<Float>,
        b: Binding<Float>,
        range: ClosedRange<Float> = 0...1
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(text: title)
            DarkSlider(title: "R", value: r, range: range)
            DarkSlider(title: "G", value: g, range: range)
            DarkSlider(title: "B", value: b, range: range)
        }
    }
}

struct ChromeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(configuration.isPressed ? Theme.cyan.opacity(0.35) : Theme.cyan.opacity(0.18))
            .foregroundColor(Theme.cyan)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
