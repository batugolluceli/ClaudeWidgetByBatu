import Foundation
import WebKit
import WidgetKit

/// claude.ai oturumunu gizli bir web görünümünde tutar ve kullanım verisini
/// sayfanın kendi içinden ister. Çerez hiçbir zaman koddan okunmaz.
@MainActor
final class UsageFetcher: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = UsageFetcher()

    @Published private(set) var snapshot: UsageSnapshot = SharedStore.load() ?? .signedOut
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?

    /// Safari kimliği: bazı giriş sayfaları gömülü tarayıcıları reddediyor.
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private let webView: WKWebView
    private var pageReady = false
    private var pendingRefresh = false
    private var timer: Timer?

    /// Kaç dakikada bir yenilensin.
    private let interval: TimeInterval = 5 * 60

    private override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()   // girişin kalıcı olması için
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        webView.customUserAgent = Self.userAgent
        super.init()
        webView.navigationDelegate = self
        loadHome()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func loadHome() {
        pageReady = false
        webView.load(URLRequest(url: URL(string: "https://claude.ai/settings/usage")!))
    }

    /// Giriş penceresi kapandıktan sonra çağrılır: sayfayı yeni oturumla yeniden yükler.
    func reloadAfterLogin() {
        pendingRefresh = true
        loadHome()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageReady = true
        if pendingRefresh || snapshot.fetchedAt.timeIntervalSinceNow < -60 {
            pendingRefresh = false
            refresh()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        lastError = error.localizedDescription
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        lastError = error.localizedDescription
    }

    func refresh() {
        guard pageReady else { pendingRefresh = true; return }
        guard !isLoading else { return }
        isLoading = true

        // Sayfanın içinde çalışır: oturum çerezi tarayıcıda kalır.
        let js = """
        const res = await fetch('/api/organizations', { credentials: 'include' });
        if (!res.ok) { return JSON.stringify({ __status: res.status }); }
        const orgs = await res.json();
        if (!Array.isArray(orgs)) { return JSON.stringify({ __status: 0 }); }
        for (const o of orgs) {
          const r = await fetch(`/api/organizations/${o.uuid}/usage?via=plan`, { credentials: 'include' });
          if (r.ok) { return JSON.stringify(await r.json()); }
        }
        return JSON.stringify({ __status: 404 });
        """

        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { [weak self] result in
            Task { @MainActor in self?.handle(result) }
        }
    }

    private func handle(_ result: Result<Any, Error>) {
        isLoading = false
        switch result {
        case .failure(let error):
            lastError = error.localizedDescription
        case .success(let value):
            guard let text = value as? String,
                  let data = text.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            else { lastError = "Yanıt okunamadı"; return }

            if let status = obj["__status"] as? Int {
                if status == 401 || status == 403 {
                    apply(.signedOut)
                    lastError = "Oturum kapalı"
                } else {
                    lastError = "claude.ai hata verdi (\(status))"
                }
                return
            }
            guard let parsed = Self.parse(obj) else { lastError = "Veri biçimi değişmiş olabilir"; return }
            lastError = nil
            apply(parsed)
        }
    }

    private func apply(_ new: UsageSnapshot) {
        var a = snapshot, b = new
        a.fetchedAt = .distantPast; b.fetchedAt = .distantPast
        let changed = a != b
        snapshot = new
        SharedStore.save(new)
        // macOS'un günlük yenileme hakkını boşa harcamamak için sadece değişince yenile.
        if changed { WidgetCenter.shared.reloadAllTimelines() }
    }

    // MARK: - JSON → UsageSnapshot

    static func parse(_ obj: [String: Any]) -> UsageSnapshot? {
        func int(_ v: Any?) -> Int { Int(((v as? NSNumber)?.doubleValue ?? 0).rounded()) }
        func dict(_ v: Any?) -> [String: Any]? { v as? [String: Any] }

        guard let five = dict(obj["five_hour"]), let week = dict(obj["seven_day"]) else { return nil }

        let limits = obj["limits"] as? [[String: Any]] ?? []
        let severity = (limits.first { $0["kind"] as? String == "session" }?["severity"] as? String)
            ?? (limits.first?["severity"] as? String) ?? "normal"

        let rows = (dict(obj["seven_day_breakdown"])?["rows"] as? [[String: Any]]) ?? []
        let products = rows.map {
            UsageSnapshot.Product(
                id: $0["key"] as? String ?? UUID().uuidString,
                name: $0["display_name"] as? String ?? "?",
                percent: int($0["percent"])
            )
        }.sorted { $0.percent > $1.percent }

        return UsageSnapshot(
            sessionPercent: int(five["utilization"]),
            sessionResetsAt: date(five["resets_at"]),
            weekPercent: int(week["utilization"]),
            weekResetsAt: date(week["resets_at"]),
            severity: severity,
            products: products,
            fetchedAt: Date(),
            loggedIn: true
        )
    }

    /// "2026-11-28T18:50:00.191271+00:00" gibi tarihleri çözer.
    static func date(_ v: Any?) -> Date? {
        guard var s = v as? String else { return nil }
        if let r = s.range(of: #"\.\d+"#, options: .regularExpression) { s.removeSubrange(r) }
        return ISO8601DateFormatter().date(from: s)
    }
}
