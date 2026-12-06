#!/bin/bash
# Bundles, installs to ~/Applications/BridgeHUD.app and launches it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT/scripts/bundle.sh"

pkill -x BridgeHUD 2>/dev/null || true
for _ in $(seq 1 50); do
    pgrep -x BridgeHUD >/dev/null || break
    sleep 0.1
done
if pgrep -x BridgeHUD >/dev/null; then
    echo "error: BridgeHUD did not quit within 5 seconds" >&2
    exit 1
fi

DEST="$HOME/Applications/BridgeHUD.app"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$ROOT/build/BridgeHUD.app" "$DEST"

# An ad-hoc signed build is a new app to macOS every time. The permission to record the screen that was given
# to the build before stays in System Settings, switched on, but no longer counts, and switching it again
# often does nothing. Forgetting it lets macOS ask afresh at the next capture. With an Apple Development
# identity the app stays the same app and the permissions stay.
if codesign -dv "$DEST" 2>&1 | grep -q '^Signature=adhoc'; then
    tccutil reset ScreenCapture local.bridgehud.app >/dev/null 2>&1 || true
fi

CONF_DIR="$HOME/.config/bridge-hud"
CONF="$CONF_DIR/config.json"
if [ ! -f "$CONF" ]; then
    mkdir -p "$CONF_DIR"
    SIGINFO="$(codesign -dv "$DEST" 2>&1 || true)"
    if grep -q '^Signature=adhoc' <<<"$SIGINFO"; then
        # Ad-hoc signed: the app serves its bundled Resources/web.
        echo '{}' > "$CONF"
    else
        printf '{"webRoot":"%s/web"}\n' "$ROOT" > "$CONF"
    fi
fi

open "$DEST"
