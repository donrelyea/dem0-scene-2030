import SwiftUI
import Dem0Core

struct WaveformView: View {
    let peaks: [Float]
    let progress: Double
    var onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.panelAlt)
                Canvas { context, size in
                    guard !peaks.isEmpty else { return }
                    let mid = size.height / 2
                    let step = size.width / CGFloat(peaks.count)
                    var path = Path()
                    for (i, peak) in peaks.enumerated() {
                        let x = CGFloat(i) * step
                        let amp = CGFloat(peak) * (mid - 2)
                        path.move(to: CGPoint(x: x, y: mid - amp))
                        path.addLine(to: CGPoint(x: x, y: mid + amp))
                    }
                    context.stroke(path, with: .color(Theme.cyan.opacity(0.85)), lineWidth: max(step, 1))
                }
                Rectangle()
                    .fill(Theme.magenta.opacity(0.9))
                    .frame(width: 2)
                    .offset(x: CGFloat(progress) * w)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let p = min(max(value.location.x / max(w, 1), 0), 1)
                    onSeek(Double(p))
                }
            )
            .frame(height: h)
        }
        .frame(height: 44)
    }
}

struct BandMeters: View {
    let levels: BandLevels

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            meter("SUB", levels.sub, Theme.magenta)
            meter("BASS", levels.bass, Theme.cyan)
            meter("MID", levels.mid, Theme.amber)
            meter("HI", levels.highMid, Color.green)
            meter("AIR", levels.air, Color.white)
        }
        .frame(height: 72)
    }

    private func meter(_ title: String, _ value: Float, _ color: Color) -> some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.06))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color)
                        .frame(height: geo.size.height * CGFloat(clamp01(value)))
                }
            }
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.muted)
            Text(Dem0Format.percent(value))
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(Theme.text)
        }
    }
}

struct LoudnessMeter: View {
    let levels: BandLevels

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("LOUDNESS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.muted)
                Spacer()
                Text(String(format: "%.1f dB", levels.dBFS))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.amber)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.06))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Theme.amber)
                        .frame(width: geo.size.width * CGFloat(levels.loudnessNormalized))
                }
            }
            .frame(height: 10)
            HStack {
                Text("-60 dB")
                Spacer()
                Text("0 dB")
            }
            .font(.system(size: 9, design: .monospaced))
            .foregroundColor(Theme.muted)
        }
    }
}

struct GradientStrip: View {
    let palette: CosinePalette

    var body: some View {
        let colors = palette.previewStrip(samples: 48).map {
            Color(red: Double($0.r), green: Double($0.g), blue: Double($0.b))
        }
        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            .frame(height: 18)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.stroke, lineWidth: 1))
    }
}
