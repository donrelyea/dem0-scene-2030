import SwiftUI
import Dem0Core

enum Theme {
    static let bg = Color(red: 0.04, green: 0.045, blue: 0.07)
    static let panel = Color(red: 0.07, green: 0.075, blue: 0.11)
    static let panelAlt = Color(red: 0.09, green: 0.10, blue: 0.14)
    static let stroke = Color.white.opacity(0.08)
    static let text = Color(red: 0.90, green: 0.92, blue: 0.96)
    static let muted = Color(red: 0.62, green: 0.66, blue: 0.74)
    static let cyan = Color(red: 0.25, green: 0.92, blue: 0.95)
    static let magenta = Color(red: 0.95, green: 0.28, blue: 0.72)
    static let amber = Color(red: 1.00, green: 0.72, blue: 0.28)
}

struct DarkSlider: View {
    let title: String
    @Binding var value: Float
    var range: ClosedRange<Float> = 0...1
    var digits: Int = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                Spacer()
                Text(Dem0Format.fixed(value, digits: digits))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.cyan)
                    .frame(minWidth: 44, alignment: .trailing)
            }
            Slider(
                value: Binding(
                    get: { Double(value) },
                    set: { value = Float($0) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound)
            )
            .tint(Theme.cyan)
        }
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(Theme.magenta)
            .tracking(1.2)
            .padding(.top, 6)
    }
}
