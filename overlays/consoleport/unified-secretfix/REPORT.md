# Secret-cooldown Lua errors (12.1.7) — diagnosis + staged fix

Stage only on the Linux host: `~/wow-addon-src/.cp-unified-20261209-secretfix/`.
No installs, no game/reload, no git. Parent deploys/publishes.

## Verdict: pre-existing upstream LAB/template × 12.1.7 secrets — NOT a seam-port regression

Evidence:

- Retained Linux host logs: the error appears **7 times in the current session
  only**, first at `12/10 12:02:07.778`, last `12:03:27.521`
  (`Logs/General.log`, grep in `tests/log-evidence.txt`). No
  `General.log.old` is retained on the Linux host (rotation at the 11:57 session
  start left only AccountData/EditMode/QuestCache `.old` files, none contain
  the error; a bounded grep of all Linux host Logs + wow-addon-src found the
  string only in current `General.log`). Deck host was unreachable during
  investigation (SSH timeout), so the pre-Dec-9-19:09 session cannot be
  checked directly — first-occurrence dating therefore rests on the code
  path below, not on rotated logs.
- The stack contains **no LAB/seam/Smart frames** — it is entirely Blizzard
  dispatch: `ActionBarActionEventsFrameMixin:OnEvent` loop
  (`Blizzard_ActionBar/Shared/ActionButton.lua:344`) →
  `frame:OnEvent` SPELL_UPDATE_ICON branch (`:1053`, `self:Update()`) →
  mixin `Update` (`:610`) → `ActionButton_UpdateCooldown` (`:859`) →
  `ActionButton_ApplyCooldown` (`:883`) → `SetCooldown(start, …)` (`:864`)
  rejecting a secret `startTime` from `GetActionCooldown`/`GetSpellCooldown`
  (`:846`/`:850`). Line numbers verified against wow-ui-source `live`
  `Interface/AddOns/Blizzard_ActionBar/Shared/ActionButton.lua`.
- The registration path is vanilla upstream behaviour, identical in vanilla
  LAB `8fd1f467…` and in the seam-era LAB (previous task's diff: no hunks in
  button creation): template `OnLoad`
  (`ActionBarActionButtonMixin:OnLoad`, `:477`) registers every
  `ActionButtonTemplate` button into `ActionBarButtonEventsFrame` (`:492`,
  tinsert) and calls mixin `UpdateAction` (`:562`) → `Update` (`:579`),
  which registers into `ActionBarActionEventsFrame` when the button has an
  action (`:602-604`). LAB buttons are created with that template
  (`LibActionButton-1.0.lua:243`), CPEQButton with
  `SecureActionButtonTemplate` (`Presentation.lua:648`). Both managers then
  update these buttons themselves, but the Blizzard dispatcher entries made
  at creation persist, so Blizzard's own `OnEvent→Update→SetCooldown` runs
  on addon-created secure buttons and rejects secret cooldown values in
  12.1.7. Upstream CP already purges *Blizzard's own* buttons from these
  dispatchers (`ConsolePort_Bar/Controller/Blizzard/Mainline.lua`
  `purgeFromDispatchers`, Bartender4 pattern) — LAB/CPEQ buttons were never
  purged.
- Seam hooks are not in this path: unified LAB refresh calls only LAB-local
  `UpdateCooldown` (Feat/duration-object branch; seam item branch is
  `CrossbarKnown`-guarded and builds a duration object, spell/action branches
  forward opaque duration objects). Manager/Local have no `SetCooldown`
  calls. The client/CP update to 12.1.7 / CP 3.3.21 landed Dec 9 (wipe
  19:09, unified deploy 20:49), matching first notice.

## Fix (narrowest, unified-lineage files only; see `fix.diff`)

1. **LAB `LibActionButton-1.0.lua`** (base = deployed unified `8c13f717…`):
   - `CreateButton`: after creation (before `return button`), remove the
     button from `ActionBarActionEventsFrame.frames` (map) and
     `ActionBarButtonEventsFrame.frames` (array sweep), and set
     `button.eventsRegistered = true` so mixin `Update` cannot re-register
     it. Ported pattern from upstream CP `purgeFromDispatchers`.
   - Feat-branch stock cooldown: guard `isActive`/`shouldReplaceNormalCooldown`
     reads with the existing seam-local `CrossbarKnown` (secret → treated
     inactive → that tick clears instead of passing secrets onward).
   - Legacy-branch `UpdateCooldown`: if any cooldown/charge/LoC field is
     secret (`CrossbarKnown` over all numeric/bool fields), clear the three
     cooldown frames and return — never reach `CooldownFrame_Set`/
     `SetCooldown` with secrets. Non-secret behaviour unchanged.
2. **Smart `Presentation.lua`** (base = installed 0.13.1 `7dac4181…`):
   - `ensureButton`: same dispatcher purge + `eventsRegistered = true` for
     CPEQButton right after creation/hook registration. Smart updates
     CPEQButton itself via its own event frame/tickers.
3. Manager/Local: untouched (no `SetCooldown` paths; LAB-local seam cooldown
   path was already duration-object/secret-guarded).

Re-merge note: the unified single-file Smart source (`3fd23998…`, pre-split)
needs the same 15-line purge after its CPEQButton creation
(`SecureActionButtonTemplate` at ~line 2283) if parent ever re-splits from
single-file; the deployed file to patch now is `Presentation.lua`.

## Tests (`tests/`, logs included)

- `secretfix-fixed.log` — extracted-path harness (`tests/verify-secretfix.lua`,
  Lua 5.4 with `issecretvalue` mocks): **7 tests, 0 failed**. LAB purge and
  Presentation purge remove the button from both dispatcher tables and set
  `eventsRegistered`; Feat secret `isActive` → cleared, no
  `SetCooldownFromDurationObject`, no error; Feat non-secret → duration
  swipe as before; Feat seam spell display → duration-object update still
  fires (presentation ticker path intact); legacy secret `startTime` → no
  `CooldownFrame_Set`, cleared, no error; legacy non-secret →
  `CooldownFrame_Set(cooldown, 10, 5, …)` as before.
- `secretfix-negative-control.log` — same harness vs unfixed LAB/Presentation:
  4 expected failures (purge anchors absent; Feat passes secret through;
  legacy compares/calls with secret) — confirms the guards are the fix.
- `range-verify-fixed-lab.log` — previous stage's y-range-dot harness against
  fixed LAB: **11 tests, 0 failed** (seam presentation unchanged).
- `syntax.log` — `luac -p` + `luajit -b` clean on both fixed files.
  (Linux host-side luajit re-check after upload included in session transcript.)

## Exact deploy list (parent deploys from `candidate/`)

1. `ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua`
   `bf4fe920a4feb5db797d2a61fcbf7696e5af21a25d70e8ab81acbd12c2ab9a52`
2. `ConsolePort_SmartExtraButton/Presentation.lua`
   `f7614f14eb2dfa45e087fbedd2bbdd446a7bba745e18ef2ac596da0e72ce81be`

Nothing else. Installed files verified untouched at staging time
(LAB `8c13f717…`, Presentation `7dac4181…`).
