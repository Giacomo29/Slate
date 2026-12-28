#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo 'Questo script richiede macOS.' >&2; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then echo 'Installa prima gli strumenti Apple: xcode-select --install' >&2; exit 1; fi
APP="$PWD/build/Slate Studio.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="${SLATE_ARCH:-$(uname -m)}"
EXTRA=()
rm -rf "$APP/Contents/Frameworks"
if [[ -n "${SPARKLE_DIR:-}" || -n "${SLATE_FEED_URL:-}" || -n "${SLATE_UPDATE_PUBLIC_KEY:-}" ]]; then
  : "${SPARKLE_DIR:?Directory contenente Sparkle.framework}"
  : "${SLATE_FEED_URL:?URL HTTPS appcast}"
  : "${SLATE_UPDATE_PUBLIC_KEY:?Chiave pubblica EdDSA}"
  [[ "$SLATE_FEED_URL" == https://* && -d "$SPARKLE_DIR/Sparkle.framework" ]] || { echo 'Configurazione Sparkle non valida' >&2; exit 1; }
  mkdir -p "$APP/Contents/Frameworks"
  ditto "$SPARKLE_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
  EXTRA=(-F "$SPARKLE_DIR" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
  /usr/libexec/PlistBuddy -c "Add :SUFeedURL string $SLATE_FEED_URL" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $SLATE_UPDATE_PUBLIC_KEY" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c 'Add :SUEnableAutomaticChecks bool true' "$APP/Contents/Info.plist"
fi
xcrun --sdk macosx swiftc -swift-version 5 -O -target "$ARCH-apple-macosx13.0" -sdk "$SDK" -framework SwiftUI -framework AppKit -framework ServiceManagement -framework ApplicationServices -framework UniformTypeIdentifiers -framework Network -framework Security ${EXTRA[@]+"${EXTRA[@]}"} Models.swift USB.swift Actions.swift Studio.swift Editor.swift Wallpapers.swift Metrics.swift LAN.swift AppUpdater.swift FirmwareImage.swift -o "$APP/Contents/MacOS/Slate Studio"
if [[ -f AppIcon.png ]]; then ./make-icon.sh AppIcon.png; fi
if [[ -f AppIcon.icns ]]; then
  cp AppIcon.icns "$APP/Contents/Resources/"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFile string AppIcon.icns' "$APP/Contents/Info.plist" 2>/dev/null || /usr/libexec/PlistBuddy -c 'Set :CFBundleIconFile AppIcon.icns' "$APP/Contents/Info.plist"
fi
codesign --force --deep --sign - "$APP"
if [[ "${1:-}" == install ]]; then
  mkdir -p "$HOME/Applications"
  DEST="$HOME/Applications/Slate Studio.app"
  # Close an existing copy first, otherwise it may keep the serial port occupied.
  if pgrep -x 'Slate Studio' >/dev/null 2>&1 || pgrep -x 'DeskPad Studio' >/dev/null 2>&1; then echo 'Chiudi Slate Studio dal menu Esci e riesegui lo script.' >&2; exit 1; fi
  ditto "$APP" "$DEST"
  open "$DEST"
else
  echo "App compilata: $APP"
  if [[ "${1:-}" != build ]]; then open "$APP"; fi
fi
