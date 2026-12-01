import SwiftUI

struct FitnessTrendCard: View {
    @Environment(EleRunStore.self) private var store
    let action: () -> Void
    private var values: [Double] {
        store.fitnessResults.map { FitnessScience.cardioAge(vo2max: $0.vo2max, sex: store.profile.referenceSex) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Eyebrow(text: "Fitness age trend")
                    Text(store.cardioAge.map { FitnessScience.ageLabel($0) + " years" } ?? "Your story starts here")
                        .font(.title2.bold())
                }
                Spacer()
                Button(action: action) {
                    Image(systemName: "arrow.up.right").font(.headline).frame(width: 44, height: 44)
                }.accessibilityLabel("Manage fitness results")
            }
            if values.count > 1 {
                TrendPlot(values: values).frame(height: 110)
                    .accessibilityLabel("Estimated fitness age changed from \(Int(values.first!.rounded())) to \(Int(values.last!.rounded())) years across \(values.count) entered results.")
                HStack {
                    Text(store.fitnessResults.first!.date, format: .dateTime.month(.abbreviated).day())
                    Spacer()
                    Text(store.fitnessResults.last!.date, format: .dateTime.month(.abbreviated).day())
                }.font(.caption2).foregroundStyle(.secondary)
            } else {
                Label("Add two fitness results to see your trend.", systemImage: "chart.xyaxis.line")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 24)
            }
            Text("HUNT reference comparison · based only on entered VO₂max results. Not a biological-age measurement.")
                .font(.caption2).foregroundStyle(.secondary)
        }.runCard()
    }
}

private struct TrendPlot: View {
    let values: [Double]
    var body: some View {
        GeometryReader { geometry in
            let points = points(in: geometry.size)
            ZStack {
                VStack { Divider(); Spacer(); Divider(); Spacer(); Divider() }.opacity(0.3)
                area(points: points, size: geometry.size)
                    .fill(LinearGradient(colors: [RunStyle.orange.opacity(0.20), .clear], startPoint: .top, endPoint: .bottom))
                line(points: points).stroke(RunStyle.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                if let last = points.last {
                    Circle().fill(RunStyle.orange).frame(width: 9, height: 9).position(last)
                }
            }
        }
    }
    private func points(in size: CGSize) -> [CGPoint] {
        let low = (values.min() ?? 0) - 2
        let high = (values.max() ?? 1) + 2
        return values.enumerated().map { index, value in
            CGPoint(x: 5 + Double(index) / Double(max(1, values.count - 1)) * (size.width - 10),
                y: 8 + (high - value) / (high - low) * (size.height - 16))
        }
    }
    private func line(points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
        }
    }
    private func area(points: [CGPoint], size: CGSize) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.move(to: CGPoint(x: first.x, y: size.height))
            for point in points { path.addLine(to: point) }
            path.addLine(to: CGPoint(x: last.x, y: size.height)); path.closeSubpath()
        }
    }
}
