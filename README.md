# ClaudeWidget

Claude kullanımını gösteren iki macOS widget'ı (WidgetKit) ve onlara veri sağlayan menü çubuğu uygulaması.

## Parçalar
- `ClaudeWidget/`: menü çubuğu uygulaması. claude.ai'ye giriş penceresi ve 5 dakikada bir veri çekme burada.
- `UsageWidget/`: widget eklentisi. Küçük boyutta "Kullanım Limiti", orta boyutta "Ürüne Göre Kullanım".
- `Shared/`: iki tarafın ortak kodu (veri modeli, App Group depolama, renkler).
- `Config/`: Info.plist ve izin (entitlements) dosyaları.

## Veri nereden geliyor
Uygulama gizli bir web görünümünde claude.ai'yi açık tutar ve kullanım sayfasının kullandığı
`/api/organizations/{org}/usage?via=plan` adresini sayfanın içinden çağırır. Oturum çerezi koddan okunmaz,
yalnızca WebKit'in kendi deposunda kalır. Bu adres resmi bir API değil: değişirse
`UsageFetcher.parse` fonksiyonunu güncellemek yeterli.

## İlk kurulum
1. `ClaudeWidget.xcodeproj` dosyasını Xcode'da aç.
2. İki target (ClaudeWidget ve UsageWidget) için Signing & Capabilities › Team kısmından Apple ID'ni seç.
3. ⌘R ile çalıştır. Menü çubuğundaki gösterge ikonundan "Giriş yap" de.
4. Masaüstüne sağ tıkla › Widget'ları Düzenle › "Claude Widget" widget'larını ekle.

## Başka bir Mac'e kurulum (arkadaşın için)
Gerekenler: macOS 14 veya üstü, App Store'dan güncel **Xcode** (bir kez açılıp lisansı kabul edilmiş)
ve Xcode › Settings › Accounts'a eklenmiş ücretsiz bir **Apple ID**.

Klasörü (ya da zip'i açtıktan sonra) Claude'a şunu söylemen yeterli:

> Bu ClaudeWidget klasöründeki install.sh betiğini çalıştırarak uygulamayı kur. Hata çıkarsa düzelt.

Ya da Terminal'de klasörün içindeyken: `bash install.sh`

Betik kendi Apple hesabınla imzalar, `/Applications/ClaudeWidget.app` olarak kurar ve açar.
Sonra kendi claude.ai hesabınla giriş yap ve widget'ları masaüstüne ekle. Herkes kendi kullanımını görür;
hiçbir hesap bilgisi bu klasörde yok.
