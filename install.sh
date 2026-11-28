#!/bin/bash
# ClaudeWidget kurulum betiği: derler, /Applications'a kurar ve açar.
# Kullanım: ./install.sh            (takım kimliğini kendisi bulur)
#           ./install.sh ABCDE12345 (takım kimliğini elle ver)
set -euo pipefail
cd "$(dirname "$0")"

command -v xcodebuild >/dev/null || { echo "✗ Xcode bulunamadı. App Store'dan Xcode'u kur ve bir kez aç."; exit 1; }
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  echo "✗ Xcode ilk kurulumunu tamamlamamış. Xcode'u bir kez açıp lisansı kabul et."; exit 1
fi

TEAM="${1:-}"
if [ -z "$TEAM" ]; then
  TEAM=$(security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null \
    | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -1 || true)
fi
if [ -z "$TEAM" ]; then
  echo "✗ Apple geliştirici kimliği bulunamadı."
  echo "  Xcode › Settings › Accounts › + › Apple ID ile giriş yap (ücretsiz),"
  echo "  sonra Manage Certificates › + › Apple Development de ve betiği tekrar çalıştır."
  exit 1
fi

# Her kişinin kendi paket kimliği olsun (Apple aynı kimliği iki hesaba vermiyor).
PREFIX="com.$(id -un | tr -cd 'a-zA-Z0-9' | tr 'A-Z' 'a-z')"
echo "▸ Takım: $TEAM  ·  Paket: $PREFIX.claudewidget"

rm -rf build
echo "▸ Derleniyor (ilk seferde birkaç dakika sürebilir)..."
xcodebuild -project ClaudeWidget.xcodeproj -scheme ClaudeWidget -configuration Release \
  -derivedDataPath build -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" BUNDLE_ID_PREFIX="$PREFIX" \
  build | grep -E "error:|warning: .*(sign|provision)|BUILD (SUCCEEDED|FAILED)" || true

APP="build/Build/Products/Release/ClaudeWidget.app"
[ -d "$APP" ] || { echo "✗ Derleme başarısız. Yukarıdaki hataya bak."; exit 1; }

echo "▸ Kuruluyor..."
pkill -x ClaudeWidget 2>/dev/null || true
sleep 1
rm -rf /Applications/ClaudeWidget.app
ditto "$APP" /Applications/ClaudeWidget.app
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/ClaudeWidget.app 2>/dev/null || true
open /Applications/ClaudeWidget.app

echo "✓ Kuruldu. Açılan pencereden claude.ai'ye giriş yap,"
echo "  sonra masaüstüne sağ tık › Widget'ları Düzenle › ClaudeWidget."
