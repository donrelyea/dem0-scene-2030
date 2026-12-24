import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Dem0Core

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                viewport
                InspectorView(model: model)
                    .frame(width: 320)
            }
            transport
        }
        .background(Theme.bg)
        .preferredColorScheme(.dark)
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            handleDrop(providers)
        }
        .onAppear {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.charactersIgnoringModifiers == " " {
                    model.audio.togglePlay()
                    return nil
                }
                return event
            }
        }
    }

    private var viewport: some View {
        ZStack(alignment: .topLeading) {
            MetalViewport(model: model)
            AspectGuide(aspect: model.preset.aspect)
            HStack {
                Text(String(format: "%.0f FPS", model.fps))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.cyan)
                    .padding(6)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(model.preset.scene.scene.badge)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.magenta)
                    .padding(6)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Spacer()
                Text(model.preset.aspect.rawValue)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.amber)
                    .padding(6)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .padding(10)
        }
        .background(Color.black)
    }

    private var transport: some View {
        VStack(spacing: 8) {
            WaveformView(
                peaks: model.audio.waveform,
                progress: model.audio.duration > 0 ? model.audio.currentTime / model.audio.duration : 0
            ) { p in
                model.audio.seek(to: p * model.audio.duration)
            }
            HStack(spacing: 10) {
                Button("Load Audio") { model.loadAudio() }
                    .buttonStyle(ChromeButtonStyle())
                Button(model.audio.isPlaying ? "Pause" : "Play") { model.audio.togglePlay() }
                    .buttonStyle(ChromeButtonStyle())
                Button("Stop") { model.audio.stop() }
                    .buttonStyle(ChromeButtonStyle())
                Toggle("Loop", isOn: Binding(
                    get: { model.audio.loopEnabled },
                    set: { model.audio.loopEnabled = $0 }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Theme.text)
                Text(model.audio.fileName)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                Spacer()
                Text("\(Dem0Format.timecode(model.audio.currentTime)) / \(Dem0Format.timecode(model.audio.duration))")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.text)
                Button("Export") { model.exportVideo() }
                    .buttonStyle(ChromeButtonStyle())
            }
            Text(model.statusMessage)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Theme.panel)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            var url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let u = item as? URL {
                url = u
            }
            if let url, AudioFileIO.isSupported(url) {
                DispatchQueue.main.async {
                    model.openAudio(url)
                }
            }
        }
        return true
    }
}

struct AspectGuide: View {
    let aspect: ExportAspect

    var body: some View {
        GeometryReader { geo in
            let target = CGFloat(aspect.ratio)
            let viewAspect = geo.size.width / max(geo.size.height, 1)
            let rect: CGRect = {
                if viewAspect > target {
                    let w = geo.size.height * target
                    return CGRect(x: (geo.size.width - w) / 2, y: 0, width: w, height: geo.size.height)
                } else {
                    let h = geo.size.width / target
                    return CGRect(x: 0, y: (geo.size.height - h) / 2, width: geo.size.width, height: h)
                }
            }()
            Path { path in
                path.addRect(rect.insetBy(dx: 8, dy: 8))
            }
            .stroke(Theme.cyan.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .allowsHitTesting(false)
    }
}
