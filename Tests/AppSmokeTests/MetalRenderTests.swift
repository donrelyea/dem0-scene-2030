import XCTest
import Metal
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Dem0Core
@testable import dem0_scene_2030

final class MetalRenderTests: XCTestCase {
    func testPaletteChannelsAreNotMonochromeGreen() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        let amiga = render(renderer, palette: .amigaNeon, frames: 4)
        XCTAssertGreaterThan(amiga.r, 0.08, "Amiga Neon lost the red channel")
        XCTAssertGreaterThan(amiga.g, 0.08, "Amiga Neon lost the green channel")
        XCTAssertGreaterThan(amiga.b, 0.08, "Amiga Neon lost the blue channel")
        XCTAssertFalse(amiga.r < 0.02 && amiga.b < 0.02 && amiga.g > 0.2, "Amiga Neon collapsed to monochrome green")

        let amber = render(renderer, palette: .phosphorAmber, frames: 30)
        XCTAssertGreaterThan(amber.r, amber.g, "Phosphor Amber should be warmer than green")
        XCTAssertGreaterThan(amber.r, amber.b, "Phosphor Amber should be warmer than blue")
        XCTAssertLessThan(max(amber.r, amber.g, amber.b), 0.85, "Phosphor Amber flooded to solid bright after feedback")

        let cyber = render(renderer, palette: .cyberCyanMagenta, frames: 4)
        XCTAssertGreaterThan(cyber.r, 0.08, "Cyber Cyan/Magenta lost the red channel")
        XCTAssertGreaterThan(cyber.b, 0.08, "Cyber Cyan/Magenta lost the blue channel")
        XCTAssertFalse(cyber.r < 0.02 && cyber.b < 0.02 && cyber.g > 0.2, "Cyber Cyan/Magenta collapsed to monochrome green")

