# Scope and freshness

Notes collected while building two ConsolePort child addons on a Steam Deck:
`SoftTip` and `ConsolePort_SmartExtraButton`.

## Status of these files

- `README.md` - test preparation plan from 2026-11-27. Written before the addon
  split. Some role descriptions mention `PadForRetail`, whose repository was
  deleted on 2026-11-28. Treat those lines as history.
- `CRAFT-USAGE.md` - investigation of the `craft-anything-cli` 0.6.1 tool.
  Tool behavior was read from official docs and the installed help output, not
  verified by running a full walkthrough.
- `offline-navigation.json` - input for `runtime-walkthrough-record`. Its
  `working_directory` and argument still point at
  `$HOME/WowAddon/PadForRetail`, which no longer exists. Update the paths
  before reuse.

## What is current

Live code and rules for the addons live in their own repositories:

- `SoftTip` - soft target crosshair and tooltip, replaces
  `ConsolePort_CombatModeCrosshair`.
- `ConsolePort_SmartExtraButton` - RB+Y two step button for quest items and a
  chosen ground spell.

Both include `AGENTS.md`, `docs/design.md` and stub tests. Start there for code
work; use this repository only for environment and tooling context.

## Not included

No WTF files, SavedVariables, account paths, credentials or game logs.
