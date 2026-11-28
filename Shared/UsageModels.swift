import Foundation

/// Widget'ların gösterdiği tek veri paketi. Uygulama yazar, widget okur.
struct UsageSnapshot: Codable, Equatable {
    struct Product: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var percent: Int
    }

    var sessionPercent: Int
    var sessionResetsAt: Date?
    var weekPercent: Int
    var weekResetsAt: Date?
    /// claude.ai'nin verdiği durum: "normal", "warning", "critical" vb.
    var severity: String
    var products: [Product]
    var fetchedAt: Date
    /// false ise oturum kapalı: widget "Giriş yap" gösterir.
    var loggedIn: Bool

    static let placeholder = UsageSnapshot(
        sessionPercent: 14,
        sessionResetsAt: Date().addingTimeInterval(2 * 3600 + 6 * 60),
        weekPercent: 14,
        weekResetsAt: Date().addingTimeInterval(4 * 86400),
        severity: "normal",
        products: [
            .init(id: "cowork", name: "Cowork", percent: 89),
            .init(id: "chat", name: "Sohbetler", percent: 11),
            .init(id: "claude_code", name: "Claude Code", percent: 0),
            .init(id: "other", name: "Diğer", percent: 0)
        ],
        fetchedAt: Date(),
        loggedIn: true
    )

    static let signedOut = UsageSnapshot(
        sessionPercent: 0, sessionResetsAt: nil, weekPercent: 0, weekResetsAt: nil,
        severity: "normal", products: [], fetchedAt: Date(), loggedIn: false
    )
}

/// App Group klasöründe usage.json dosyasını okur ve yazar.
enum SharedStore {
    /// Info.plist'teki AppGroupID (derlemede takım kimliğiyle doldurulur).
    static var groupID: String {
        Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? ""
    }

    static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("usage.json")
    }

    static func save(_ snapshot: UsageSnapshot) {
        guard let url = fileURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func load() -> UsageSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UsageSnapshot.self, from: data)
    }
}

/// Kalan süreyi Türkçe kısa biçimde yazar: "2 sa 6 dk", "4 gün 3 sa".
enum TimeText {
    static func remaining(until date: Date?, from now: Date = Date()) -> String {
        guard let date else { return "—" }
        let s = max(0, Int(date.timeIntervalSince(now)))
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) gün \(h) sa" }
        if h > 0 { return "\(h) sa \(m) dk" }
        return "\(m) dk"
    }

    static func clock(_ date: Date?) -> String {
        guard let date else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func dayClock(_ date: Date?) -> String {
        guard let date else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "EEE HH:mm"
        return f.string(from: date)
    }
}
