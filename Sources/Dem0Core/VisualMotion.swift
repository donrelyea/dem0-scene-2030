import Foundation

public struct MotionPhases: Equatable, Sendable {
    public var cameraPhase: Float
    public var palettePhase: Float
    public var elapsed: Float

    public init(cameraPhase: Float = 0, palettePhase: Float = 0, elapsed: Float = 0) {
        self.cameraPhase = cameraPhase
        self.palettePhase = palettePhase
        self.elapsed = elapsed
    }

    public static func accumulated(
        frames: Int,
        dt: Float,
        cameraSpeed: Float,
        paletteCycle: Float
    ) -> MotionPhases {
        var phases = MotionPhases()
        let steps = max(frames, 0)
        for _ in 0..<steps {
            phases.cameraPhase += dt * (0.35 + cameraSpeed)
            phases.palettePhase += dt * paletteCycle
            phases.elapsed += dt
        }
        return phases
    }
}

public struct SceneBlendState: Equatable, Sendable {
    public var current: SceneKind
    public var outgoing: SceneKind
    /// 0 = fully outgoing, 1 = fully current. 1 when idle.
    public var blend: Float

    public init(current: SceneKind, outgoing: SceneKind? = nil, blend: Float = 1) {
        self.current = current
        self.outgoing = outgoing ?? current
        self.blend = blend
    }

    public var isTransitioning: Bool {
        blend < 0.999 && outgoing != current
    }
}

public struct SceneSequencerSettings: Equatable, Codable, Sendable {
    public var autoCycle: Bool
    public var intervalSeconds: Float
    public var crossfadeSeconds: Float
    public var sceneList: [SceneKind]

    public init(
        autoCycle: Bool = false,
        intervalSeconds: Float = 16,
        crossfadeSeconds: Float = 1.5,
        sceneList: [SceneKind] = SceneKind.allCases
    ) {
        self.autoCycle = autoCycle
        self.intervalSeconds = min(60, max(8, intervalSeconds))
        self.crossfadeSeconds = min(4, max(0.5, crossfadeSeconds))
        self.sceneList = sceneList.isEmpty ? SceneKind.allCases : sceneList
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        autoCycle = try container.decodeIfPresent(Bool.self, forKey: .autoCycle) ?? false
        intervalSeconds = min(60, max(8, try container.decodeIfPresent(Float.self, forKey: .intervalSeconds) ?? 16))
        crossfadeSeconds = min(4, max(0.5, try container.decodeIfPresent(Float.self, forKey: .crossfadeSeconds) ?? 1.5))
        let list = try container.decodeIfPresent([SceneKind].self, forKey: .sceneList) ?? SceneKind.allCases
        sceneList = list.isEmpty ? SceneKind.allCases : list
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(autoCycle, forKey: .autoCycle)
        try container.encode(intervalSeconds, forKey: .intervalSeconds)
        try container.encode(crossfadeSeconds, forKey: .crossfadeSeconds)
        try container.encode(sceneList, forKey: .sceneList)
    }

    enum CodingKeys: String, CodingKey {
        case autoCycle, intervalSeconds, crossfadeSeconds, sceneList
    }
}

public struct RouteSmoother: Sendable {
    private var envelopes: [UUID: Float] = [:]
    private var slewed: [ModulationTarget: Float] = [:]
    private var accumulators: [UUID: Float] = [:]

    public init() {}

    public mutating func reset() {
        envelopes.removeAll()
        slewed.removeAll()
        accumulators.removeAll()
    }

