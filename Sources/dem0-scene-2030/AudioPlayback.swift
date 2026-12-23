import Foundation
import AVFoundation
import Dem0Core

final class AudioPlayback: ObservableObject {
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var levels: BandLevels = .zero
    @Published var waveform: [Float] = []
    @Published var fileName: String = "Demo Pulse"
    @Published var usingDemo = true
    @Published var loopEnabled = true

    let analyzer = AudioAnalyzer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var sourceNode: AVAudioSourceNode?
    private var file: AVAudioFile?
    private var decoded: [Float] = []
    private var sampleRate: Double = 44100
    private var demoTime: Double = 0
    private let demo = SyntheticDemo()
    private var displayLinkTimer: Timer?
    private var seekFrame: AVAudioFramePosition = 0
    private var tapInstalled = false

    init() {
        engine.attach(player)
        configureDemo()
        startMetering()
    }

    deinit {
        displayLinkTimer?.invalidate()
        engine.stop()
    }

    func load(url: URL) throws {
        stop()
        let decodedFile = try AudioFileIO.decodeMono(url: url)
        decoded = decodedFile.samples
        sampleRate = decodedFile.sampleRate
        duration = decodedFile.duration
        waveform = WaveformPeaks.peaks(samples: decoded, buckets: 640)
        fileName = url.lastPathComponent
        usingDemo = false
        file = try AVAudioFile(forReading: url)
        currentTime = 0
        seekFrame = 0
        analyzer.reset()
        rewireFileGraph()
    }

    func useDemo() {
        stop()
        usingDemo = true
        file = nil
        decoded = demo.render(duration: 8)
        sampleRate = demo.sampleRate
        duration = 8
        waveform = WaveformPeaks.peaks(samples: decoded, buckets: 640)
        fileName = "Demo Pulse"
        currentTime = 0
        analyzer.reset()
        configureDemo()
    }

    func play() {
        if usingDemo {
            if !engine.isRunning { try? engine.start() }
            isPlaying = true
            return
        }
        guard let file else { return }
        if !engine.isRunning { try? engine.start() }
        if !player.isPlaying {
            schedule(from: seekFrame, file: file)
            player.play()
        }
        isPlaying = true
    }

    func pause() {
        if usingDemo {
            isPlaying = false
            return
        }
        player.pause()
        isPlaying = false
        if let nodeTime = player.lastRenderTime, let playerTime = player.playerTime(forNodeTime: nodeTime) {
            seekFrame = playerTime.sampleTime + seekFrame
        }
    }

    func stop() {
        player.stop()
        isPlaying = false
        seekFrame = 0
        currentTime = 0
        demoTime = 0
    }

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func seek(to time: Double) {
        let t = min(max(time, 0), max(duration, 0.001))
        currentTime = t
        if usingDemo {
            demoTime = t
            return
        }
        guard let file else { return }
        let frame = AVAudioFramePosition(t * file.processingFormat.sampleRate)
        seekFrame = frame
        let wasPlaying = isPlaying
        player.stop()
        if wasPlaying {
            schedule(from: frame, file: file)
            player.play()
        }
    }

    func applyRouting(_ routing: ModulationRouting) {
        analyzer.sensitivity = routing.sensitivity
        analyzer.smoothing = routing.smoothing
    }

    private func configureDemo() {
        tearDownGraph()
        let sr = demo.sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return }
        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            var localTime = self.demoTime
            let playing = self.isPlaying
            for frame in 0..<frames {
                let s: Float = playing ? self.demo.sample(at: localTime) : 0
                if playing { localTime += 1 / sr }
                for buffer in abl {
                    let ptr = buffer.mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame] = s
                }
            }
            if playing {
                self.demoTime = localTime
                if self.demoTime >= self.duration {
                    if self.loopEnabled {
                        self.demoTime = 0
                    } else {
                        self.isPlaying = false
                    }
                }
            }
            return noErr
        }
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        installTap()
        try? engine.start()
        waveform = WaveformPeaks.peaks(samples: demo.render(duration: 8), buckets: 640)
        duration = 8
        sampleRate = sr
    }

    private func rewireFileGraph() {
        tearDownGraph()
        guard let file else { return }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
        installTap()
        try? engine.start()
    }

    private func tearDownGraph() {
        engine.stop()
        if tapInstalled {
            engine.mainMixerNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if let sourceNode {
            engine.disconnectNodeOutput(sourceNode)
            engine.detach(sourceNode)
            self.sourceNode = nil
        }
        engine.disconnectNodeOutput(player)
        if engine.attachedNodes.contains(player) {
            engine.detach(player)
        }
    }

    private func installTap() {
        let mixer = engine.mainMixerNode
        let format = mixer.outputFormat(forBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.analyze(buffer: buffer)
        }
        tapInstalled = true
    }

    private func analyze(buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            var acc: Float = 0
            for c in 0..<channels {
                acc += data[c][i]
            }
            mono[i] = acc / Float(max(channels, 1))
        }
        let result = analyzer.analyze(samples: mono, sampleRate: Float(buffer.format.sampleRate))
        DispatchQueue.main.async {
            self.levels = result
        }
    }

    private func schedule(from frame: AVAudioFramePosition, file: AVAudioFile) {
        let remaining = file.length - frame
        guard remaining > 0 else {
            if loopEnabled {
                seekFrame = 0
                schedule(from: 0, file: file)
            } else {
                isPlaying = false
            }
            return
        }
        player.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(remaining), at: nil) { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.loopEnabled, self.isPlaying, let file = self.file {
                    self.seekFrame = 0
                    self.schedule(from: 0, file: file)
                    self.player.play()
                } else {
                    self.isPlaying = false
                    self.currentTime = self.duration
                }
            }
        }
    }

    private func startMetering() {
        displayLinkTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tickClock()
        }
        if let displayLinkTimer {
            RunLoop.main.add(displayLinkTimer, forMode: .common)
        }
    }

    private func tickClock() {
        if usingDemo {
            currentTime = demoTime
            return
        }
        guard isPlaying, let nodeTime = player.lastRenderTime, let playerTime = player.playerTime(forNodeTime: nodeTime) else { return }
        let frames = Double(playerTime.sampleTime + seekFrame)
        currentTime = sampleRate > 0 ? frames / sampleRate : 0
    }
}
