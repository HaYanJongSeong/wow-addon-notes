# ConsolePort 3.3.22 / Retail 12.1.7

`bash install-guard.sh Games` installs (Steam Deck or Linux desktop) user-level systemd path and timer units. The service watches eight known files, checks again every five minutes, backs up changed files under `~/.local/state/consoleport-guard`, and restores only known upstream SHA-256 hashes. It skips writes while Wow.exe is active. No credentials, SavedVariables, downloads or Git operations are needed at runtime.

`journalctl --user -u consoleport-guard.service` shows results. Unknown or missing files block the patch as a group. Review the new upstream before updating either manifest; never replace unknown code with an older candidate. The reticle, bar rendering and virtual-map behavior still require the overlay. Wild pet tooltips in Extra do not. The hidden-button fix addresses a reproduced event leak, not proof of every in-game cooldown error.

Stop automatic restoration with `systemctl --user disable --now consoleport-guard.path consoleport-guard.timer`. Reinstall the upstream package with the game closed to remove its overlay.

For regression tests put the unmodified eight files in `baseline/`, copy to `candidate/`, apply `git apply --whitespace=nowarn ../cp.patch` outside a Git working tree there and verify against `candidate.sha256`. Run `python3 -B test_guard.py`, `luajit test-cursor.lua candidate/ConsolePort_Cursor/Controller/Scripts.lua` and `luajit test-hidden.lua candidate/ConsolePort_Bar/Controller/Blizzard/Mainline.lua`.
