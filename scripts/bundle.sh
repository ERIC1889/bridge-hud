#!/bin/bash
# Builds build/BridgeHUD.app and signs it (Apple Development identity if present, ad-hoc otherwise).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/BridgeHUD"

APP="$ROOT/build/BridgeHUD.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BridgeHUD"
cp "$BIN_DIR/HookRelay" "$APP/Contents/MacOS/bridge-hud-hook"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -d web ]; then
    cp -R web "$APP/Contents/Resources/web"
fi

HASH="$(security find-identity -v -p codesigning | grep 'Apple Development' | head -n 1 | awk '{print $2}' || true)"
if [ -n "$HASH" ]; then
    codesign --force --sign "$HASH" "$APP/Contents/MacOS/bridge-hud-hook"
    codesign --force --sign "$HASH" "$APP"
    echo "signed with Apple Development identity $HASH"
else
    echo "warning: Apple Development 인증서가 없어 ad-hoc 서명합니다 (Xcode > Settings > Accounts > Manage Certificates에서 만들 수 있습니다)" >&2
    codesign --force --sign - "$APP/Contents/MacOS/bridge-hud-hook"
    codesign --force --sign - "$APP"
fi
