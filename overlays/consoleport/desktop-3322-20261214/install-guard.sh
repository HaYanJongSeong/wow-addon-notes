#!/bin/bash
set -euo pipefail
case "${1:-}" in Games) root=$1;; *) echo 'Expected Games' >&2; exit 2;; esac
cd "$(dirname "$0")"
HOME=$(realpath "$HOME")
app="$HOME/.local/share/consoleport-guard"
units="$HOME/.config/systemd/user"
addons="$HOME/$root/World of Warcraft/_retail_/Interface/AddOns"
python3 -I -B guard.py --addons "$addons" || test "$?" = 1
mkdir -p "$app" "$units"
install -m600 guard.py cp.patch baseline.sha256 candidate.sha256 "$app/"
for suffix in service timer path; do
  unit=consoleport-guard.$suffix
  sed "s|@ROOT@|$root|g; s|%h|$HOME|g" "$unit" > "$units/$unit"
done
systemd-analyze --user verify "$units"/consoleport-guard.{service,timer,path}
systemctl --user daemon-reload
systemctl --user enable --now consoleport-guard.{timer,path}
systemctl --user start consoleport-guard.service
systemctl --user show consoleport-guard.service -p Result -p ExecMainStatus
python3 -I -B guard.py --addons "$addons"
