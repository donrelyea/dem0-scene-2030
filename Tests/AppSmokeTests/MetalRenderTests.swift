import XCTest
import Metal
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

        for scene in [SceneKind.liquidChrome, .fractalTunnel, .mengerCathedral, .truchetRotozoom, .ferrofluidOrb, .shockwaveTerrain, .laserRibbon, .cymaticMandala, .spectrumArena, .voronoiCrystal, .solarCore, .hyperbolicEscher, .cyberVault] {
            let means = render(renderer, palette: .amigaNeon, frames: 3, scene: scene)
            XCTAssertGreaterThan(means.r + means.g + means.b, 0.04, "\(scene.title) rendered a blank frame")
            XCTAssertGreaterThan(max(means.r, means.g, means.b), 0.03, "\(scene.title) lost visible color")
            XCTAssertTrue(means.r.isFinite && means.g.isFinite && means.b.isFinite, "\(scene.title) produced NaN")
            let chroma = abs(means.r - means.g) + abs(means.g - means.b) + abs(means.b - means.r)
            XCTAssertGreaterThan(chroma, 0.01, "\(scene.title) collapsed toward monochrome")
        }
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
        let width = 64
        let height = 36
        let pixels = renderer.renderBGRAFrames(
            width: width,
            height: height,
            frames: frames,
            preset: preset,
            audio: audio
        )
        XCTAssertEqual(pixels.count, width * height * 4)
        var r: Float = 0
        var g: Float = 0
        var b: Float = 0
        let count = Float(width * height)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let bb = Float(pixels[i]) / 255
            let gg = Float(pixels[i + 1]) / 255
            let rr = Float(pixels[i + 2]) / 255
            b += bb
            g += gg
            r += rr
        }
        return Means(r: r / count, g: g / count, b: b / count)
    }
}
