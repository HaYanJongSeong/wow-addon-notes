# Addon review 2026-11-29

Findings from cross-reading the installed addon set (ConsolePort, ExtraQuestButton,
AzerPad, Pawn, GatherMate2, HandyNotes) against our three addons. Each item says
what the reference addon does instead, so the fix is not a guess.

## Fixed in this pass

| # | Addon | Issue | Reference pattern |
|---|---|---|---|
| P3 | SmartExtraButton | `RegisterEvent` unguarded (20 calls) in file scope; one bad event name killed file load, taking the slash commands with it | `C_EventUtils.IsEventValid` + `pcall` (`ConsolePort/Utils/Utils.lua:453-462`, `AzerPad/Core.lua:115-124`) |
| H2 | SmartExtraButton | Quest item scan called `C_QuestLog.GetQuestLogSpecialItemInfo` (does not exist) and global `GetNumQuestLogEntries` (removed in 9.0.1), so it always returned nil | `C_QuestLog.GetLogIndexForQuestID` then global `GetQuestLogSpecialItemInfo(index)` (`ExtraQuestButton/utils.lua:78-83`) |
| H3 | SmartExtraButton, BugFix | SavedVariables read at file scope; the client replaces the global after addon code runs, so the addon kept an orphan table and settings never persisted | adopt in own `ADDON_LOADED`, merge nil keys only, then normalise (`ConsolePort_BugFix` adoptSaved) |
| WQ | SmartExtraButton | No world quest watch source | `C_QuestLog.GetNumWorldQuestWatches` (`ExtraQuestButton/utils.lua:207-208`) |
| TOC | all three | Inconsistent `## Interface` lists | unified to `120105, 120107, 16001` |

## Open at time of writing

| # | Addon | Issue | Reference pattern |
|---|---|---|---|
| P1 | SoftTip | DB init only on `PLAYER_LOGIN`; no `ADDON_LOADED` path, so a late load leaves `db` nil forever | adoptSaved pattern above |
| P2 | SoftTip | Four soft-target CVars written once at login; AzerPad resets them to `1` and ConsolePort rewrites them on settings change | AzerPad re-applies on `GAME_PAD_ACTIVE_CHANGED` (`AzerPad/CVars.lua:206-215`) |
| P4 | SmartExtraButton | Binding re-claim runs on the same frame; ConsolePort claims on the next frame and hooks `SetOverrideBinding*` to take keys back | `CPAPI.Next` deferred claim (`ConsolePort/Controller/Bindings.lua:141-151`) |
| P5 | SoftTip | Does not check whether the global `GameTooltip` is owned by someone else | `hooksecurefunc(GameTooltip,SetOwner)` + `OnHide` (`ConsolePort/Controller/Targeting.lua:313-327`) |
| P6 | SmartExtraButton | Crossbar slot fallback names `ConsolePortGamepadBar*Slot*` are Camelot-only (`GamepadActions.lua:1` gates on `CPAPI.IsCamelotVersion`), so Retail never creates them | `ExtraActionButton1`, `Actionbar.lua:39`, `GetBindingKey` (`Gamepad.lua:630-634`) |
| P7 | SmartExtraButton | Forces `GamePadCursorCenteredEmulation=1` and `CursorCenteredYPos=0.675` every login, overwriting ConsolePort and the user setting (Reticle Position default 0.6) | write only when different, keep the previous value (`AzerPad/CVars.lua:74-86`) |
| P8 | SoftTip | Event handlers run outside `pcall` | `pcall` per dispatch (`BugFix`, `SmartExtraButton`) |
| P9 | SoftTip | Uses `issecretvalue` only | add `canaccessvalue` (`BugFix:145-158`), `scrubsecretvalues` (`ConsolePort/Utils/Wrapper.lua:341`) |
| P10 | BugFix | File-scope `record(true)` runs before `adoptSaved`, so saved `diag`/`errors`/`queueLog` are ignored on every load | adopt first, then record |
| P11 | all three | Combat deferral is a boolean, so repeated work loses ordering | keyed queue flushed on `PLAYER_REGEN_ENABLED` (`AzerPad/Core.lua:163-179`, `RelaTable/RelaTable.lua:145-168`) |
| P12 | SoftTip | Permanent event registration and unconditional 4 Hz polling | unregister on disable (`ConsolePort_CombatModeCrosshair/Core.lua:132-136`), `CPAPI.Debounce`/`CPAPI.Next` |

## Key binding rules that must not regress

- Never call the global `SetBinding`, `SaveBindings`, `SetOverrideBindingClick` or
  `ClearOverrideBindings`. The 0.8.0 incident reset the player bindings.
- Frame-local `SetBindingClick` / `ClearBindings` inside the secure attribute
  snippet is the ExtraQuestButton pattern and is safe.
- `RegisterStateDriver` with a state the addon owns (no modifier condition) does
  not collide with ConsolePort. Modifier-bearing drivers are handed to
  ConsolePort (`ConsolePort/Controller/Layers.lua:804-812`).

## Open items that need a live client

- P4 and P6 need in-game confirmation (which key wins, which slot exists).
- The `CP_Dundun` macro body is correct but is not bound to any key yet.
  `ALT-PADLSHOULDER` is the RB+LB chord (`GamePadEmulateShift=PADLTRIGGER`,
  `GamePadEmulateAlt=PADRSHOULDER`).
- LT/RT crosshair targeting macros are bound but untested in combat.
