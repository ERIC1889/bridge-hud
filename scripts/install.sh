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
