import SwiftUI

extension Color {
    static let claudeClay = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)
    static let usageBlue = Color(red: 74 / 255, green: 127 / 255, blue: 224 / 255)
    static let usageGreen = Color(red: 76 / 255, green: 195 / 255, blue: 138 / 255)
    static let usageTrack = Color.primary.opacity(0.15)

    /// Kullanım arttıkça mavi → turuncu → kırmızı.
    static func usageTint(_ percent: Int) -> Color {
        if percent >= 90 { return .red }
        if percent >= 75 { return .orange }
        return .usageBlue
    }
}

/// Claude'un yıldız işareti (dört çizgi).
struct ClaudeMark: View {
    var size: CGFloat = 13

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let r = min(sz.width, sz.height) / 2 - 1
            var p = Path()
            for i in 0..<4 {
                let a = Double(i) * .pi / 4
                let dx = cos(a) * r, dy = sin(a) * r
                p.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
                p.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
            }
            ctx.stroke(p, with: .color(.claudeClay), style: StrokeStyle(lineWidth: size * 0.17, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// İnce, yuvarlak uçlu yüzde çubuğu.
struct UsageBar: View {
    var percent: Int
    var height: CGFloat = 6
    var tint: Color? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.usageTrack)
                Capsule()
                    .fill(tint ?? Color.usageTint(percent))
                    .frame(width: max(height, geo.size.width * CGFloat(min(percent, 100)) / 100))
            }
        }
        .frame(height: height)
    }
}
