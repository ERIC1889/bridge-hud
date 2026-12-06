#!/bin/bash
# Bundles, installs to ~/Applications/BridgeHUD.app and launches it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT/scripts/bundle.sh"

pkill -x BridgeHUD 2>/dev/null || true
sleep 0.5

DEST="$HOME/Applications/BridgeHUD.app"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$ROOT/build/BridgeHUD.app" "$DEST"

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
