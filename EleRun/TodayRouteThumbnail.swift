import SwiftUI

/// Shared compact interval route. Only adjacent valid points in the same segment connect.
struct TodayRouteThumbnail: View {
    let workout: WorkoutRecord
    var size: CGFloat = 64
    private var points: [RoutePoint] { workout.capture?.points ?? [] }
    private var hasRoute: Bool {
        zip(points, points.dropFirst()).contains { valid($0) && valid($1) && $0.segment == $1.segment }
    }
    private var symbol: String {
        WorkoutKind.displayName(workout.title) == WorkoutKind.walk.rawValue ? "figure.walk.treadmill" : "figure.run.treadmill"
    }
    var body: some View {
        ZStack {
            if hasRoute {
                LinearGradient(colors: [Color(hex: 0x1C2026), Color(hex: 0x121417)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { context, canvasSize in
                    drawRoute(context: &context, size: canvasSize)
                }.padding(9)
            } else {
                RunStyle.warmUp.opacity(0.18)
                Image(systemName: symbol).font(.title2).foregroundStyle(RunStyle.warmUpText)
            }
        }.frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
    }
    private func valid(_ point: RoutePoint) -> Bool {
        point.latitude.isFinite && point.longitude.isFinite && abs(point.latitude) <= 90 && abs(point.longitude) <= 180
    }
    private func drawRoute(context: inout GraphicsContext, size: CGSize) {
        guard let first = points.first(where: valid) else { return }
        let latitudeScale = max(0.01, cos(first.latitude * .pi / 180))
        let positions = points.map { point -> CGPoint? in
            guard valid(point) else { return nil }
            var longitude = point.longitude - first.longitude
            if longitude > 180 { longitude -= 360 }
            if longitude < -180 { longitude += 360 }
            return CGPoint(x: longitude * latitudeScale, y: -point.latitude)
        }
        let finite = positions.compactMap { $0 }
        let minX = finite.map(\.x).min() ?? 0, maxX = finite.map(\.x).max() ?? 0
        let minY = finite.map(\.y).min() ?? 0, maxY = finite.map(\.y).max() ?? 0
        let scale = min(size.width / max(0.00001, maxX - minX), size.height / max(0.00001, maxY - minY))
        func project(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - (minX + maxX) / 2) * scale + size.width / 2,
                    y: (point.y - (minY + maxY) / 2) * scale + size.height / 2)
        }
        for index in points.indices.dropFirst() {
            guard points[index].segment == points[index - 1].segment,
                  let from = positions[index - 1], let to = positions[index] else { continue }
            let kind = points[index].routeKind
            var path = Path()
            path.move(to: project(from))
            path.addLine(to: project(to))
            context.stroke(path, with: .color(RunStyle.routePhase(kind)),
                           style: StrokeStyle(lineWidth: kind == .jog ? 3.5 : 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}
