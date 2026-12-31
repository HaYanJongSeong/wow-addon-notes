#!/usr/bin/env bash
# Fast WoW chat command runner for remote verification.
# Usage: wchat.sh "<command>" [outfile]
# - opens chat, clears leftovers, types the command, submits
# - crops only the chat region (bottom-left) so the result transfers quickly
set -u
CMD="${1:?usage: wchat.sh <command> [outfile]}"
OUT="${2:-/tmp/wchat.png}"
W=$(xdotool search --onlyvisible --name "." | head -1)
[ -z "$W" ] && { echo "NO_WINDOW" >&2; exit 1; }
xdotool windowactivate --sync "$W" || true
sleep 0.3
# open chat, then wipe whatever was left in the box
xdotool key --clearmodifiers Return
sleep 0.3
xdotool key --clearmodifiers ctrl+a
xdotool key --clearmodifiers BackSpace
xdotool key --clearmodifiers ctrl+a
xdotool key --clearmodifiers BackSpace
# type (WoW chat box hard limit: 255 chars)
if [ ${#CMD} -gt 255 ]; then echo "TOO_LONG ${#CMD}" >&2; fi
xdotool type --clearmodifiers --delay 12 "$CMD"
sleep 0.2
xdotool key --clearmodifiers Return
sleep 1.0
# crop chat area: 860x300 at bottom-left
import -window "$W" -crop 860x300+0+780 +repage "$OUT" 2>/dev/null || import -window "$W" "$OUT"
echo "$OUT"
