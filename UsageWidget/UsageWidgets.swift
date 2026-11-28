import WidgetKit
import SwiftUI

// MARK: - Zaman çizelgesi

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: UsageSnapshot
}

struct UsageProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        let s = context.isPreview ? .placeholder : (SharedStore.load() ?? .placeholder)
        completion(UsageEntry(date: Date(), snapshot: s))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let s = SharedStore.load() ?? .signedOut
        let now = Date()
        // Geri sayım güncel kalsın diye bir saat boyunca 5 dakikada bir kayıt.
        let entries = (0..<12).map { i in
            UsageEntry(date: now.addingTimeInterval(Double(i) * 300), snapshot: s)
        }
        // Uygulama yeni veri yazınca widget'ı zaten kendisi yeniliyor.
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

// MARK: - Widget 1: Kullanım limiti (küçük)

struct LimitWidgetView: View {
    let entry: UsageEntry

    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 0) {
            Header()
            if s.loggedIn {
                Spacer(minLength: 6)
                HStack(spacing: 10) {
                    ZStack {
                        Circle().stroke(Color.usageTrack, lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: CGFloat(max(1, min(s.sessionPercent, 100))) / 100)
                            .stroke(Color.usageTint(s.sessionPercent),
                                    style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("%\(s.sessionPercent)")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.7)
                    }
                    .frame(width: 60, height: 60)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Oturum").font(.system(size: 10)).foregroundStyle(.secondary)
                        Text(TimeText.clock(s.sessionResetsAt))
                            .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        Text(TimeText.remaining(until: s.sessionResetsAt, from: entry.date))
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Bu hafta").font(.system(size: 10, weight: .medium))
                        Spacer()
                        Text("%\(s.weekPercent) · \(TimeText.dayClock(s.weekResetsAt))")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    UsageBar(percent: s.weekPercent, height: 5)
                }
            } else {
                SignedOutView()
            }
        }
    }
}

struct LimitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LimitWidget", provider: UsageProvider()) { entry in
            LimitWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Claude Kullanım Limiti")
        .description("Mevcut oturum ve haftalık kullanım, sıfırlanma saatleriyle.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Widget 2: Ürüne göre kullanım (orta)

struct ProductWidgetView: View {
    let entry: UsageEntry

    var body: some View {
        let s = entry.snapshot
        if s.loggedIn {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Header()
                    Spacer(minLength: 6)
                    Text("Bu hafta").font(.system(size: 10)).foregroundStyle(.secondary)
                    Text("%\(s.weekPercent)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(s.weekPercent >= 75 ? Color.usageTint(s.weekPercent) : Color.primary)
                    Text(TimeText.dayClock(s.weekResetsAt))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    HStack(spacing: 5) {
                        Circle().fill(s.severity == "normal" ? Color.usageGreen : .orange)
                            .frame(width: 6, height: 6)
                        Text("Oturum %\(s.sessionPercent)")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, alignment: .leading)

                Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 1)

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(s.products.prefix(4)) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(p.name).font(.system(size: 10, weight: .medium)).lineLimit(1)
                                Spacer()
                                Text("%\(p.percent)").font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            UsageBar(percent: p.percent, height: 4, tint: .usageBlue)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        } else {
            VStack(alignment: .leading) {
                Header()
                SignedOutView()
            }
        }
    }
}

struct ProductWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ProductWidget", provider: UsageProvider()) { entry in
            ProductWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Claude Ürüne Göre Kullanım")
        .description("Bu haftaki kullanımın Cowork, Sohbetler ve Claude Code arasında dağılımı.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - Ortak parçalar

struct Header: View {
    var body: some View {
        HStack(spacing: 5) {
            ClaudeMark(size: 12)
            Text("Claude").font(.system(size: 13, weight: .semibold))
        }
    }
}

struct SignedOutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer()
            Text("Giriş gerekli").font(.system(size: 13, weight: .semibold))
            Text("Menü çubuğundaki ikondan claude.ai'ye giriş yap.")
                .font(.system(size: 10)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }
}

// MARK: - Paket

@main
struct UsageWidgetBundle: WidgetBundle {
    var body: some Widget {
        LimitWidget()
        ProductWidget()
    }
}

#Preview(as: .systemSmall) { LimitWidget() } timeline: { UsageEntry(date: .now, snapshot: .placeholder) }
#Preview(as: .systemMedium) { ProductWidget() } timeline: { UsageEntry(date: .now, snapshot: .placeholder) }
