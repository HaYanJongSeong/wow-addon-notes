# Slow/stale Y range dot — staged fix (LAB only)

Stage only: `~/wow-addon-src/.cp-unified-20261209-dotfix/`.
No installs/game/git. Parent deploys/publishes. Base = installed LAB
`bf4fe920…` (unified + secretfix, verified on the Linux host 2026-12-11).

## Root cause (installed LAB line numbers)

- `UpdateCrossbarRangeDot` (`LibActionButton-1.0.lua:1568`, called only from
  `UpdateCrossbarVisual:1619`) runs only on LAB event paths
  (Update/UpdateUsable/UpdateOverlayGlow/OnUpdate poll). Movement-only range
  changes fire none of those reliably (`ACTIONBAR_UPDATE_USABLE` registration
  is commented out upstream), so the dot stays stale until an unrelated event.
- `Presentation.lua:589` iconAnchorTicker (0.5 s) refreshes only the Smart
  icon/cooldown overlay, never LAB visual state.
- `inRange` is assigned only for `soft`/`explicit-target` (`:1606`).

## Evidence walk — verified, no change needed for soft/explicit

`CrossbarRangeEvidence:1424` + `CrossbarSoftItemUnit:1354` already mirror the
Smart step-1 macro order. Table (before = after; walk code unchanged):

| Input | Walk (macro semantics) | Unreadable condition | Decides |
|---|---|---|---|
| soft | `@target,harm,nodead` → `@softenemy,harm,nodead` → `@softinteract,exists` → bare (no unit) | fail-closed stop, evidence nil (no promotion past secret) | first readable matched candidate; its readable range (true/false) decides; secret range → nil/hidden, no fallthrough |
| explicit-target | `@target` (no conditions) | secret/nonexistent target → nil | target range |
| aim | bare `/use` — next input is aiming cursor, no unit proof | — | dot hidden (documented, below); hard-target probe still feeds tint via ReadyState |
| cursor/unknown/confirm | — | — | hidden |

Aim decision (documented absence): keep dot hidden for `aim`. The bare macro
enters aiming/auto-select; range to hard/soft target is not proof of
next-input usability for ground-aimed use, and the pinned range-deck
semantics assert aim-hidden (comment at `:1604`, range-verify test). Unit
items in soft/explicit modes (the reported quest-item case) get the dot.
Aim tint behaviour is unchanged, and aim Smart buttons still register for
the ticker so tint/area re-evaluate periodically.

## Fix (`fix.diff`, LAB only)

- Weak set `CrossbarSmartButtons` (mode `k`): buttons seen with a visible
  Smart payload in `UpdateCrossbarVisual` register themselves.
- One shared `C_Timer.NewTicker(0.25, CrossbarDotTick)`, created lazily on
  first registration (`EnsureCrossbarDotTicker`, nil-C_Timer guarded).
- Each tick: for every registered button, fresh `CrossbarDisplay(button)`;
  if visible + Smart payload → `UpdateCrossbarVisual(button, display)`
  (re-probes range evidence, dot/area/tint). Otherwise collect stale:
  unregister + one cleanup `UpdateCrossbarVisual` pass so dot/area/tint do
  not linger after payload removal/hide.
- Ticker cancels itself when the set empties. Hidden/removed buttons are
  unregistered on the tick that sees them; no calls after stop.
- Placement in LAB (not Presentation): the stale state lives in LAB
  (`CrossbarVisual`/dot/area), LAB owns `UpdateCrossbarVisual`, and LAB's
  ticker works for any Smart-payload producer without touching the
  (still undeployed secretfix) Presentation file. Presentation unchanged.

## Tests (`tests/logs/`)

- `dotfix-fixed.log` — extended harness `tests/verify-dot.lua` (range-verify
  base + C_Timer mock + display counter): **16 tests, 0 failed** (11 original
  range tests + movement-only flip within one tick with no events, hard
  friendly→softenemy macro-order decision, aim documented absence, ticker
  stop on removal/hide with no calls after, secret evidence hidden/no error).
- `range-verify-fixed.log` — verbatim previous range-verify vs fixed LAB:
  **11 tests, 0 failed**.
- `dotfix-negative-control.log` — same new harness vs installed LAB:
  4 expected failures (no ticker), macro-order test passes on both
  (walk pre-existing, unchanged).
- `syntax.log` — luac + luajit clean. Linux host-side luajit re-check after upload.

## Deploy list (LAB only)

1. `ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua`
   `bcb53ee49c978e5fb56bf59c7d962b716dbde32ef07923c93ed68dd05463e3ec`

Note: installed `Presentation.lua` is still pre-secretfix (`7dac4181…`);
that pending deploy from the secretfix stage is unaffected by this fix.

## Addendum 2026-12-11: CPEQButton purge ported into modularized Presentation

The secretfix Presentation deploy (`f7614f14…`) was overwritten by the
0.13.0 modularization (canonical/installed returned to `7dac4181…`, no
`eventsRegistered` anywhere). The purge is now ported into current
canonical `Presentation.lua` at line 651 (immediately after the
`S.button = CreateFrame(...)` CPEQButton creation in `ensureButton`,
before `RegisterForClicks`), same dispatcher-removal pattern as LAB.
Validated: secretfix harness 7/7 with dotfix LAB + patched Presentation
(`tests/logs/secretfix-harness-dotfix-bundle.log`), modular Smart suite
968/968 in a temp canonical copy (`tests/logs/smart-suite-pres-patched.log`),
verify-dot 16/16 unchanged (LAB untouched). Patched file written to
canonical source and to this stage's `candidate/` (identical hashes);
installed file untouched (`7dac4181…`).

Additional deploy file (parent deploys dotfix bundle together):

2. `ConsolePort_SmartExtraButton/Presentation.lua` (base `7dac4181…`)
   `73e0aaa29457f57650eb96f3d479065dc28c887f143827a914ab2ca1269bcd26`

## Addendum 2026-12-11 (later): 0.25s ticker replaced by soft-target events

User direction: polling is overkill; refresh only when the soft target
changes. The `C_Timer.NewTicker(0.25, …)` machinery from the dotfix above
is removed entirely (weak registry kept). `InitializeEventHandler` now
registers `PLAYER_SOFT_ENEMY_CHANGED`, `PLAYER_SOFT_FRIEND_CHANGED`, and
`PLAYER_SOFT_INTERACT_CHANGED` (all verified in pinned
UnitDocumentation — enemy/friend payload-free, interact carries
old/new WOWGUIDs which the handler ignores; `PLAYER_SOFT_TARGET_CHANGED`
does not exist there and is not registered), and LAB `OnEvent` calls
`RefreshCrossbarSmartButtons()` for those events, re-evaluating each
tracked visible Smart-payload button with a fresh `CrossbarDisplay`.
Existing `PLAYER_TARGET_CHANGED -> UpdateRangeTimer` and
ACTIONBAR_UPDATE_* paths are untouched. Accepted tradeoff (explicit user
preference): a pure movement range change with the same soft target may
stay stale until the next relevant event — no periodic check remains.

Tests: `tests/verify-dot-event.lua` 17/17 (incl. no-ticker source asserts,
softinteract-change same-frame flip, removed/hidden no-op), range-verify
11/11 vs new LAB, secretfix harness 7/7 with unchanged Presentation
candidate. Logs in `tests/logs/*dotfix2*`. Deploy LAB hash superseded:
`bcb53ee49c978e5fb56bf59c7d962b716dbde32ef07923c93ed68dd05463e3ec`
(diff vs ticker candidate in `fix-dotfix2.diff`).
