#!/bin/bash
# Usage: measure-cpu.sh <seconds>
# Average CPU% of the app plus its web process (pids from the last "start" log line),
# sampled every 2 s with top; the first sample (a since-launch average) is dropped.
# Prints: avg_cpu_sum=<app+web> visible=<state> gpu=<WebKit GPU process, or unknown>
# The GPU process is the com.apple.WebKit.GPU member of the app's coalition (the group
# macOS bills the app's helper processes to), as listed by lsappinfo.
set -euo pipefail
SECS="${1:?usage: measure-cpu.sh <seconds>}"
LOG="$HOME/Library/Logs/BridgeHUD/hud.log"

START="$(grep ' start pid=' "$LOG" | tail -1 || true)"
APP_PID="$(sed -n 's/.* start pid=\([0-9][0-9]*\).*/\1/p' <<<"$START")"
WEB_PID="$(sed -n 's/.* web=\([0-9][0-9]*\).*/\1/p' <<<"$START")"
if [ -z "$APP_PID" ] || [ -z "$WEB_PID" ] || [ "$WEB_PID" = 0 ]; then
    echo "error: no usable start line in $LOG" >&2
    exit 1
fi
kill -0 "$APP_PID" 2>/dev/null || { echo "error: pid $APP_PID is not running" >&2; exit 1; }

# Coalition members of the app, e.g. "coalition: 4452  { 43647 43651 43652 }" under "pid = 43647 ...".
MEMBERS="$(lsappinfo list 2>/dev/null | awk -v a="$APP_PID" '
    $1 == "pid" && $2 == "=" { mine = ($3 == a) }
    mine && /coalition:.*\{/ { sub(/.*\{/, ""); sub(/\}.*/, ""); print; exit }' || true)"
GPU_PIDS=""
for p in $MEMBERS; do
    case "$(ps -o comm= -p "$p" 2>/dev/null || true)" in
        */com.apple.WebKit.GPU) GPU_PIDS="$GPU_PIDS $p" ;;
    esac
done

SAMPLES=$(( SECS / 2 + 1 ))
SUM=""
read -r SUM GPU < <(top -l "$SAMPLES" -s 2 -stats pid,cpu | awk -v a="$APP_PID" -v w="$WEB_PID" -v g="$GPU_PIDS" '
    BEGIN { ng = split(g, list, " "); for (i = 1; i <= ng; i++) gpu[list[i]] = 1 }
    $1 == "PID" { n++; next }
    n > 1 && ($1 == a || $1 == w) { sum += $2 }
    n > 1 && ($1 in gpu) { gsum += $2 }
    END { if (n < 2) exit 1; printf "%.1f %s\n", sum / (n - 1), (ng ? sprintf("%.1f", gsum / (n - 1)) : "unknown") }') || true
[ -n "$SUM" ] || { echo "error: top gave no samples" >&2; exit 1; }

# Last state logged since the HUD window was created (a new window starts out visible). Not since the
# start line: that is written again when the page reloads, and a reload keeps the visibility it had.
STATE="$(awk '/ panel screen=/ { s = "" } match($0, /visible=(true|false)/) { s = substr($0, RSTART, RLENGTH) } END { print s }' "$LOG")"
echo "avg_cpu_sum=$SUM ${STATE:-visible=true} gpu=$GPU"