    public mutating func apply(
        preset: VisualizerPreset,
        levels: BandLevels,
        dt: Float
    ) -> VisualizerPreset {
        let dt = max(dt, 1.0 / 240.0)
        let damping = clamp01(preset.motionDamping)
        var next = preset
        var smoothedLevels = levels

        for route in preset.audioRoutes where route.enabled {
            let raw = route.source.value(in: levels)
            let previous = envelopes[route.id] ?? raw
            let attack = max(route.attackMs, 1) * (0.45 + 1.1 * damping) / 1000
            let release = max(route.releaseMs, 1) * (0.45 + 1.1 * damping) / 1000
            let tau = raw > previous ? attack : release
            let coeff = 1 - exp(-dt / max(tau, 1e-4))
            let envelope = previous + (raw - previous) * coeff
            envelopes[route.id] = envelope
            smoothedLevels = write(envelope, source: route.source, into: smoothedLevels)

            let base = baseValue(route.target, in: next)
            let evaluated: Float
            if route.mode == .direct {
                evaluated = route.evaluate(base: base, levels: smoothedLevels)
            } else {
                let drive = clamp01(route.invert ? (1 - envelope) : envelope)
                let amount = clamp01(route.amount)
                let rate = max(route.driftRate.isFinite ? route.driftRate : 0.40, 0.01)
                var accumulator = accumulators[route.id] ?? route.seedDrift(base: baseValue(route.target, in: preset))
                accumulator += dt * route.mode.sign * drive * amount * rate
                if !accumulator.isFinite {
                    accumulator = route.seedDrift(base: base)
                }
                // Keep the phase finite across very long sessions without a visible snap.
                if abs(accumulator) > 4096 {
                    accumulator = accumulator.truncatingRemainder(dividingBy: 256)
                }
                accumulators[route.id] = accumulator
                evaluated = route.mapDrift(accumulator)
            }
            let applied: Float
            if route.target.isStructural {
                let previousValue = slewed[route.target] ?? baseValue(route.target, in: preset)
                let width = max(route.target.defaultRange.upperBound - route.target.defaultRange.lowerBound, 0.05)
                let maxDelta = width * lerp(3.2, 0.28, damping) * dt
                let delta = min(max(evaluated - previousValue, -maxDelta), maxDelta)
                applied = previousValue + delta
                slewed[route.target] = applied.isFinite ? applied : previousValue
            } else {
                applied = evaluated.isFinite ? evaluated : base
            }
            next = write(applied, target: route.target, into: next)
        }

        // Drop envelopes for deleted routes.
        let liveIDs = Set(preset.audioRoutes.map(\.id))
        envelopes = envelopes.filter { liveIDs.contains($0.key) }
        accumulators = accumulators.filter { liveIDs.contains($0.key) }
        return next
    }

    private func write(_ value: Float, source: ModulationSource, into levels: BandLevels) -> BandLevels {
        var next = levels
        switch source {
        case .loudnessDB:
            // Reconstruct an RMS that yields the smoothed normalized loudness.
            let db = -60 + 60 * clamp01(value)
            next.rms = pow(10, db / 20)
        case .sub: next.sub = value
        case .bass: next.bass = value
        case .mid: next.mid = value
        case .highMid: next.highMid = value
        case .air: next.air = value
        case .onset: next.onset = value
        case .drumPulse: next.drumPulse = value
        }
        return next
    }

    private func baseValue(_ target: ModulationTarget, in preset: VisualizerPreset) -> Float {
        preset.modulatedValue(for: target, levels: .zero, applyRoutes: false, respectGlitchFXGate: false)
    }

    private func write(_ value: Float, target: ModulationTarget, into preset: VisualizerPreset) -> VisualizerPreset {
        var next = preset
        switch target {
        case .mandelbulbPower: next.scene.mandelbulbPower = value
        case .cameraSpeed: next.scene.cameraSpeed = value
        case .warpFold: next.scene.warpFold = value
        case .pulsateZoom: next.scene.pulsateZoom = value
        case .glow: next.scene.glow = value
        case .foldRecursion: next.scene.foldRecursion = value
        case .tubeRadius: next.scene.tubeRadius = value
        case .twist: next.scene.twist = value
        case .paletteCycleSpeed: next.palette.cycleSpeed = value
        case .palettePhaseOffset: next.palette.phaseOffset = value
        case .feedback: next.glitch.feedback = value
        case .chromatic: next.glitch.chromatic = value
        case .vhsTear: next.glitch.vhsTear = value
        case .blockDisplace: next.glitch.blockDisplace = value
        case .ferrofluidSpikes: next.scene.ferrofluidSpikePulse = value
        case .ferrofluidCore: next.scene.ferrofluidCorePulse = value
        }
        return next
    }
}

public struct DrumPulseState: Equatable, Sendable {
    public var pulse: Float
    public var waveAge0: Float
    public var waveAge1: Float
    public var waveAge2: Float

    public init(pulse: Float = 0, waveAge0: Float = 8, waveAge1: Float = 8, waveAge2: Float = 8) {
        self.pulse = pulse
        self.waveAge0 = waveAge0
        self.waveAge1 = waveAge1
        self.waveAge2 = waveAge2
    }
}

public struct DrumPulseEngine: Sendable {
    public private(set) var state = DrumPulseState()
    private var previousTrigger: Float = 0
    private var nextSlot = 0
    private var cooldown: Float = 0

    public init() {}

    public mutating func reset() {
        state = DrumPulseState()
        previousTrigger = 0
        nextSlot = 0
        cooldown = 0
    }

    @discardableResult
    public mutating func step(dt: Float, levels: BandLevels) -> DrumPulseState {
        let dt = dt.isFinite ? min(max(dt, 0), 0.1) : Float(1.0 / 60.0)
        let trigger = max(levels.onset, max(levels.bass * 0.9, levels.highMid * 0.55))
        let rising = trigger > previousTrigger + 0.10 && trigger > 0.32 && cooldown <= 0
        previousTrigger = trigger
        cooldown = max(0, cooldown - dt)

        if rising {
            state.pulse = max(state.pulse, min(1, 0.55 + trigger * 0.45))
            switch nextSlot {
            case 0: state.waveAge0 = 0
            case 1: state.waveAge1 = 0
            default: state.waveAge2 = 0
            }
            nextSlot = (nextSlot + 1) % 3
            cooldown = 0.08
        } else if trigger > state.pulse {
            let attack: Float = 1 - exp(-dt / 0.018)
            state.pulse += (trigger - state.pulse) * attack
        }

        let decay: Float = exp(-dt / 0.35)
        state.pulse *= decay
        if state.pulse < 0.0005 { state.pulse = 0 }

        state.waveAge0 += dt
        state.waveAge1 += dt
        state.waveAge2 += dt
        return state
    }
}

