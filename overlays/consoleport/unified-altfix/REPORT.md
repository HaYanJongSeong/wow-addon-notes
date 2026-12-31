# RB (Alt) layer does not switch cluster display — diagnosis + staged fix

Stage only: `~/wow-addon-src/.cp-unified-20261209-altfix/`.
No installs/game input/git. Parent deploys/publishes + validates in game.
Installed CP is **3.3.22** on both Steam Deck and Linux desktop (parent note said
3.3.21); `Layers.lua`/`Gamepad.lua` hashes are identical on both hosts
(`ea8b89ac…` / `37bd0bb0…`), so this candidate applies to both.

## Root cause

ALT is present in every CP-side path, identically to SHIFT/CTRL — the only
ALT-specific failure is WoW's secure `[mod:alt]` driver evaluation under
gamepad-emulated Alt:

- `Gamepad.lua:38` `Modsims = {'ALT', 'CTRL', 'SHIFT'}` — ALT is included.
- `Gamepad.lua:418-423` `ReindexModifiers`: `Prefix['ALT-']`,
  `Owner['PADRSHOULDER'] = 'ALT-'` built from `GamePadEmulateAlt` exactly
  like CTRL/SHIFT.
- Drivers are format-identical for all three: `Gamepad.lua:549`
  (`[mod:%s] %s` combos), `Layers.lua` layermod drivers
  `[mod:%s] 1; 0` per prefix in `SetModifiers`, Cluster `ModDriver`
  (`ConsolePort_Bar/Model/Database.lua:570`). No hardcoded SHIFT/CTRL-only
  display path exists (grep of Bar/Cluster/core: only generic per-modifier
  loops, e.g. `Cluster.lua:188` `SetBindings`, `Buttons.lua:217/284`).
- Classification is generic: `Macro.lua` `IsLayerTerm` (`^mod:` → layer),
  `Layers.lua` `MatchTerm` → `CPAPI.IsModSubset` substring test
  (`Macro.lua:89`). Cluster display state comes from the bar modifier
  driver (`Cluster.lua:285` `RegisterModifierDriver(LayeredDriver..driver)`)
  resolved against the Layers prefix, which comes from the layermod
  `[mod:...]` drivers via secure `OnModifier` (`Layers.lua:279`).
- Deck SV layouts rule out empty ALT data: ALT- face bindings are distinct
  and non-empty (PAD1 `ALT-`=UtilityToggle, PAD2 `ALT-`=QuickMenu, PAD3
  `ALT-`=TargetRing/Unit, PAD4 `ALT-`=PetRing across chars), and ALT-
  dpad = TARGETPARTYMEMBER1-4. If the layer activated, icons would switch.
- The remaining link is Blizzard's: `SecureStateDriverManager`
  (`Blizzard_RestrictedAddOnEnvironment/SecureStateDriver.lua`) re-evaluates
  all drivers on a 0.2 s `OnUpdate` throttle and on
  `MODIFIER_STATE_CHANGED`, via C++ `SecureCmdOptionParse`. That evaluation
  evidently never returns true for `[mod:ALT-]` when Alt comes from
  gamepad emulation (`GamePadEmulateAlt=PADRSHOULDER`), while the same
  evaluation works for emulated Shift/Ctrl (LT/RT display switches) and
  for physical Alt (upstream issue seblindfors/ConsolePort#55: physical
  Alt keypresses switched bars through these drivers). CP itself avoids
  Blizzard modifier APIs for gamepad input for reliability
  (`Gamepad.lua:571` comment; `GetModifiersHeld` reads
  `C_GamePad.GetDeviceMappedState` instead). WoW binding dispatch
  (`ALT-PADDUP` fires) goes through the binding table, not secure drivers,
  which is why targeting works while display/layer state never moves.
  `layersStrictModifiers=false` cannot help: strictness only affects
  fallback claims in `ApplyRow`, not layermod driver evaluation.

## Fix (`fix.diff`, Layers.lua only)

Bypass WoW `[mod:alt]` evaluation for the *gamepad* Alt source while
keeping the WoW driver for physical Alt:

- New ALT pad watcher in `Layers.lua` (before `SetModifiers`): a shown
  zero-size frame whose throttled `OnUpdate` (0.05 s) reads
  `db.Gamepad:GetModifiersHeld()['ALT']` — the sanctioned reliable pad
  state — and on transitions only, executes the existing secure
  `self::OnModifier('ALT-', '1'/'0')`. Duplicate transitions are ignored
  by the snippet itself (`HELDSET` check), so watcher and WoW driver can
  coexist. On gamepad release, if physical `IsAltKeyDown()` is true the
  watcher does not clear (WoW driver owns that state).
- `SetModifiers` starts the watcher only when `Prefix['ALT-']` exists;
  `ReleaseModifiers` stops it and resets edge state. Forward declaration
  added because `ReleaseModifiers` precedes the definition.
- Known edge limitation: if physical Alt and gamepad Alt are held
  together and physical is released first, the WoW driver's
  `OnModifier('ALT-','0')` clears the layer until RB is re-pressed
  (watcher is edge-triggered). Documented, accepted.

## Tests (`tests/logs/`)

- `altfix-fixed.log` — extracted watcher harness (`tests/verify-altfix.lua`,
  mocked `Layers:Execute`/`FormatSecureBody`/`GetModifiersHeld`/`CreateFrame`):
  **5 tests, 0 failed**. Covers source invariants (WoW layermod driver
  retained, watcher gated on `ALT-` prefix, forward-declaration order,
  reliable pad-state source), edge-only drive on press/release, physical-Alt
  release guard, disable/enable re-derivation, sub-throttle no-poll.
- `altfix-negative.log` — same harness vs unpatched Layers: extraction
  abort (watcher block absent), as expected.
- `syntax.log` — luac + luajit clean. Linux host luajit re-check after upload.

Not verifiable without game input (forbidden here): in-game RB hold
switching cluster icons. Parent validation should hold RB on Deck and
confirm UtilityToggle/QuickMenu/TargetRing/PetRing face icons + party
dpad icons appear, and release restores base icons.

## Deploy list (parent deploys)

1. `ConsolePort/Controller/Layers.lua`
   `80a475cb86361fe1dbbde1d67059e81f0e7c93d79c6e7a57aeba5f14bc875b81`
   (base `ea8b89acbf01056065309005fe236f57e38914e1b3ac05030eae126b290c571a`)
