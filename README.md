# dem0-scene-2030

Pure-math Metal fractal and 90s-demoscene audio-reactive music visualizer for macOS.

Every pixel is procedural GPU math. There are no bitmaps and no external textures. The app is a native Swift + SwiftUI + Metal + AVFoundation build with zero third-party dependencies.

## Features

- Twenty fullscreen Metal generators, including Hilbert torus, Hilbert torus fly-through, kaleidoscopic L-System, Mandelbulb, spectrum arena, Voronoi crystal lattice, solar plasma core, hyperbolic Escher kaleidoscope, shockwave cyber terrain, and cyber rain vault
- Cosine palette engine with live RGB coefficients, gradient preview, cycle controls, and sixteen demoscene presets
- 5-band audio analysis with adaptive AGC, logarithmic compression, asymmetric smoothing, and spectral-flux onsets
- Built-in synthetic demo pulse, waveform scrubber, transport, and drag-and-drop WAV / AIFF / MP3 / M4A / FLAC
- Multi-pass glitch chain: feedback trails, chromatic aberration, CRT scanlines and curvature, VHS tear, block displacement, bit-crush, grain, and bloom
- Deterministic offline export to 1080p or 4K, 30/60 fps, 16:9 / 9:16 / 1:1, H.264 MP4 or HEVC MOV

## Requirements

- macOS 13.0 or later
- Xcode 15+ or Swift 5.9+ command-line tools (Xcode 16 on GitHub `macos-15` is supported)
- Apple Silicon or Intel; CI builds a universal `arm64` + `x86_64` binary

## Build

```bash
swift test
bash scripts/build-app.sh
open dist/dem0-scene-2030.app
```

The build script compiles `Shaders/*.metal` into `default.metallib`, generates a procedural `AppIcon.icns` (no committed bitmaps), and assembles `dist/dem0-scene-2030.app`.

## Signing and notarization

`scripts/sign-and-notarize.sh` signs with Developer ID and notarizes when all of these environment variables are set:

- `MACOS_CERT_P12_BASE64`
- `MACOS_CERT_PASSWORD`
- `APPLE_API_KEY_P8_BASE64`
- `APPLE_API_KEY_ID`
- `APPLE_API_ISSUER_ID`
- `APPLE_TEAM_ID`

If any secret is missing, the script ad-hoc signs the app and still writes `dem0-scene-2030-macOS.zip`.

## Presets

JSON presets live in `~/Library/Application Support/dem0-scene-2030/Presets/`.

## License

Public repository for `donrelyea/dem0-scene-2030`.