public final class VisualMotionEngine: @unchecked Sendable {
    public private(set) var phases = MotionPhases()
    public private(set) var blend: SceneBlendState
    public private(set) var appliedPreset: VisualizerPreset
    public private(set) var drums = DrumPulseState()

    private var smoother = RouteSmoother()
    private var drumEngine = DrumPulseEngine()
    private var holdTime: Float = 0
    private var transitionTime: Float = 0
    private var lastRequestedScene: SceneKind
    private var transitionStartedThisStep = false

    public init(preset: VisualizerPreset = .default) {
        appliedPreset = preset
        blend = SceneBlendState(current: preset.scene.scene)
        lastRequestedScene = preset.scene.scene
    }

    public func reset(preset: VisualizerPreset) {
        phases = MotionPhases()
        smoother.reset()
        drumEngine.reset()
        drums = drumEngine.state
        appliedPreset = preset
        blend = SceneBlendState(current: preset.scene.scene)
        lastRequestedScene = preset.scene.scene
        holdTime = 0
        transitionTime = 0
    }

    @discardableResult
    public func step(dt: Float, preset: VisualizerPreset, audio: BandLevels) -> VisualizerPreset {
        let dt = dt.isFinite ? min(max(dt, 0), 0.1) : Float(1.0 / 60.0)
        drums = drumEngine.step(dt: dt, levels: audio)
        var routedAudio = audio
        routedAudio.drumPulse = drums.pulse
        appliedPreset = smoother.apply(preset: preset, levels: routedAudio, dt: dt)

        transitionStartedThisStep = false
        if preset.scene.scene != lastRequestedScene {
            // A host preset can lag one frame behind auto-cycle and still report the outgoing scene.
            // Restarting the transition toward that stale scene flashes the destination, then hides it.
            let staleOutgoing = blend.isTransitioning && preset.scene.scene == blend.outgoing
            if !staleOutgoing {
                beginTransition(to: preset.scene.scene, duration: preset.sequencer.crossfadeSeconds)
                lastRequestedScene = preset.scene.scene
                holdTime = 0
            }
        }

        if blend.isTransitioning {
            if transitionStartedThisStep {
                blend.blend = 0
            } else {
                transitionTime += dt
                let duration = max(preset.sequencer.crossfadeSeconds, 0.5)
                blend.blend = clamp01(transitionTime / duration)
                if blend.blend >= 0.999 {
                    blend = SceneBlendState(current: blend.current)
                    transitionTime = 0
                }
            }
        } else if preset.sequencer.autoCycle {
            holdTime += dt
            if holdTime >= preset.sequencer.intervalSeconds {
                let nextScene = nextAutoScene(after: blend.current, list: preset.sequencer.sceneList)
                beginTransition(to: nextScene, duration: preset.sequencer.crossfadeSeconds)
                lastRequestedScene = nextScene
                holdTime = 0
            }
        }

        let speed = appliedPreset.scene.cameraSpeed * (
            1 + appliedPreset.modulation.cameraSpeed * (audio.bass * 0.8 + audio.onset * 0.5)
        )
        phases.cameraPhase += dt * (0.35 + max(speed, 0))
        phases.palettePhase += dt * max(appliedPreset.palette.cycleSpeed, 0)
        phases.elapsed += dt
        appliedPreset.scene.scene = blend.current
        return appliedPreset
    }

    private func beginTransition(to scene: SceneKind, duration: Float) {
        guard scene != blend.current else { return }
        if blend.isTransitioning {
            blend.outgoing = blend.current
        } else {
            blend.outgoing = blend.current
        }
        blend.current = scene
        blend.blend = 0
        transitionTime = 0
        transitionStartedThisStep = true
        _ = duration
    }

    private func nextAutoScene(after current: SceneKind, list: [SceneKind]) -> SceneKind {
        let scenes = list.isEmpty ? SceneKind.allCases : list
        guard let index = scenes.firstIndex(of: current) else { return scenes[0] }
        return scenes[(index + 1) % scenes.count]
    }
}

extension ModulationTarget {
    public var isStructural: Bool {
        switch self {
        case .mandelbulbPower, .foldRecursion, .warpFold, .tubeRadius, .twist:
            return true
        default:
            return false
        }
    }
}
