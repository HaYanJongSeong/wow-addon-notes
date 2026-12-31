# WoW addon notes

Working notes for the ConsolePort child addons built on this machine. This repo
is the index; code lives in its own repositories.

## Repositories

| Repository | Addon | Role |
|---|---|---|
| ConsolePort_SoftTip | ConsolePort_SoftTip | Owns the crosshair (shared with SmartExtraButton) and the soft-target tooltip. Replaces ConsolePort_CombatModeCrosshair. |
| ConsolePort_SmartExtraButton | ConsolePort_SmartExtraButton | RB/Y two-step button: quest item or assigned ground spell, plus the extra action bar. |
| ConsolePort_BugFix | ConsolePort_BugFix | Read-only diagnostics recorder. Disable to stop recording. |

All three are ConsolePort child addons (RequiredDeps: ConsolePort) and never
write key bindings, CVar values (beyond the two approved targeting CVars in
SmartExtraButton) or ConsolePort settings.

## Working agreement

1. Read the target repo AGENTS.md first. It holds the dev loop, deploy paths
   and hard constraints.
2. Edit, then run luajit -b on the file and luajit tests on the test file.
3. Deploy with scripts/deploy.sh (test gate, backup rotation, copy, sha256
   verification). Never copy tests, docs or .git into the install folder.
4. Commit and push. Verify git ls-remote origin HEAD matches the local HEAD.
5. Report test counts and hashes, not "done".

Never claim a change works in game unless it was observed in game. Code tests
prove logic only.

## Install path

<WoW install>/_retail_/Interface/AddOns/  (e.g. `$HOME/Games/World of Warcraft/_retail_/Interface/AddOns/`)

## Remote verification

Driving the live client from another machine, and the constraints that matter
(255-character chat limit, SavedVariables write timing, /reload semantics), are
documented in docs/remote-verification.md. The helper is tools/wchat.sh.

## Historical notes

CRAFT-USAGE.md, NOTES.md and offline-navigation.json are from the earlier
PadForRetail investigation. PadForRetail was removed from this machine on
2026-11-28; its research survives in the pfr-research GitHub repository. Treat
these files as history, not current instructions.