        for scene in [SceneKind.liquidChrome, .fractalTunnel, .mengerCathedral, .truchetRotozoom, .ferrofluidOrb, .shockwaveTerrain, .laserRibbon, .cymaticMandala, .spectrumArena, .voronoiCrystal, .solarCore, .hyperbolicEscher, .cyberVault, .hilbertFlythrough] {
            let means = render(renderer, palette: .amigaNeon, frames: 3, scene: scene)
            XCTAssertGreaterThan(means.r + means.g + means.b, 0.04, "\(scene.title) rendered a blank frame")
            XCTAssertGreaterThan(max(means.r, means.g, means.b), 0.03, "\(scene.title) lost visible color")
            XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite, "\(scene.title) produced NaN")
            let chroma = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
            XCTAssertGreaterThan(chroma, 0.01, "\(scene.title) collapsed toward monochrome")
        }
    }

    func testDisabledGlitchFXRendersWithoutTearDistortion() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        var clean = VisualizerPreset.default
        clean.scene.scene = .plasma
        clean.glitch.feedback = 0
        clean.glitch.bloom = 0.2
        clean.glitch.glitchFXEnabled = false
        clean.glitch.chromatic = 0
        clean.glitch.scanlines = 0
        clean.glitch.curvature = 0
        clean.glitch.vignette = 0
        clean.glitch.vhsTear = 0
        clean.glitch.tracking = 0
        clean.glitch.blockDisplace = 0
        clean.glitch.datamosh = 0
        clean.glitch.bitCrush = 0
        clean.glitch.dither = 0
        clean.glitch.grain = 0

        var bypassed = clean
        bypassed.glitch.chromatic = 0.95
        bypassed.glitch.scanlines = 0.9
        bypassed.glitch.curvature = 0.85
        bypassed.glitch.vignette = 0.8
        bypassed.glitch.vhsTear = 1.0
        bypassed.glitch.tracking = 0.9
        bypassed.glitch.blockDisplace = 1.0
        bypassed.glitch.datamosh = 0.95
        bypassed.glitch.bitCrush = 0.9
        bypassed.glitch.dither = 0.85
        bypassed.glitch.grain = 0.9
        bypassed.modulation.glitchTrigger = 1
        bypassed.audioRoutes = [
            ParameterRoute(source: .bass, target: .chromatic, amount: 1, minValue: 0.4, maxValue: 1),
            ParameterRoute(source: .onset, target: .vhsTear, amount: 1, minValue: 0.4, maxValue: 1),
            ParameterRoute(source: .drumPulse, target: .blockDisplace, amount: 1, minValue: 0.4, maxValue: 1)
        ]

        var distorted = bypassed
        distorted.glitch.glitchFXEnabled = true

        let audio = BandLevels(sub: 0.85, bass: 0.92, mid: 0.55, highMid: 0.48, air: 0.3, onset: 0.9, rms: 0.8, drumPulse: 0.9)
        let cleanPixels = renderer.renderBGRAFrames(width: 64, height: 36, frames: 4, preset: clean, audio: audio)
        let bypassedPixels = renderer.renderBGRAFrames(width: 64, height: 36, frames: 4, preset: bypassed, audio: audio)
        let distortedPixels = renderer.renderBGRAFrames(width: 64, height: 36, frames: 4, preset: distorted, audio: audio)

        let bypassDelta = meanAbsDelta(cleanPixels, bypassedPixels)
        let distortDelta = meanAbsDelta(cleanPixels, distortedPixels)
        XCTAssertLessThan(bypassDelta, Float(0.02), "Disabled Glitch & Tear FX still distorted the frame")
        XCTAssertGreaterThan(distortDelta, bypassDelta + Float(0.01), "Enabled glitch sliders did not change the rendered frame")

        let means = means(from: bypassedPixels)
        XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite)
        XCTAssertGreaterThan(means.r + means.g + means.b, Float(0.04), "Disabled glitch FX rendered a blank frame")
        XCTAssertEqual(bypassed.glitch.vhsTear, 1.0, accuracy: 0.0001)
        XCTAssertEqual(bypassed.glitch.chromatic, 0.95, accuracy: 0.0001)
    }

    func testSpectrumArenaIsBrightAndColorfulEvenWhenQuiet() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        let quiet = BandLevels(sub: 0.04, bass: 0.05, mid: 0.04, highMid: 0.03, air: 0.02, onset: 0.0, rms: 0.04)
        let means = render(renderer, palette: .amigaNeon, frames: 4, scene: .spectrumArena, audio: quiet)
        let luma: Float = 0.2126 * means.r + 0.7152 * means.g + 0.0722 * means.b
        let chroma: Float = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
        XCTAssertGreaterThan(luma, 0.08, "Spectrum Arena stayed near-black on a quiet passage")
        XCTAssertGreaterThan(means.r + means.g + means.b, 0.22, "Spectrum Arena mean brightness was too low")
        XCTAssertGreaterThan(chroma, 0.03, "Spectrum Arena lost color saturation")
        XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite)
    }

    func testFerrofluidOrbQuietAndDrumHitStayVisibleAndDistinct() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        let quietAudio = BandLevels(sub: 0.04, bass: 0.05, mid: 0.04, highMid: 0.03, air: 0.02, onset: 0.0, rms: 0.04)
        let hitAudio = BandLevels(sub: 0.92, bass: 0.96, mid: 0.45, highMid: 0.72, air: 0.28, onset: 0.95, rms: 0.88)
        let quietPixels = renderPixels(renderer, palette: .amigaNeon, frames: 8, scene: .ferrofluidOrb, audio: quietAudio)
        let hitPixels = renderPixels(renderer, palette: .amigaNeon, frames: 8, scene: .ferrofluidOrb, audio: hitAudio)
        let quiet = means(from: quietPixels)
        let hit = means(from: hitPixels)

        assertVisibleFerro(quiet, label: "quiet")
        assertVisibleFerro(hit, label: "drum hit")

        XCTAssertEqual(quietPixels.count, hitPixels.count)
        var delta: Float = 0
        let count = Float(max(quietPixels.count / 4, 1))
        for i in stride(from: 0, to: quietPixels.count, by: 4) {
            let db = abs(Float(quietPixels[i]) - Float(hitPixels[i])) / Float(255)
            let dg = abs(Float(quietPixels[i + 1]) - Float(hitPixels[i + 1])) / Float(255)
            let dr = abs(Float(quietPixels[i + 2]) - Float(hitPixels[i + 2])) / Float(255)
            delta += (dr + dg + db) / Float(3)
        }
        delta /= count
        XCTAssertGreaterThan(delta, Float(0.012), "A drum hit did not change the ferrofluid orb")
        XCTAssertLessThan(delta, Float(0.55), "A drum hit flooded or collapsed the ferrofluid frame")
    }

    func testCrossfadeFirstFrameMatchesOutgoingScene() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        var fromPreset = VisualizerPreset.default
        fromPreset.scene.scene = .plasma
        fromPreset.glitch.feedback = 0
        fromPreset.sequencer.crossfadeSeconds = 1.0
        var toPreset = fromPreset
        toPreset.scene.scene = .mandelbulb

        let audio = BandLevels(sub: 0.3, bass: 0.35, mid: 0.3, highMid: 0.2, air: 0.15, onset: 0.05, rms: 0.3)
        let width = 64
        let height = 36
        let fromPixels = renderer.renderBGRAFrames(width: width, height: height, frames: 7, preset: fromPreset, audio: audio)
        let toPixels = renderer.renderBGRAFrames(width: width, height: height, frames: 7, preset: toPreset, audio: audio)

        let fadePixels = renderer.renderBGRAFrames(
            width: width,
            height: height,
            frames: 7,
            preset: fromPreset,
            presetForFrame: { frame in
                frame >= 6 ? toPreset : fromPreset
            },
            audioForFrame: { _ in audio }
        )

        XCTAssertEqual(renderer.sceneBlend.outgoing, .plasma)
        XCTAssertEqual(renderer.sceneBlend.current, .mandelbulb)
        XCTAssertEqual(renderer.sceneBlend.blend, 0, accuracy: 0.0001)

        let fromDelta = meanAbsDelta(fadePixels, fromPixels)
        let toDelta = meanAbsDelta(fadePixels, toPixels)
        XCTAssertLessThan(fromDelta, toDelta, "First crossfade frame flashed the destination scene")
        XCTAssertLessThan(fromDelta, Float(0.08), "First crossfade frame drifted away from the outgoing scene")
    }

    func testLSystemStaysVisibleAcrossLongPlayback() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        var preset = VisualizerPreset.default
        preset.scene.scene = .lSystem
        preset.glitch.feedback = 0.12
        preset.audioRoutes = VisualizerPreset.recommendedGroove(for: .lSystem)
        let audio = BandLevels(sub: 0.55, bass: 0.72, mid: 0.48, highMid: 0.36, air: 0.22, onset: 0.4, rms: 0.6)
        let width = 96
        let height = 54
        let stamps: [Float] = [0, 15, 60, 300]
        var frames: [Float: [UInt8]] = [:]
        for stamp in stamps {
            let pixels = renderer.renderBGRAFrame(
                width: width,
                height: height,
                time: stamp,
                preset: preset,
                audio: audio
            )
            XCTAssertEqual(pixels.count, width * height * 4, "L-System frame at \(stamp)s was empty")
            let means = means(from: pixels)
            let luma = 0.2126 * means.r + 0.7152 * means.g + 0.0722 * means.b
            var lit = 0
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let sum = Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])
                if sum > 40 { lit += 1 }
            }
            let litFraction = Float(lit) / Float(max(width * height, 1))
            XCTAssertGreaterThan(luma, 0.04, "L-System at \(stamp)s went dark")
            XCTAssertGreaterThan(means.r + means.g + means.b, 0.10, "L-System at \(stamp)s was too dim")
            XCTAssertGreaterThan(litFraction, 0.04, "L-System at \(stamp)s lost its visible branches")
            var leftLit = 0
            var rightLit = 0
            let half = width / 2
            for y in 0..<height {
                for x in 0..<width {
                    let i = (y * width + x) * 4
                    let sum = Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])
                    if sum > 40 {
                        if x < half { leftLit += 1 } else { rightLit += 1 }
                    }
                }
            }
            let halfPixels = Float(max(half * height, 1))
            XCTAssertGreaterThan(Float(leftLit) / halfPixels, 0.03, "L-System at \(stamp)s left the left half empty")
            XCTAssertGreaterThan(Float(rightLit) / halfPixels, 0.03, "L-System at \(stamp)s left the right half empty")
            let chroma = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
            XCTAssertGreaterThan(chroma, 0.02, "L-System at \(stamp)s collapsed toward monochrome")
            frames[stamp] = pixels
        }

        let early = frames[0] ?? []
        let later = frames[15] ?? []
        XCTAssertGreaterThan(meanAbsDelta(early, later), Float(0.004), "L-System did not animate between 0s and 15s")
    }

    func testHilbertFlythroughStaysLitAndVisibleAcrossLongPlayback() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        var preset = VisualizerPreset.default
        preset.scene.scene = .hilbertFlythrough
        preset.glitch.feedback = 0.10
        preset.audioRoutes = VisualizerPreset.recommendedGroove(for: .hilbertFlythrough)
        let audio = BandLevels(sub: 0.55, bass: 0.72, mid: 0.48, highMid: 0.36, air: 0.22, onset: 0.4, rms: 0.6)
        let width = 96
        let height = 54
        let stamps: [Float] = [0, 15, 60, 300]
        var frames: [Float: [UInt8]] = [:]
        for stamp in stamps {
            let pixels = renderer.renderBGRAFrame(
                width: width,
                height: height,
                time: stamp,
                preset: preset,
                audio: audio
            )
            XCTAssertEqual(pixels.count, width * height * 4, "Hilbert Fly-Through frame at \(stamp)s was empty")
            let means = means(from: pixels)
            let luma = 0.2126 * means.r + 0.7152 * means.g + 0.0722 * means.b
            var lit = 0
            var centerLit = 0
            var leftLit = 0
            var rightLit = 0
            var darkWall = 0
            var flooded = 0
            let half = width / 2
            let cx0 = width / 3
            let cx1 = (width * 2) / 3
            let cy0 = height / 4
            let cy1 = (height * 3) / 4
            for y in 0..<height {
                for x in 0..<width {
                    let i = (y * width + x) * 4
                    let sum = Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])
                    let pixelLuma = (0.0722 * Float(pixels[i]) + 0.7152 * Float(pixels[i + 1]) + 0.2126 * Float(pixels[i + 2])) / 255
                    if sum > 40 {
                        lit += 1
                        if x < half { leftLit += 1 } else { rightLit += 1 }
                        if x >= cx0 && x < cx1 && y >= cy0 && y < cy1 { centerLit += 1 }
                    }
                    if pixelLuma < 0.20 { darkWall += 1 }
                    if pixelLuma > 0.42 { flooded += 1 }
                }
            }
            let pixelCount = Float(max(width * height, 1))
            let litFraction = Float(lit) / pixelCount
            let halfPixels = Float(max(half * height, 1))
            let centerPixels = Float(max((cx1 - cx0) * (cy1 - cy0), 1))
            XCTAssertGreaterThan(luma, 0.035, "Hilbert Fly-Through at \(stamp)s went dark")
            XCTAssertGreaterThan(means.r + means.g + means.b, 0.09, "Hilbert Fly-Through at \(stamp)s was too dim")
            XCTAssertGreaterThan(litFraction, 0.08, "Hilbert Fly-Through at \(stamp)s lost its tunnel walls")
            XCTAssertGreaterThan(Float(centerLit) / centerPixels, 0.08, "Hilbert Fly-Through at \(stamp)s left the frame uncentered")
            XCTAssertGreaterThan(Float(leftLit) / halfPixels, 0.04, "Hilbert Fly-Through at \(stamp)s left the left half empty")
            XCTAssertGreaterThan(Float(rightLit) / halfPixels, 0.04, "Hilbert Fly-Through at \(stamp)s left the right half empty")
            XCTAssertLessThan(luma, 0.32, "Hilbert Fly-Through at \(stamp)s flooded the tunnel walls")
            XCTAssertGreaterThan(Float(darkWall) / pixelCount, 0.36, "Hilbert Fly-Through at \(stamp)s lost its dark metal walls")
            XCTAssertLessThan(Float(flooded) / pixelCount, 0.42, "Hilbert Fly-Through at \(stamp)s covered too much of the tunnel with glow")
            let chroma = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
            XCTAssertGreaterThan(chroma, 0.02, "Hilbert Fly-Through at \(stamp)s collapsed toward monochrome")
            XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite, "Hilbert Fly-Through at \(stamp)s produced NaN")
            frames[stamp] = pixels
        }

        let early = frames[0] ?? []
        let later = frames[15] ?? []
        XCTAssertGreaterThan(meanAbsDelta(early, later), Float(0.004), "Hilbert Fly-Through did not animate between 0s and 15s")
    }

    func testShockwaveTerrainPumpsWithBassAndDrumHits() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        var preset = VisualizerPreset.default
        preset.scene.scene = .shockwaveTerrain
        preset.glitch.feedback = 0.08
        preset.audioRoutes = VisualizerPreset.recommendedGroove(for: .shockwaveTerrain)
        let quiet = BandLevels(sub: 0.06, bass: 0.07, mid: 0.08, highMid: 0.06, air: 0.04, onset: 0.0, rms: 0.06)
        let hit = BandLevels(sub: 0.92, bass: 0.96, mid: 0.55, highMid: 0.62, air: 0.28, onset: 0.95, rms: 0.88, drumPulse: 0.94)
        let quietPixels = renderer.renderBGRAFrame(width: 96, height: 54, time: 2.0, preset: preset, audio: quiet)
        let hitPixels = renderer.renderBGRAFrame(width: 96, height: 54, time: 2.0, preset: preset, audio: hit)
        XCTAssertEqual(quietPixels.count, 96 * 54 * 4)
        XCTAssertEqual(hitPixels.count, quietPixels.count)

        let quietMeans = means(from: quietPixels)
        let hitMeans = means(from: hitPixels)
        XCTAssertGreaterThan(quietMeans.r + quietMeans.g + quietMeans.b, 0.10, "Shockwave Terrain stayed too dark when quiet")
        XCTAssertGreaterThan(hitMeans.r + hitMeans.g + hitMeans.b, 0.10, "Shockwave Terrain stayed too dark on a drum hit")
        let quietChroma = abs(quietMeans.r - quietMeans.g) + abs(quietMeans.g - quietMeans.b) + abs(quietMeans.b - quietMeans.r)
        XCTAssertGreaterThan(quietChroma, 0.02, "Shockwave Terrain lost height-mapped palette color")
        XCTAssertGreaterThan(meanAbsDelta(quietPixels, hitPixels), Float(0.010), "Shockwave Terrain hills did not pump on bass and drum hits")
    }

    func testCaptureAllSceneSnapshots() throws {
        guard let directory = ProcessInfo.processInfo.environment["DEM0_SNAPSHOT_DIR"], !directory.isEmpty else {
            return
        }
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }
        guard let renderer = MetalRenderer() else {
            throw XCTSkip("Metal renderer unavailable")
        }

        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let width = 640
        let height = 360
        let warmupFrames = 12
        let hitLeadFrames = 3
        let rms = pow(Float(10), Float(-12) / Float(20))
        let midSong = BandLevels(
            sub: 0.45,
            bass: 0.55,
            mid: 0.45,
            highMid: 0.40,
            air: 0.35,
            onset: 0.12,
            rms: rms
        )
        let drumHit = BandLevels(
            sub: 0.80,
            bass: 0.92,
            mid: 0.50,
            highMid: 0.74,
            air: 0.40,
            onset: 0.96,
            rms: max(rms, Float(0.72))
        )
        let calm = BandLevels(
            sub: 0.18,
            bass: 0.16,
            mid: 0.14,
            highMid: 0.10,
            air: 0.08,
            onset: 0.0,
            rms: pow(Float(10), Float(-28) / Float(20))
        )

        for scene in SceneKind.allCases {
            var preset = VisualizerPreset.default
            preset.scene.scene = scene
            let pixels = renderer.renderBGRAFrames(
                width: width,
                height: height,
                frames: warmupFrames + hitLeadFrames,
                preset: preset
            ) { frame in
                frame >= warmupFrames ? drumHit : midSong
            }
            XCTAssertEqual(pixels.count, width * height * 4, "\(scene.title) snapshot was empty")
            let name = String(format: "%02d-%@.png", scene.rawValue, String(describing: scene))
            try writeSRGBPNG(pixels, width: width, height: height, to: output.appendingPathComponent(name))
        }

        var ferro = VisualizerPreset.default
        ferro.scene.scene = .ferrofluidOrb
        let calmPixels = renderer.renderBGRAFrames(
            width: width,
            height: height,
            frames: warmupFrames,
            preset: ferro
        ) { _ in calm }
        let hitPixels = renderer.renderBGRAFrames(
            width: width,
            height: height,
            frames: warmupFrames + hitLeadFrames,
            preset: ferro
        ) { frame in
            frame >= warmupFrames ? drumHit : midSong
        }
        try writeSRGBPNG(calmPixels, width: width, height: height, to: output.appendingPathComponent("10-ferrofluidOrb-calm.png"))
        try writeSRGBPNG(hitPixels, width: width, height: height, to: output.appendingPathComponent("10-ferrofluidOrb-drumHit.png"))
    }

    /// Writes the post-processed BGRA8 buffer as an sRGB PNG without swapping channels.
    private func writeSRGBPNG(_ pixels: [UInt8], width: Int, height: Int, to url: URL) throws {
        XCTAssertEqual(pixels.count, width * height * 4)
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else {
            XCTFail("Could not wrap snapshot pixels for \(url.lastPathComponent)")
            return
        }
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.union(.init(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
        guard
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let image = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            ),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            XCTFail("Could not create sRGB PNG \(url.lastPathComponent)")
            return
        }
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination), "Failed to write \(url.lastPathComponent)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    private func assertVisibleFerro(_ means: Means, label: String) {
        let luma: Float = 0.2126 * means.r + 0.7152 * means.g + 0.0722 * means.b
        let chroma: Float = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
        XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite, "Ferrofluid \(label) produced NaN")
        XCTAssertGreaterThan(luma, Float(0.06), "Ferrofluid \(label) frame was near-black")
        XCTAssertGreaterThan(means.r + means.g + means.b, Float(0.16), "Ferrofluid \(label) frame was too dark")
        XCTAssertLessThan(max(means.r, means.g, means.b), Float(0.92), "Ferrofluid \(label) frame flooded bright")
        XCTAssertGreaterThan(chroma, Float(0.02), "Ferrofluid \(label) frame lost color")
    }

    private struct Means {
        var r: Float
        var g: Float
        var b: Float
    }

    private func render(
        _ renderer: MetalRenderer,
        palette: PalettePreset,
        frames: Int,
        scene: SceneKind = .plasma,
        audio: BandLevels = BandLevels(sub: 0.4, bass: 0.5, mid: 0.4, highMid: 0.3, air: 0.2, onset: 0.2, rms: 0.4)
    ) -> Means {
        var preset = VisualizerPreset.default
        preset.palette = palette.palette
        preset.palettePreset = palette
        preset.scene.scene = scene
        preset.glitch.feedback = 0.28
        let pixels = renderPixels(renderer, palette: palette, frames: frames, scene: scene, audio: audio, preset: preset)
        return means(from: pixels)
    }

    private func renderPixels(
        _ renderer: MetalRenderer,
        palette: PalettePreset,
        frames: Int,
        scene: SceneKind,
        audio: BandLevels,
        preset: VisualizerPreset? = nil
    ) -> [UInt8] {
        var next = preset ?? VisualizerPreset.default
        if preset == nil {
            next.palette = palette.palette
            next.palettePreset = palette
            next.scene.scene = scene
            next.glitch.feedback = 0.28
        }
        let width = 64
        let height = 36
        let pixels = renderer.renderBGRAFrames(
            width: width,
            height: height,
            frames: frames,
            preset: next,
            audio: audio
        )
        XCTAssertEqual(pixels.count, width * height * 4)
        return pixels
    }

    private func meanAbsDelta(_ a: [UInt8], _ b: [UInt8]) -> Float {
        let count = min(a.count, b.count)
        guard count > 0 else { return 1 }
        var sum: Float = 0
        for i in 0..<count {
            sum += abs(Float(a[i]) - Float(b[i])) / Float(255)
        }
        return sum / Float(count)
    }

    private func means(from pixels: [UInt8]) -> Means {
        var r: Float = 0
        var g: Float = 0
        var b: Float = 0
        let count = Float(max(pixels.count / 4, 1))
        for i in stride(from: 0, to: pixels.count, by: 4) {
            b += Float(pixels[i]) / Float(255)
            g += Float(pixels[i + 1]) / Float(255)
            r += Float(pixels[i + 2]) / Float(255)
        }
        return Means(r: r / count, g: g / count, b: b / count)
    }
}
