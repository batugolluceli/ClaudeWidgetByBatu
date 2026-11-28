import SwiftUI
import WebKit
import ServiceManagement

@main
struct ClaudeWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var fetcher = UsageFetcher.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(fetcher)
        } label: {
            Image(systemName: "gauge.with.dots.needle.33percent")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Uygulamalar klasöründen ilk açılışta "Mac açılınca başlat"ı kendiliğinden aç.
        LaunchAtLogin.enableOnFirstRun()
        // Oturum yoksa giriş penceresini hemen aç.
        Task { @MainActor in
            if !UsageFetcher.shared.snapshot.loggedIn { LoginWindow.show() }
        }
    }
}

/// Mac açılınca otomatik başlatma (Sistem Ayarları › Genel › Giriş Öğeleri).
enum LaunchAtLogin {
    static var isInstalled: Bool { Bundle.main.bundlePath.hasPrefix("/Applications/") }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Giriş öğesi ayarlanamadı: \(error.localizedDescription)")
        }
    }

    static func enableOnFirstRun() {
        let key = "didSetupLaunchAtLogin"
        guard isInstalled, !UserDefaults.standard.bool(forKey: key) else { return }
        set(true)
        UserDefaults.standard.set(true, forKey: key)
    }
}

/// Giriş penceresi: menüden ya da açılışta gösterilir.
@MainActor
enum LoginWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let view = LoginView(onDone: { close() })
                .environmentObject(UsageFetcher.shared)
                .frame(minWidth: 480, minHeight: 640)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 680),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Claude'a giriş"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: view)
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func close() {
        window?.close()
        window = nil
    }
}

/// Menü çubuğu ikonuna tıklayınca açılan küçük panel.
struct MenuContent: View {
    @EnvironmentObject var fetcher: UsageFetcher
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        let s = fetcher.snapshot
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "asterisk").foregroundStyle(Color.claudeClay)
                Text("Claude Kullanımı").font(.headline)
                Spacer()
                if fetcher.isLoading { ProgressView().controlSize(.small) }
            }

            if s.loggedIn {
                row("Mevcut oturum", s.sessionPercent, "Sıfırlanma \(TimeText.clock(s.sessionResetsAt))")
                row("Bu hafta", s.weekPercent, "Sıfırlanma \(TimeText.dayClock(s.weekResetsAt))")
                Text("Son güncelleme \(TimeText.clock(s.fetchedAt))")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Widget'ların veri alabilmesi için claude.ai'ye bir kez giriş yap.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let err = fetcher.lastError {
                Text(err).font(.caption).foregroundStyle(.orange)
            }

            Divider()
            if LaunchAtLogin.isInstalled {
                Toggle("Mac açılınca başlat", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in LaunchAtLogin.set(on) }
            }
            HStack {
                Button("Yenile") { fetcher.refresh() }
                Button(s.loggedIn ? "Hesabı değiştir" : "Giriş yap") {
                    LoginWindow.show()
                }
                Spacer()
                Button("Çık") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 300)
    }

    private func row(_ title: String, _ pct: Int, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text("%\(pct)").font(.subheadline).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(pct), total: 100).tint(Color.usageTint(pct))
            Text(sub).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// claude.ai giriş sayfasını gösteren pencere. Giriş bitince kendini kapatır.
struct LoginView: View {
    @EnvironmentObject var fetcher: UsageFetcher
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("Google ile giriş bu pencerede engellenebilir. Sorun olursa e-posta ile devam et.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(8)
            LoginWebView {
                fetcher.reloadAfterLogin()
                onDone()
            }
        }
    }
}

struct LoginWebView: NSViewRepresentable {
    var onLoggedIn: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onLoggedIn: onLoggedIn) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = UsageFetcher.userAgent
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.load(URLRequest(url: URL(string: "https://claude.ai/login")!))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let onLoggedIn: () -> Void
        private var done = false
        init(onLoggedIn: @escaping () -> Void) { self.onLoggedIn = onLoggedIn }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            check(webView.url)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            check(webView.url)
        }

        private func check(_ url: URL?) {
            guard !done, let url, url.host == "claude.ai" else { return }
            let path = url.path
            // Giriş, doğrulama ve yönlendirme sayfaları dışında bir yere geldiysek giriş tamam.
            let authPaths = ["/login", "/magic-link", "/verify", "/auth", "/onboarding"]
            if !authPaths.contains(where: { path.hasPrefix($0) }) && path != "" {
                done = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.onLoggedIn() }
            }
        }

        // Açılır pencere isteyen giriş akışlarını (Apple, Google) aynı görünümde aç.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
            return nil
        }
    }
}
