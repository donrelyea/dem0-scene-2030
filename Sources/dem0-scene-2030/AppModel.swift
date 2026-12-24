import Foundation
import SwiftUI
import UniformTypeIdentifiers
import AppKit
import Dem0Core

@MainActor
final class AppModel: ObservableObject {
    @Published var preset: VisualizerPreset = .default
    @Published var exportSettings = ExportSettings()
    @Published var fps: Double = 0
    @Published var visualTime: Double = 0
    @Published var inspectorTab: InspectorTab = .scene
    @Published var presetName: String = "My Preset"
    @Published var savedPresets: [URL] = []
    @Published var customPalettes: [SavedPalette] = []
    @Published var customPaletteName: String = "Custom Palette"
    @Published var statusMessage: String = "Load a track or preview the demo pulse"

    let audio = AudioPlayback()
    let exporter = VideoExporter()

    private var tick: Timer?
    private var lastTick = Date()

    var audioLevels: BandLevels { audio.levels }

    init() {
        audio.useDemo()
        refreshPresets()
        refreshCustomPalettes()
        lastTick = Date()
        tick = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.advanceVisualClock()
            }
        }
        if let tick {
            RunLoop.main.add(tick, forMode: .common)
        }
    }

    func advanceVisualClock() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now
        if audio.isPlaying {
            visualTime = audio.currentTime
        } else {
            visualTime += dt
        }
        audio.applyRouting(preset.modulation)
        objectWillChange.send()
    }

    func applyRecommendedGroove() {
        let routes = VisualizerPreset.recommendedGroove(for: preset.scene.scene)
        guard !routes.isEmpty else { return }
        var next = preset
        next.audioRoutes.removeAll { route in
            routes.contains { $0.target == route.target && $0.source == route.source }
        }
        next.audioRoutes.append(contentsOf: routes)
        preset = next
    }

    func applyPalettePreset(_ preset: PalettePreset) {
        var next = self.preset
        next.palette = preset.palette
        next.palettePreset = preset
        self.preset = next
    }

    func applyCustomPalette(_ saved: SavedPalette) {
        var next = preset
        next.palette = saved.palette
        next.palettePreset = nil
        preset = next
        customPaletteName = saved.name
    }

    func randomizePalette() {
        var next = preset
        next.palette = CustomPaletteLibrary.randomized()
        next.palettePreset = nil
        preset = next
    }

    func saveCustomPalette() {
        let name = customPaletteName.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = SavedPalette(name: name.isEmpty ? "Custom Palette" : name, palette: preset.palette)
        customPalettes.removeAll { $0.name == saved.name }
        customPalettes.append(saved)
        persistCustomPalettes()
        statusMessage = "Saved palette \(saved.name)"
    }

    func deleteCustomPalette(_ saved: SavedPalette) {
        customPalettes.removeAll { $0.id == saved.id }
        persistCustomPalettes()
        statusMessage = "Deleted palette \(saved.name)"
    }

    func refreshCustomPalettes() {
        customPalettes = CustomPaletteStore.load()
    }

    private func persistCustomPalettes() {
        do {
            try CustomPaletteStore.save(customPalettes)
        } catch {
            statusMessage = "Palette save failed: \(error.localizedDescription)"
        }
    }

    func loadAudio() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .wav, .aiff, .mp3, .mpeg4Audio,
            UTType(filenameExtension: "flac") ?? .audio,
            .audio
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            openAudio(url)
        }
    }

    func openAudio(_ url: URL) {
        do {
            try audio.load(url: url)
            loadedAudioURL = url
            statusMessage = "Loaded \(url.lastPathComponent)"
            visualTime = 0
        } catch {
            statusMessage = "Could not load audio: \(error.localizedDescription)"
        }
    }

    func savePreset() {
        var copy = preset
        copy.name = presetName.isEmpty ? "Untitled" : presetName
        do {
            _ = try PresetStore.save(copy)
            refreshPresets()
            statusMessage = "Saved preset \(copy.name)"
        } catch {
            statusMessage = "Preset save failed: \(error.localizedDescription)"
        }
    }

    func loadPreset(url: URL) {
        do {
            preset = try PresetStore.load(url: url)
            presetName = preset.name
            statusMessage = "Loaded preset \(preset.name)"
        } catch {
            statusMessage = "Preset load failed: \(error.localizedDescription)"
        }
    }

    func refreshPresets() {
        savedPresets = PresetStore.list()
    }

    func exportVideo() {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "dem0-scene-2030.\(exportSettings.codec.fileExtension)"
        if exportSettings.codec == .hevc {
            panel.allowedContentTypes = [.quickTimeMovie]
        } else {
            panel.allowedContentTypes = [.mpeg4Movie]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        exporter.export(
            audioURL: audio.usingDemo ? nil : currentAudioURLGuess(),
            demo: audio.usingDemo,
            preset: preset,
            settings: exportSettings,
            destination: url
        )
        inspectorTab = .export
    }

    private var loadedAudioURL: URL?

    func rememberAudioURL(_ url: URL) {
        loadedAudioURL = url
    }

    private func currentAudioURLGuess() -> URL? {
        loadedAudioURL
    }
}

enum InspectorTab: String, CaseIterable, Identifiable {
    case scene = "Scene"
    case palette = "Palette"
    case audio = "Audio"
    case glitch = "Glitch"
    case export = "Export"

    var id: String { rawValue }
}
