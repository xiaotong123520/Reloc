import SwiftUI

/// Canvas elevation profile for a planned route (distance vs altitude).
/// Equatable so SwiftUI skips body (and the O(n) statistics walk) when the
/// route points are unchanged, even if the parent re-renders at progress rate.
struct ElevationProfileView: View, Equatable {
    let points: [RoutePoint]

    static func == (lhs: ElevationProfileView, rhs: ElevationProfileView) -> Bool {
        lhs.points == rhs.points
    }

    var body: some View {
        if let chart = RouteGeometry.elevationChartData(of: points),
           chart.statistics.hasMeaningfulElevation, chart.profile.count >= 2 {
            let stats = chart.statistics
            let profile = chart.profile
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Label(String(format: "↑ %.0f m", stats.elevationGainMeters), systemImage: "arrow.up.right")
                    Label(String(format: "↓ %.0f m", stats.elevationLossMeters), systemImage: "arrow.down.right")
                    Label(String(format: "%.0f–%.0f m", stats.minAltitude, stats.maxAltitude), systemImage: "mountain.2")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                Canvas { context, size in
                    let minAlt = stats.minAltitude
                    let span = max(1, stats.maxAltitude - minAlt)
                    let maxDist = max(1, profile.last?.distanceMeters ?? 1)
                    var path = Path()
                    for (i, sample) in profile.enumerated() {
                        let x = size.width * sample.distanceMeters / maxDist
                        let y = size.height - (size.height - 6) * (sample.altitude - minAlt) / span - 3
                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    var fill = path
                    fill.addLine(to: CGPoint(x: size.width, y: size.height))
                    fill.addLine(to: CGPoint(x: 0, y: size.height))
                    fill.closeSubpath()
                    context.fill(fill, with: .color(RelocTheme.accent.opacity(0.18)))
                    context.stroke(path, with: .color(RelocTheme.accent), lineWidth: 1.6)
                }
                .frame(height: 52)
            }
        }
    }
}
