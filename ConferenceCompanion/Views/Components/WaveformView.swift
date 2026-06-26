import SwiftUI

/// Scrolling bar waveform driven by a rolling array of 0...1 samples.
struct WaveformView: View {
    let samples: [Float]
    var active: Bool = true

    var body: some View {
        Canvas { context, size in
            let count = samples.count
            guard count > 0 else { return }
            let gap: CGFloat = 2
            let barWidth = max(1.5, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let midY = size.height / 2

            for (i, sample) in samples.enumerated() {
                let h = max(2, CGFloat(sample) * size.height)
                let x = CGFloat(i) * (barWidth + gap)
                let rect = CGRect(x: x, y: midY - h / 2, width: barWidth, height: h)
                let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
                // Recent bars brighter; tail fades.
                let recency = Double(i) / Double(max(1, count - 1))
                let color = active
                    ? Theme.accent.opacity(0.35 + 0.65 * recency)
                    : Theme.text3.opacity(0.5)
                context.fill(path, with: .color(color))
            }
        }
        .drawingGroup()
    }
}

/// Pulsing recording indicator dot.
struct RecordingDot: View {
    @State private var pulse = false
    var color: Color = Theme.rec
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 9, height: 9)
            .shadow(color: color.opacity(0.8), radius: pulse ? 6 : 1)
            .scaleEffect(pulse ? 1.0 : 0.7)
            .opacity(pulse ? 1.0 : 0.6)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulse)
            .onAppear { pulse = true }
    }
}
