-- ConsolePort_SmartExtraButton
-- Standalone child addon. Owns ONE smart secure button; the player binds it
-- in-game (Keybindings / macro) to Y (PAD4) or any other key.
-- Folder/file/toc title are ConsolePort_SmartExtraButton; the internal
-- descriptors stay CPEQ (CPEQ* globals, CPEQDB SavedVariables) so saved data and
-- the in-game command family keep working. The folder/file name is the addon
-- identity; CPEQ is only the internal prefix.
-- The button is clicked with /click CPEQButton (or a macro bound in-game), so
-- the same press can do two-stage ground targeting:
--   press 1: /cast (or /use) the ability
--   press 2: /stopspelltarget + [@cursor] (default) -> casts instantly at the cursor
--
-- PRESS-1 CAST MODE (db.castmode, our own CPEQDB, default 'soft'):
--   'soft': press 1 auto-casts at the player's CURRENT target when it is a
--     hostile unit, otherwise at the game's SOFT target, otherwise at the soft
--     interact target. When no condition matches, the final bare
--     '/cast <spell>' line leaves the game in its own targeting mode, so the
--     second press still confirms at the crosshair. The manual target line
--     comes FIRST and no target-changing verb is ever emitted: if the manual
--     target is friendly or otherwise not harmful, [@target,harm,...] is false,
--     the line is skipped, and the manual target is left untouched.
--       /cast [@target,harm,exists,nodead] <spell>
--       /cast [@softenemy,exists,harm,nodead] <spell>
--       /cast [@softinteract,exists] <spell>
--       /cast <spell>
--     Item mode uses the same four-line order with /use. Since 0.9.4 there is
--     NO '/click' fallback in macrotext: with no resolved item/spell the button
--     becomes a secure action button instead (see EXTRA ACTION below).
--   'aim': press 1 only starts targeting (previous behavior); press 2 casts.
--   Switch with /cpsmart castmode soft|aim. Ground-targeted spells that reject
--   @softenemy simply fall through to the bare /cast line -> normal aiming.
--
-- EXTRA ACTION (ExtraActionButton1) INTEGRATION -- 0.9.4:
--   Since WoW 11.0.2 a macro can NO LONGER /click another button from macrotext
--   (https://warcraft.wiki.gg/wiki/MACRO_click). The old
--   '/click ExtraActionButton1' prefix silently did nothing: Y reached us but
--   the eye-icon action never fired. CPEQButton now executes the action ITSELF
--   with protected type='action' / action=<id>, read read-only from
--   ExtraActionButton1.action, then CPAPI.ExtraActionButtonID, then 217.
--   Protected attributes are written OUT OF COMBAT only; in combat we defer
--   via `pending` and apply on PLAYER_REGEN_ENABLED. PRE never touches
--   type/action/macrotext in the action fallback state.
--   db.extra: 'auto' (default -- active native extra action wins),
--   'on' (always the action), 'off' (no action branch; item/spell only).
--   PRE also increments a READ-ONLY `debugClicks` counter on every click, so
--   /script print(CPEQButton:GetAttribute('debugClicks')) proves in-game that
--   Y reached this button. It affects no behaviour.
--
-- AUTO CANDIDATES (0.10.0):
--   Y can now cycle a READ-ONLY discovered list of quest items (full quest log
--   plus the watch list), active zone abilities not already on the action bar,
--   and the native extra action. collectCandidates() stores only in OUR CPEQDB
--   (candidates array + candidateIndex integer); no ConsolePort DB, binding or
--   CVar write is involved. `/cpsmart next` (alias `cycle`) advances the index
--   and stamps that candidate immediately out of combat (in combat: persist
--   the index + `pending`, apply on PLAYER_REGEN_ENABLED). A Y PRESS NEVER
--   advances the index -- cycling is command-only. db.mode is left untouched:
--   the secure 'mode' attribute alone selects the PRE macro family, so the
--   saved item/spell setting survives a cycle. Spells/items get plain /cast
--   and /use macros (no /click chaining); actions keep the type=action path
--   and the read-only debugClicks counter.
--
-- SECOND-PRESS ANCHOR (db.anchor, our own CPEQDB, default 'cursor'):
--   'cursor': /stopspelltarget .. /cast (or /use) [@cursor] <spell|item>
--   'target': /stopspelltarget .. /cast (or /use) [@target] <spell|item>
--   SoftTip draws the crosshair at CursorCenteredYPos, so the game cursor and
--   the crosshair coincide: [@cursor] is the default now. A stored 'target'
--   from an older build is migrated to 'cursor' once (db.anchorMigrated).
--   'target' remains a manual option for setups where the cursor is offset.
--   Switch with /cpeq anchor cursor|target. Neither anchor writes any
--   ConsolePort setting or CVar.
--
-- HARD RULE (user): never write/modify ConsolePort settings.
--   This file does NOT call ConsolePort / CPAPI APIs and does NOT touch
--   ConsolePort SavedVariables. It creates its own frames, its own
--   SavedVariablesPerCharacter (CPEQDB), and ONE secure button.
--
-- BINDING RULE (0.9.0 incident): this addon NEVER writes key bindings.
--   0.8.0 called the client's binding-write APIs and a gamepad override. That
--   fought ConsolePort's own gamepad binding rewrite, so the in-game binding
--   set was reset when the client was force-closed (the disk copy survived).
--   Since 0.9.0 no binding write API is called at all:
--     * db.bindMode is always 'off' (forced on load); the old saved PAD4 value
--       (db.prevPad4) is deleted. 'off' now means "no SAVED binding is ever
--       written"; the key is borrowed at runtime instead (see 0.11.0 below).
--     * The button is CPEQButton; the player may still set Y (PAD4) themselves
--       in the game's Keybindings to '/click CPEQButton' (or a /click macro).
--     * /cpsmart bind prints GetBindingAction('PAD4'),
--       GetBindingAction('ALT-PAD4'), bindMode and the button name. With an
--       argument (pad4|alt|off) it only selects which key the 0.11.0 secure
--       snippet borrows; no saved binding is ever touched.
--   Do not reintroduce binding writes. The offline test suite asserts that the
--   source contains no binding-write API calls.
--
-- SECURE SNIPPET KEY BORROW (0.11.0, pattern borrowed from ExtraQuestButton,
-- p3lim -- ExtraQuestButton/addon.lua:23-58 / :97-130 / :234-246):
--   * ATTRIBUTE_HANDLER is stamped into the button's '_onattributechanged'
--     attribute; it only runs because the button now carries
--     'SecureHandlerStateTemplate, SecureHandlerAttributeTemplate' as well.
--   * While the button is SHOWING, the handler registers the borrowed key with
--     ConsolePort Layers' secure OVERRIDE claim, or the frame's own priority
--     override on versions without Layers, after checking GetBindingKey.
--   * While HIDDEN it releases that claim/override, revealing the prior binding.
--   * Frame-level SetBindingClick / ClearBindings are NOT the global binding
--     writers: SetBinding / SaveBindings / SetOverrideBindingClick /
--     ClearOverrideBindings are still never called anywhere in this file, so
--     the saved binding set can never be lost (0.9.0 incident stays fixed).
--   * A 'visible' state driver (ExtraQuestButton:120) hides the button while
--     the extra action bar or a pet battle is up, which is exactly when PAD4
--     must go back to the native EXTRAACTIONBUTTON1. db.bindParent picks the
--     borrowed key: 'PAD4' (default) | 'ALT-PAD4' | 'off'.
--   * The quest item / assigned spell is exposed as the DIRECT secure
--     attributes `item='item:<id>'` / `spell=<id>` (ExtraQuestButton
--     UpdateAttributes pattern). No '/click ExtraActionButton1' chain exists
--     (macro-to-button /click is blocked since 11.0.2).
--
-- GLOBAL MACROS (0.9.1): instead of binding keys, the addon creates two global
--   macros at load ONLY when they are absent: CPEQ_Y (/click CPEQButton) and
--   CPEQ_Clear (/cleartarget). Existing macros are never edited, so player edits
--   survive. The player drags them onto Y (PAD4), B (PAD2) or any slot in the
--   game's own UI. /cpsmart status shows each macro's creation status and
--   /cpsmart macros is a read-only summary. CreateMacro is pcall-guarded with
--   one chat warning and no retry loop. No binding API is involved.
--
--   USER-APPROVED EXCEPTION -- exactly TWO game CVars are written (at load,
--   on PLAYER_LOGIN, and after combat) so the crosshair alignment survives a
--   full game restart:
--     GamePadCursorCenteredEmulation = '1'     (hide the game cursor)
--     CursorCenteredYPos             = '0.675' (crosshair at its original height)
--   Adjust with /cpeq y <0.01..0.99> if needed. NO other CVar is touched:
--   NOT GamePadCursorCentering, NOT mouseAlwaysCentered, and NOT any
--   ConsolePortSettings / ConsolePortSavedVariables value.
--
-- Why SecureHandlerWrapScript is REQUIRED (a bare '_onclick' does NOT work):
--   On 'SecureActionButtonTemplate,SecureHandlerBaseTemplate' the OnClick script
--   is SecureActionButton_OnClick -- the protected cast. Only
--   SecureHandlerClickTemplate wires OnClick to SecureHandler_OnClick, which is
--   the code that reads the '_onclick' attribute. We do NOT use that template,
--   so stamping '_onclick' would be dead. Wrapping OnClick with a
--   SecureHandlerBaseTemplate header runs PRE as a preBody BEFORE the protected
--   cast, so step N's macrotext is chosen and applied first, then consumed by
--   the cast. This is the same pattern used by ConsolePort_ForeverMod.
--
-- Why the step advances UNCONDITIONALLY 1 -> 2 -> 1:
--   SpellIsTargeting is NOT readable from the restricted/secure environment.
--   We therefore cannot branch on "are we currently targeting?" inside PRE.
--   We advance on every click deterministically instead, and we never call
--   SpellIsTargeting anywhere in this file. If the player cancels a targeting
--   phase (ESC / right-click), the next press simply resumes the cycle; press
--   twice in a row is the intended auto-cast-at-crosshair gesture.

local M = {}
M.Version = '0.11.21'
_G.CPEQ = M -- public API: _G.CPEQ.Version == M.Version (readable in-game)

local ADDON_NAME = ... or 'ConsolePort_SmartExtraButton'

-- The ONLY two game CVars this addon is allowed to write. Exact values were
-- verified in-game (see header comment). Do not add a third.
local WANT_CENTER_EMULATION = '1'
local WANT_CROSSHAIR_Y = '0.675'

local BUTTON_NAME = 'CPEQButton'

-- Shared crosshair state: ConsolePort_SoftTip owns the crosshair when installed.
local SHARE_KEY = 'ConsolePort_SmartExtraButton'
local usingShared = false
local sharedOwner = nil

local inCombatOverride = nil -- test-only override via M.SetInCombat
local button, header, events
local wrapped, pending
-- 0.11.0 secure-snippet binding state. `pendingBind` is the in-combat defer of
-- updateBinding() (the ExtraQuestButton `addon:DeferMethod` pattern, applied on
-- PLAYER_REGEN_ENABLED). `lastSnippet` / `lastDriver` keep updateBinding()
-- idempotent so a repeated call never churns the state driver.
local pendingBind = false
local lastSnippet, lastDriver, appliedBindingKey
local bindingStamp = 0 -- change trigger for the '_onattributechanged' re-run
local currentItem = nil
local currentSource = 'fallback'
local lastCVarWrites = {} -- what applyTargetingCVars wrote on its last run
-- 0.11.3 (P7): name -> '<current>-><want>' while an EXTERNAL writer (ConsolePort
-- Mouse:SetEnabled, AzerPad, ...) disagrees with our approved value. Cleared the
-- moment the value matches again. Reported as one `cvarDrift=` line, never as an
-- error, and only ever for the two approved CVars.
local cvarDrift = {}
-- 0.11.1: events the registration guard had to skip. Counted by
-- RegisterEventSafe() (declared next to ensureEvents() below) and reported
-- as `eventsSkipped=<n>` on one line of /cpsmart status.
local eventsSkipped = 0

-- Native extra-action slot. READ-ONLY resolution, never writes anything:
-- ExtraActionButton1.action -> CPAPI.ExtraActionButtonID -> 217. 0.9.4 removed
-- every '/click ExtraActionButton1' macro chain (blocked since 11.0.2).
local DEFAULT_ACTION_ID = 217

local function resolveExtraActionId()
	local function valid(v)
		local n = tonumber(v)
		if n and n > 0 and n == math.floor(n) then return math.floor(n) end
		return nil
	end
	local f = rawget(_G, 'ExtraActionButton1')
	if f then
		if type(f.GetAttribute) == 'function' then
			local ok, v = pcall(f.GetAttribute, f, 'action')
			if ok then
				local id = valid(v)
				if id then return id end
			end
		end
		local ok, v = pcall(function() return f.action end)
		if ok then
			local id = valid(v)
			if id then return id end
		end
	end
	local cpapi = rawget(_G, 'CPAPI')
	if type(cpapi) == 'table' then
		local ok, v = pcall(function() return cpapi.ExtraActionButtonID end)
		if ok then
			local id = valid(v)
			if id then return id end
		end
	end
	return DEFAULT_ACTION_ID
end

local actionId = DEFAULT_ACTION_ID
local useAction = false
local fallback = 'none'

-- PRE runs in the restricted environment with `self` = the wrapped button.
-- It must use only secure attributes (no secret-value reads, no protected API).
-- The FIRST line is a pure observation counter: it proves a click reached us
-- (/script print(CPEQButton:GetAttribute('debugClicks'))) and changes nothing.
-- In the action fallback state we do NOT touch type/action/macrotext/step:
-- those protected attributes were set out of combat and macro /click chaining
-- is blocked in 11.0.2+. Only a real item/spell macro switches back to macro.
local PRE = table.concat({
	"self:SetAttribute('debugClicks', (tonumber(self:GetAttribute('debugClicks')) or 0) + 1)",
	"if self:GetAttribute('useAction') then return end",
	"local mode = self:GetAttribute('mode') or 'item'",
	"local s = self:GetAttribute('step') or 1",
	"local key = (mode == 'spell' and 'macroSpell' or 'macroItem') .. s",
	"local macro = self:GetAttribute(key)",
	"if not macro then return end",
	"if mode == 'item' and self:GetAttribute('hasSecondary') then",
	"  local alt = self:GetAttribute('macroItemSecondary')",
	"  if alt then macro = macro .. '\\n' .. alt end",
	"end",
	"self:SetAttribute('type', 'macro')",
	"self:SetAttribute('macrotext', macro)",
	"self:SetAttribute('step', (s % 2) + 1)",
}, '\n')

-- 0.11.0 -- SECURE ATTRIBUTE SNIPPET (pattern borrowed from ExtraQuestButton,
-- p3lim: ExtraQuestButton/addon.lua:23-58 ATTRIBUTE_HANDLER).
--
-- This is the body of the button's '_onattributechanged' secure attribute. It
-- only runs when the frame carries SecureHandlerAttributeTemplate, so that
-- template is part of the button's template list (see ensureButton()).
--
-- ConsolePort 3.3.20 routes the bar through Layers at BASE. Use its secure
-- Claim/Release path (same as ConsolePort's Interact driver) so a bar refresh
-- does not displace us and NAV/MODAL still win. Older versions use the Retail
-- restricted frame method (first argument is boolean priority, not a slot).
-- Neither path writes saved bindings.
local ATTRIBUTE_HANDLER = [[
	local bindingParent, configured = %q, %q
	local layers = %s and self:GetFrameRef('CPEQLayers')
	local owner = layers and self:GetName()
	if name == 'binding-release' then
		if layers then
			layers:RunAttribute('Release', owner, configured)
		else
			self:ClearBindings()
		end
		return
	end
	if name ~= 'item' and name ~= 'spell' and name ~= 'useAction'
		and name ~= 'state-visible' and name ~= 'binding' then return end

	local item = self:GetAttribute('item')
	local spell = self:GetAttribute('spell')
	local useAction = self:GetAttribute('useAction')
	local active = (item ~= nil and item ~= '') or (spell ~= nil)
		or (useAction ~= nil and useAction ~= false)
	local visible = active and self:GetAttribute('state-visible') ~= 'hide'
	if visible then self:Show() else self:Hide() end

	if visible then
		local key1, key2 = GetBindingKey(bindingParent)
		if key1 == configured or key2 == configured then
			if layers then
				layers:RunAttribute('Claim', owner, 'OVERRIDE', configured, 'click', owner, 'LeftButton')
			else
				self:ClearBindings()
				self:SetBindingClick(true, configured, self, 'LeftButton')
			end
			return
		end
	end
	if layers then
		layers:RunAttribute('Release', owner, configured)
	else
		self:ClearBindings()
	end
]]

local function inCombat()
	if inCombatOverride ~= nil then return inCombatOverride end
	return (InCombatLockdown and InCombatLockdown()) or false
end

-- Persist the two targeting CVars so a full game restart keeps the cursor
-- hidden and the cast point on the crosshair. Only these two keys are ever
-- written; a matching value is left untouched. OUT OF COMBAT only: in combat
-- we defer via `pending` and retry on PLAYER_REGEN_ENABLED.
--
-- 0.11.3 (P7): ConsolePort writes the same pair out from under us.
--   Controller/Mouse.lua:396-400  Mouse:SetEnabled(true) ->
--     db:SetCVar('GamePadCursorCenteredEmulation', 0)
--   View/Cursors/Crosshair.lua:28  Crosshair:Move() reads CursorCenteredYPos
--   View/Cursors/SwingTimer.lua:133  same for the reticle
-- When that write lands, the cursor roams freely while the crosshair (and
-- SoftTip's reticle, which is placed from the same CVar) stays at 0.675 -- two
-- different units. ConsolePort_SoftTip's TooltipToken() resolves LT/RT
-- targeting with mouseover FIRST, so mouseover-first is only sound while
-- centered emulation is ON; with it OFF the soft token is the honest fallback
-- and the crosshair must not be trusted as the cursor. SoftTip owns that
-- decision and its file is out of scope here, so this addon only restores the
-- precondition (re-assert our two values) and reports the disagreement as
-- `cvarDrift=<name>:<cur>-><want>` instead of silently losing the alignment.
local MANAGED_CVARS = {
	['GamePadCursorCenteredEmulation'] = WANT_CENTER_EMULATION,
	['CursorCenteredYPos'] = WANT_CROSSHAIR_Y,
}

local function applyTargetingCVars()
	if not (GetCVar and SetCVar) then return end
	if inCombat() then pending = true; return end
	local writes = {}
	local function assertOne(name, want)
		if GetCVar(name) ~= want then
			SetCVar(name, want)
			writes[#writes + 1] = { name = name, value = want }
		end
	end
	assertOne('GamePadCursorCenteredEmulation', WANT_CENTER_EMULATION)
	assertOne('CursorCenteredYPos', WANT_CROSSHAIR_Y)
	lastCVarWrites = writes
	-- Both back on target: a drift recorded earlier is over.
	for name, want in pairs(MANAGED_CVARS) do
		if GetCVar(name) == want then cvarDrift[name] = nil end
	end
end

-- 0.11.3 (P7): CVAR_UPDATE for one of OUR two CVars. Any other CVar name is
-- returned from before a single read: the approved write set stays exactly two
-- keys, and a CVar we do not manage is never re-asserted, reported or touched.
-- Same value -> skip (our own write echoing back, or ConsolePort agreeing);
-- different value -> record the drift and put it back, deferring to
-- PLAYER_REGEN_ENABLED in combat (the existing `pending` path).
local function handleCVarDrift(name)
	local want = MANAGED_CVARS[name]
	if not want then return false end
	if not (GetCVar and SetCVar) then return false end
	local ok, cur = pcall(GetCVar, name)
	if not ok or cur == nil then return false end
	cur = tostring(cur)
	-- Same value: skip. A previously recorded drift is NOT cleared here -- the
	-- echo of our own SetCVar arrives with the matching value too, and clearing
	-- on it would erase the conflict before anyone could read it. Only a full
	-- applyTargetingCVars pass that finds agreement clears the record.
	if cur == want then return false end
	cvarDrift[name] = cur .. '->' .. want
	if inCombat() then
		pending = true
		return true
	end
	SetCVar(name, want)
	lastCVarWrites[#lastCVarWrites + 1] = { name = name, value = want }
	return true
end
M.HandleCVarDrift = handleCVarDrift

-- One line for /cpsmart status and /cpeq cvars: 'none', or one
-- '<name>:<cur>-><want>' entry per managed CVar (stable order).
local function cvarDriftBody()
	local parts = {}
	for _, name in ipairs({ 'GamePadCursorCenteredEmulation', 'CursorCenteredYPos' }) do
		local d = cvarDrift[name]
		if d then parts[#parts + 1] = name .. ':' .. d end
	end
	if #parts == 0 then return 'cvarDrift=none' end
	return 'cvarDrift=' .. table.concat(parts, ',')
end

local function cvarDriftText() return 'CPEQ cvars: ' .. cvarDriftBody() end

local function say(...)
	if print then print(...) end
end

-- GLOBAL MACROS (0.9.1): two helper macros the player can drag onto Y (PAD4)
-- and B (PAD2) in the game's own UI. Creating a macro is NOT binding a key.
-- Fresh installs create the macros. 0.9.3 upgrades ONLY the exact old bodies
-- from before #showtooltip was added, out of combat; every other body is a
-- user edit and is never touched. A failure posts ONE chat line, no retry loop.
local MACRO_DEFS = {
	{ name = 'CPEQ_Y', icon = 'INV_Misc_QuestionMark', body = '#showtooltip\n/click CPEQButton' },
	{ name = 'CPEQ_Clear', icon = 'Spell_Shadow_MindBlink', body = '#showtooltip\n/cleartarget' },
}
-- The two bodies shipped by 0.9.1/0.9.2. Exact match only: a body containing
-- #showtooltip (or any player edit) never reaches EditMacro.
local LEGACY_BODIES = {
	CPEQ_Y = '/click CPEQButton',
	CPEQ_Clear = '/cleartarget',
}
local MACRO_STATUS = { CPEQ_Y = 'pending', CPEQ_Clear = 'pending' }

local function ensureMacros()
	if type(GetMacroIndexByName) ~= 'function' or type(CreateMacro) ~= 'function' then
		for _, def in ipairs(MACRO_DEFS) do
			if MACRO_STATUS[def.name] == 'pending' then
				MACRO_STATUS[def.name] = 'failed'
				say('CPEQ: warning: could not create macro ' .. def.name
					.. ': macro API unavailable')
			end
		end
		return
	end
	for _, def in ipairs(MACRO_DEFS) do
		-- One decision per macro per session: later PLAYER_LOGIN / ADDON_LOADED
		-- calls are harmless no-ops (no retry loop, no repeated warning).
		if MACRO_STATUS[def.name] == 'pending' then
			local ok, index = pcall(GetMacroIndexByName, def.name)
			if ok and type(index) == 'number' and index > 0 then
				-- 0.9.3: migrate the pre-#showtooltip body in place. The read is
				-- guarded; EditMacro is protected, so never call it in combat.
				-- A deferred macro stays pending so a later call can migrate it.
				local migrated = false
				if type(GetMacroInfo) == 'function'
					and type(EditMacro) == 'function' and not inCombat() then
					local read, _, _, body = pcall(GetMacroInfo, index)
					if read and body == LEGACY_BODIES[def.name] then
						local edited, err = pcall(EditMacro, index, def.name,
							def.icon, def.body, 1, 1)
						if edited then
							MACRO_STATUS[def.name] = 'updated'
							migrated = true
						else
							MACRO_STATUS[def.name] = 'failed'
							say('CPEQ: warning: could not update macro ' .. def.name
								.. ': ' .. tostring(err))
						end
					end
				end
				if not migrated and MACRO_STATUS[def.name] == 'pending' then
					MACRO_STATUS[def.name] = 'exists'
				end
			else
				local created, err = pcall(CreateMacro, def.name, def.icon,
					def.body, false)
				if created then
					MACRO_STATUS[def.name] = 'created'
				else
					MACRO_STATUS[def.name] = 'failed'
					say('CPEQ: warning: could not create macro ' .. def.name
						.. ': ' .. tostring(err))
				end
			end
		end
	end
end

local function macroStatusText(name)
	return tostring(MACRO_STATUS[name] or 'pending')
end

-- READ-ONLY snapshot of the live macros (name / icon / first body line).
local function macroSummary()
	local lines = {}
	if type(GetMacroIndexByName) ~= 'function' or type(GetMacroInfo) ~= 'function' then
		lines[#lines + 1] = 'CPEQ macros: macro API unavailable'
		return lines
	end
	for _, def in ipairs(MACRO_DEFS) do
		local ok, index = pcall(GetMacroIndexByName, def.name)
		if not (ok and type(index) == 'number' and index > 0) then
			lines[#lines + 1] = ('CPEQ macro: name=%s body=missing status=%s')
				:format(def.name, macroStatusText(def.name))
		else
			local read, name, icon, body = pcall(GetMacroInfo, index)
			if not read then
				lines[#lines + 1] = ('CPEQ macro: name=%s body=unreadable')
					:format(def.name)
			else
				local first = tostring(body or ''):match('^([^\r\n]*)') or ''
				lines[#lines + 1] = ('CPEQ macro: name=%s icon=%s body=%s')
					:format(tostring(name or def.name), tostring(icon or 'none'), first)
			end
		end
	end
	return lines
end

-- db is OUR OWN SavedVariablesPerCharacter. Never a ConsolePort db.
--
-- LOAD ORDER (the reason for the split below): the client runs this file's
-- scope FIRST, loads CPEQDB from disk SECOND and fires ADDON_LOADED THIRD.
-- So _G.CPEQDB is still empty right here. Publishing our empty table now and
-- adopting the parsed file table later is what adoptSaved() does: reading the
-- SavedVariables at file scope used to leave every write in an orphan table
-- that nothing ever saved back to disk (stale bindMode / spell / item).
local db = {}
_G.CPEQDB = db

-- Where the current anchor value came from, for the diagnostic snapshot:
-- 'default' (fresh save), 'migrated' (old 'target' migrated on this load) or
-- 'saved' (already present in CPEQDB).
local anchorSource = 'saved'
local anchorWasMigrated = false

-- Adopt the client-loaded SavedVariables into OUR table, restore our table as
-- the global (that is what the client saves) and only then run the migration,
-- defaults and normalization -- after the merge, so a stale saved value cannot
-- survive the normalization. `db` is never reassigned: every function below
-- closes over it, so the table identity this addon writes to never changes.
local function adoptSaved()
	-- The SavedVariables file of this addon takes precedence; the legacy name
	-- (CPSEBDB -> CPEQDB) is only inherited when CPEQDB has no file yet, and
	-- both globals are then settled: CPEQDB is ours, CPSEBDB is gone.
	local saved = rawget(_G, 'CPEQDB')
	local own = type(saved) == 'table' and saved ~= db
	if own then
		for k, v in pairs(saved) do
			if db[k] == nil then db[k] = v end
		end
	else
		local legacy = rawget(_G, 'CPSEBDB')
		if type(legacy) == 'table' then
			for k, v in pairs(legacy) do
				if db[k] == nil then db[k] = v end
			end
		end
	end
	_G.CPEQDB = db
	_G.CPSEBDB = nil

	if db.mode == nil then db.mode = 'item' end
	-- Press-1 cast mode: 'soft' (default, auto-cast at target/soft target) or
	-- 'aim' (press 1 only starts targeting). Stored in OUR db only.
	if db.castmode ~= 'soft' and db.castmode ~= 'aim' then
		db.castmode = 'soft'
	end
	-- Second-press cast anchor. SoftTip draws the crosshair at CursorCenteredYPos,
	-- so the cursor and the crosshair line up and 'cursor' is the default.
	-- A stored 'target' from an older build is migrated to 'cursor' exactly once
	-- (db.anchorMigrated); after that '/cpeq anchor target' is kept as the user's
	-- explicit manual choice.
	anchorWasMigrated = false
	anchorSource = 'saved'
	if db.anchor == nil then
		anchorSource = 'default'
		db.anchor = 'cursor'
	elseif db.anchor ~= 'cursor' and db.anchor ~= 'target' then
		db.anchor = 'cursor'
	end
	if not db.anchorMigrated then
		if db.anchor == 'target' then
			db.anchor = 'cursor'
			anchorWasMigrated = true
			anchorSource = 'migrated'
		end
		db.anchorMigrated = true
	end

	-- ExtraActionButton1 branch: 'auto' | 'on' | 'off'. Stored in OUR db only.
	if db.extra ~= 'on' and db.extra ~= 'off' and db.extra ~= 'auto' then
		db.extra = 'auto'
	end
	-- Binding mode: ALWAYS 'off'. This addon never writes key bindings (see the
	-- BINDING RULE in the header). Any older save that still carries 'bind'/'alt'
	-- or prevPad4 is normalized here so a stale config cannot resurrect writes.
	-- Since 0.11.0 'off' means "no saved binding is ever written"; the key is
	-- borrowed by the secure snippet instead (see db.bindParent).
	db.bindMode = 'off'
	db.bind = false
	db.prevPad4 = nil
	-- 0.11.0 secure-snippet key: which key the button borrows while it is shown.
	-- 'PAD4' (default, Y) | 'ALT-PAD4' | 'off' (snippet disabled, legacy manual
	-- /click CPEQButton setup). OUR db only; never a ConsolePort or saved value.
	local bp = tostring(db.bindParent or ''):upper()
	if bp == 'ALT-PAD4' then db.bindParent = 'ALT-PAD4'
	elseif bp == 'OFF' then db.bindParent = 'off'
	elseif bp == 'PAD4' then db.bindParent = 'PAD4'
	else db.bindParent = 'PAD4' end
	-- Crosshair on/off (merged child addon). Default ON; stored in OUR db only.
	if db.xhair == nil then db.xhair = true end
	-- Crossbar Y-slot icon overlay on/off. Default ON; stored in OUR db only.
	if db.icon == nil then db.icon = true end
	-- Auto candidate list (0.10.0). OUR db only: an array of {kind,id,key,meta}
	-- plus a 1-based integer index. A stale/corrupt save is normalized in place.
	if type(db.candidates) ~= 'table' then db.candidates = {} end
	for i = #db.candidates, 1, -1 do
		local c = db.candidates[i]
		if type(c) ~= 'table'
			or (c.kind ~= 'item' and c.kind ~= 'spell' and c.kind ~= 'action')
			or type(tonumber(c.id)) ~= 'number' then
			table.remove(db.candidates, i)
		end
	end
	if type(db.candidateIndex) ~= 'number' or db.candidateIndex < 1
		or db.candidateIndex > #db.candidates then
		db.candidateIndex = 1
	end
end

-- Build the second-press macro for either mode. Every stamp goes through here
-- so changing db.anchor re-stamps both the spell and the item macro.
local function secondCast(verb, subject)
	local anchor = (db.anchor == 'target') and '@target' or '@cursor'
	return '/stopspelltarget\n' .. verb .. ' [' .. anchor .. '] ' .. subject
end

-- Press-1 body for the current cast mode. 'aim' keeps the historical single
-- line that only starts targeting. 'soft' tries, in order:
--   1. the manual target, but ONLY when it is hostile/alive (harm) -- the line
--      is skipped otherwise, so a friendly manual target is never replaced;
--   2. the soft enemy target;
--   3. the soft interact target;
--   4. a bare cast, which makes the game enter its own targeting mode so the
--      second press still confirms at the crosshair.
-- No /target, /cleartarget, /targetenemy or /startattack is ever emitted here:
-- this addon never changes the player's target.
local function castModeName()
	return (db.castmode == 'aim') and 'aim' or 'soft'
end

local function pressOneBody(verb, subject)
	if castModeName() == 'aim' then
		return verb .. ' ' .. subject
	end
	return table.concat({
		verb .. ' [@target,harm,exists,nodead] ' .. subject,
		verb .. ' [@softenemy,exists,harm,nodead] ' .. subject,
		verb .. ' [@softinteract,exists] ' .. subject,
		verb .. ' ' .. subject,
	}, '\n')
end

-- 0.9.4: no macro prefix at all. The extra action is a protected `action`
-- attribute on this button, never a /click line inside macrotext.
local function pressOneMacro(verb, subject)
	return pressOneBody(verb, subject)
end

-- Resolve a spell given a name or an ID. For an ID we prefer
-- C_Spell.GetSpellName (needed for the [@cursor] macro, which takes a name).
local function resolveSpell(input)
	local s = tostring(input or ''):match('^%s*(.-)%s*$') or ''
	local C_Spell = rawget(_G, 'C_Spell')
	local id = tonumber(s)
	local name
	if id then
		id = math.floor(id)
		if C_Spell and type(C_Spell.GetSpellName) == 'function' then
			name = C_Spell.GetSpellName(id)
		end
		if not name and C_Spell and type(C_Spell.GetSpellInfo) == 'function' then
			local info = C_Spell.GetSpellInfo(id)
			if type(info) == 'table' then
				name = info.name
				id = info.spellID or id
			elseif type(info) == 'string' then
				name = info
			end
		end
		if not name and rawget(_G, 'GetSpellInfo') then
			name = GetSpellInfo(id)
		end
		return id, name
	end

	name = s
	if C_Spell and type(C_Spell.GetSpellInfo) == 'function' then
		local info = C_Spell.GetSpellInfo(s)
		if type(info) == 'table' then
			id = info.spellID
			name = info.name or name
		elseif type(info) == 'string' then
			name = info
		end
	end
	if not id and rawget(_G, 'GetSpellInfo') then
		local resolvedName, _, _, _, _, _, spellID = GetSpellInfo(s)
		if resolvedName then name = resolvedName end
		id = spellID
	end
	return id, name
end

local function stampSpell(id, name)
	button:SetAttribute('macroSpell1', pressOneMacro('/cast', name))
	button:SetAttribute('macroSpell2', secondCast('/cast', name))
end

-- Read-only helpers for self-contained quest-item discovery. Nothing here
-- writes a setting, a binding, a CVar, or another addon's state.
local function readable(v)
	if v == nil then return false end
	local isSecret = rawget(_G, 'issecretvalue')
	local canAccess = rawget(_G, 'canaccessvalue')
	if type(isSecret) == 'function' and isSecret(v) then return false end
	if type(canAccess) == 'function' and not canAccess(v) then return false end
	return true
end

-- Fixed arity for the 0–2 argument client readers.
local function safeCall(fn, a, b)
	if type(fn) ~= 'function' then return nil end
	local ok, r1, r2, r3, r4, r5, r6 = pcall(fn, a, b)
	if not ok then return nil end
	return r1, r2, r3, r4, r5, r6
end

-- ExtraQuestButton is OPTIONAL. Detect whether it is loaded without touching
-- its state. C_AddOns.IsAddOnLoaded is preferred; the legacy global is a
-- fallback for older clients.
local function isAddonLoaded(name)
	local C_AddOns = rawget(_G, 'C_AddOns')
	if C_AddOns and type(C_AddOns.IsAddOnLoaded) == 'function' then
		local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
		if ok then return loaded and true or false end
	end
	local fn = rawget(_G, 'IsAddOnLoaded')
	if type(fn) == 'function' then
		local ok, loaded = pcall(fn, name)
		if ok then return loaded and true or false end
	end
	return false
end

local eqbLoaded = false

-- Quest log size comes only from C_QuestLog; the 9.0.1-removed global
-- GetNumQuestLogEntries is never read.
local function questLogCount()
	local C_QuestLog = rawget(_G, 'C_QuestLog')
	if not C_QuestLog or type(C_QuestLog.GetNumQuestLogEntries) ~= 'function' then
		return nil
	end
	local num = safeCall(C_QuestLog.GetNumQuestLogEntries)
	if type(num) ~= 'number' or num <= 0 then return nil end
	return num
end

-- Quest special item by LOG INDEX through the global function, which is the
-- only form 12.1.x ships. An absent API simply yields no item.
local function questSpecialItem(logIndex)
	return safeCall(rawget(_G, 'GetQuestLogSpecialItemInfo'), logIndex)
end

local function isPositiveInt(v)
	if not readable(v) then return nil end
	local n = tonumber(v)
	if not (n and n > 0 and n < math.huge and n == math.floor(n)) then return nil end
	return math.floor(n)
end

local function questItemLinkId(v)
	if readable(v) and type(v) == 'string' then
		return isPositiveInt(v:match('item:(%d+)'))
	end
end

local function parseQuestItem(first, ...)
	-- Native returns link, texture, charges, ... . Only an item link
	-- or a legacy ID in the first (item) slot identifies the item.
	local id = questItemLinkId(first)
	if id then return id end
	for i = 1, select('#', ...) do
		id = questItemLinkId(select(i, ...))
		if id then return id end
	end
	return isPositiveInt(first)
end

local function itemIdFromQuestInfo(index, questID, questLog)
	if not index then return nil end
	local link, texture, charges, showWhenComplete, r5, r6 = questSpecialItem(index)
	local id = parseQuestItem(link, texture, charges, showWhenComplete, r5, r6)
	-- Unknown completion or visibility is not evidence that the item should disappear.
	if id and questID and readable(showWhenComplete) and showWhenComplete == false
		and type(questLog.IsComplete) == 'function' then
		local ok, complete = pcall(questLog.IsComplete, questID)
		if ok and readable(complete) and complete == true then return nil, id end
	end
	return id
end

-- 표시 여부와 실제 추가 액션 유무는 별개다. 키 양도는 [extrabar]가 맡는다.
local function hasNativeExtraAction()
	local actionBar = rawget(_G, 'C_ActionBar')
	local function readPresence(fn)
		if type(fn) ~= 'function' then return nil end
		local ok, active = pcall(fn)
		if ok and readable(active) and type(active) == 'boolean' then return active end
	end
	local active = readPresence(actionBar and actionBar.HasExtraActionBar)
	if active ~= nil then return active end
	return readPresence(rawget(_G, 'HasExtraActionBar')) == true
end

local function extraActionTexture()
	local f = rawget(_G, 'ExtraActionButton1')
	if not f then return nil end
	if type(f.icon) == 'string' then return f.icon end
	if f.icon and type(f.icon.GetTexture) == 'function' then
		local ok, tex = pcall(f.icon.GetTexture, f.icon)
		if ok and tex then return tex end
	end
	return nil
end

--------------------------------------------------------------------------------
-- AUTO CANDIDATES (0.10.0) -- read-only discovery, OUR CPEQDB only            --
--------------------------------------------------------------------------------
-- Every client call below is a read (wrapped in pcall through safeCall where it
-- can fail). The result is persisted in CPEQDB.candidates / candidateIndex;
-- nothing here writes a ConsolePort setting, a binding, a CVar or another
-- addon's state. Protected button writes stay in the apply*State functions.
local MAX_NONQUEST_CANDIDATES = 8
local candidateActive = false -- session only; manual item/spell/extra take over
local stampCandidate         -- forward: defined right after refreshIcon

-- Borean Tundra: this quest can require the item without a native special link.
local function ownedQuest11617Item(questLog)
	local complete = safeCall(questLog.IsComplete, 11617)
	if not readable(complete) or complete ~= false then return nil end
	local items = rawget(_G, 'C_Item')
	-- Default count excludes bank and charge counts.
	if isPositiveInt(safeCall(items and items.GetItemCount, 34772)) then return 34772 end
end

-- A bag quest marker is independent of a quest association and does not
-- identify a quest. Marker-only rows still need a confirmed use spell.
-- Read only carried bags (including the reagent bag), not bank/account slots.
local bagQuestItems
local lootRefresh = {requested = {}}

-- Cold item data can hide the use spell or icon just after loot. Request it
-- for eligible bag rows; the matching item event takes the normal rescan path.
function lootRefresh.requestBagItemData(items, itemID)
	if not items or type(items.IsItemDataCachedByID) ~= 'function'
		or type(items.RequestLoadItemDataByID) ~= 'function' or lootRefresh.requested[itemID] then return end
	local cached = safeCall(items.IsItemDataCachedByID, itemID)
	if not readable(cached) or cached ~= false then return end
	lootRefresh.requested[itemID] = true
	if not pcall(items.RequestLoadItemDataByID, itemID) then lootRefresh.requested[itemID] = nil end
end

local function scanBagQuestItems(questLog)
	local list, seen, excluded = { carried = {} }, {}, {}
	local container = rawget(_G, 'C_Container')
	if not (container
		and type(container.GetContainerNumSlots) == 'function'
		and type(container.GetContainerItemID) == 'function'
		and type(container.GetContainerItemQuestInfo) == 'function') then return list end
	local lastBag = isPositiveInt(rawget(_G, 'NUM_TOTAL_EQUIPPED_BAG_SLOTS')) or 5
	local active = {}
	for bag = 0, lastBag do
		for slot = 1, isPositiveInt(safeCall(container.GetContainerNumSlots, bag)) or 0 do
			local itemID = isPositiveInt(safeCall(container.GetContainerItemID, bag, slot))
			if itemID then list.carried[itemID] = true end
			local info = itemID and safeCall(container.GetContainerItemQuestInfo, bag, slot)
			-- Blizzard's bag UI treats questID and isQuestItem as independent
			-- markers. A readable active association is stronger than either.
			if readable(info) and type(info) == 'table' then
				local questID = isPositiveInt(info.questID)
				local isActive = info.isActive
				local verified = false
				if questID then
					if active[questID] == nil then
						local onQuest = safeCall(questLog and questLog.IsOnQuest, questID)
						local complete = safeCall(questLog and questLog.IsComplete, questID)
						active[questID] = ((readable(complete) and complete == true)
							or (readable(onQuest) and onQuest == false)) and 'excluded'
							or (readable(onQuest) and onQuest == true)
					end
					if active[questID] == 'excluded' or (readable(isActive) and isActive == false) then
						excluded[itemID] = true
					end
					verified = active[questID] == true and readable(isActive) and isActive == true
				end
				-- Blizzard marks starters with a positive quest ID and isActive=false.
				-- Without an ID, isActive may be false even on quest-marked items.
				if verified or (not questID and readable(info.isQuestItem) and info.isQuestItem == true) then
					local row = seen[itemID]
					if not row then
						row = { itemID = itemID, questID = questID }
						seen[itemID], list[#list + 1] = row, row
					elseif verified then
						-- A macro uses the item ID, not an individual stack.
						if row.questID and row.questID ~= questID then row.ambiguous = true end
						row.questID = row.questID or questID
					end
				end
			end
		end
	end
	list.excluded = excluded
	for itemID in pairs(lootRefresh.requested) do
		if not list.carried[itemID] then lootRefresh.requested[itemID] = nil end
	end
	return list
end

local function addCandidate(list, seen, kind, id, meta)
	local n = isPositiveInt(id)
	if not n then return end
	local key = kind .. ':' .. n
	if seen[key] then return end -- dedupe on kind:id, first source wins
	seen[key] = true
	list[#list + 1] = { kind = kind, id = n, key = key, meta = meta or {} }
end

-- questID -> log index for the global GetQuestLogSpecialItemInfo.
local function questLogIndex(questID, fallback)
	local C_QuestLog = rawget(_G, 'C_QuestLog')
	if not C_QuestLog then return fallback end
	local index
	if type(C_QuestLog.GetLogIndexForQuestID) == 'function' then
		index = safeCall(C_QuestLog.GetLogIndexForQuestID, questID)
	end
	index = isPositiveInt(index)
	if not index and type(C_QuestLog.GetQuestLogIndexForQuestID) == 'function' then
		index = safeCall(C_QuestLog.GetQuestLogIndexForQuestID, questID)
	end
	return isPositiveInt(index) or fallback
end

-- 0.11.1 world quest watch count. ExtraQuestButton reads the same pair
-- (C_QuestLog.GetNumWorldQuestWatches / GetQuestIDForWorldQuestWatchIndex,
-- ExtraQuestButton/utils.lua:207-208). A client that ships neither API simply
-- yields nil here and the source is skipped; nothing else in this file changes.
local function worldWatchCount()
	local C_QuestLog = rawget(_G, 'C_QuestLog')
	if not C_QuestLog or type(C_QuestLog.GetNumWorldQuestWatches) ~= 'function' then
		return nil
	end
	local num = isPositiveInt(safeCall(C_QuestLog.GetNumWorldQuestWatches))
	return num or 0
end

local function indexedCandidate()
	if type(db.candidates) ~= 'table' then return nil end
	return db.candidates[isPositiveInt(db.candidateIndex) or 1]
end

-- Exact-map objective POIs are positive evidence only; a missing row says
-- nothing about locality. The Retail distance API reports distance squared
-- and a separate onContinent flag, not a usable distance in every case.
local function localQuestIDs(questLog)
	local map = rawget(_G, 'C_Map')
	local ids = {}
	if not (map and type(map.GetBestMapForUnit) == 'function'
		and questLog and type(questLog.GetQuestsOnMap) == 'function') then return ids end
	local ok, mapID = pcall(map.GetBestMapForUnit, 'player')
	if not (ok and readable(mapID) and type(mapID) == 'number'
		and mapID > 0 and mapID < math.huge and mapID == math.floor(mapID)) then return ids end
	local gotRows, rows = pcall(questLog.GetQuestsOnMap, mapID)
	if not (gotRows and readable(rows) and type(rows) == 'table') then return ids end
	for _, row in ipairs(rows) do
		if readable(row) and type(row) == 'table' and readable(row.mapID) and row.mapID == mapID
			and readable(row.isQuestStart) and row.isQuestStart == false and readable(row.questID)
			and type(row.questID) == 'number' and row.questID > 0 and row.questID < math.huge
			and row.questID == math.floor(row.questID) then
			ids[row.questID] = true
		end
	end
	return ids
end

local function questDistanceSq(questLog, questID)
	if not questID or type(questLog.GetDistanceSqToQuest) ~= 'function' then return nil end
	local ok, distance, onContinent = pcall(questLog.GetDistanceSqToQuest, questID)
	if ok and readable(onContinent) and onContinent == false then return nil, true end
	if ok and readable(onContinent) and onContinent == true and readable(distance)
		and type(distance) == 'number' and distance >= 0 and distance < math.huge then
		return distance
	end
end

-- Proximity ranks eligible items; it does not decide eligibility.
local NEARBY_QUEST_DISTANCE_SQ = 1000 * 1000
local function rankBefore(a, b)
	if a.autoEligible ~= b.autoEligible then return a.autoEligible end
	if a.localPOI ~= b.localPOI then return a.localPOI end
	if a.nearby ~= b.nearby then return a.nearby end
	if a.distance ~= b.distance then return (a.distance or math.huge) < (b.distance or math.huge) end
	if a.markerOnly ~= b.markerOnly then return not a.markerOnly end
	return a.order < b.order
end

-- Visual-only proof from this scan, never a saved candidate or map/range guess.
lootRefresh.questArea = {}
local function collectCandidates()
	local previous = candidateActive and indexedCandidate()
	local previousKey = previous and (previous.kind .. ':' .. previous.id)
	local list, seen = {}, {}
	local C_QuestLog = rawget(_G, 'C_QuestLog')
	local ranks, distances, excluded, byItem = {}, {}, {}, {}
	local localIDs
	local function questItem(index, questID)
		local itemID, hiddenID = itemIdFromQuestInfo(index, questID, C_QuestLog)
		if hiddenID then excluded[hiddenID] = true end
		return itemID
	end
	local function addQuestItem(itemID, questID, source, ownedQuestItem)
		if not itemID then return end
		local markerOnly = source == 'bag' and not questID
		-- A native special item or the explicit quest fallback is already use
		-- evidence. Carried bag items additionally need a confirmed use spell.
		-- Current usability (e.g. target or range) is not eligibility evidence.
		local hasUseSpell = true
		if source == 'bag' then
			local items = rawget(_G, 'C_Item')
			lootRefresh.requestBagItemData(items, itemID)
			local getSpell = items and items.GetItemSpell or rawget(_G, 'GetItemSpell')
			if type(getSpell) == 'function' then
				local ok, _, spellID = pcall(getSpell, itemID)
				hasUseSpell = ok and isPositiveInt(spellID) ~= nil
			else
				hasUseSpell = false
			end
			if markerOnly and not hasUseSpell then return end
		end
		local onQuest = questID and safeCall(C_QuestLog.IsOnQuest, questID)
		local complete = questID and safeCall(C_QuestLog.IsComplete, questID)
		local active = questID ~= nil and (readable(onQuest) and onQuest == true
			or ((source == 'questlog' or ownedQuestItem ~= nil)
				and not (readable(onQuest) and onQuest == false)))
		local completed = readable(complete) and complete == true
		-- Only a positively active, incomplete quest can supply area proof.
		-- Competing associations fail closed, regardless of the winning rank.
		if questID then
			local previousQuest = byItem[itemID]
			if previousQuest ~= nil and previousQuest ~= questID then
				byItem[itemID] = false
			elseif readable(onQuest) and onQuest == true and readable(complete) and complete == false then
				byItem[itemID] = questID
			else
				byItem[itemID] = false
			end
		end
		if completed or (readable(onQuest) and onQuest == false) then excluded[itemID] = true end
		localIDs = localIDs or localQuestIDs(C_QuestLog)
		if questID and distances[questID] == nil then
			local distance, offContinent = questDistanceSq(C_QuestLog, questID)
			distances[questID] = { distance = distance, offContinent = offContinent }
		end
		local key = 'item:' .. itemID
		local prior = ranks[key]
		local location = distances[questID]
		local distance = location and location.distance
		local offContinent = location and location.offContinent
		local rank = { localPOI = not offContinent and localIDs[questID] == true, distance = distance,
			nearby = distance ~= nil and distance <= NEARBY_QUEST_DISTANCE_SQ,
			markerOnly = markerOnly,
			order = prior and prior.order or #list + 1 }
		rank.autoEligible = (active or markerOnly) and not completed and hasUseSpell
		local reason = markerOnly and 'unknown-locality-fallback' or not questID and 'no-quest-id'
			or not active and 'quest-not-active' or completed and 'quest-complete'
			or not hasUseSpell and 'no-use-spell'
			or rank.localPOI and 'local-poi' or rank.nearby and 'nearby'
			or distance and 'distant-fallback' or offContinent and 'off-continent-fallback'
			or 'unknown-locality-fallback'
		local meta = { questID = questID, source = source, autoEligible = rank.autoEligible, autoReason = reason }
		if not prior then
			addCandidate(list, seen, 'item', itemID, meta)
			ranks[key] = rank
		elseif rankBefore(rank, prior) then
			list[prior.order].meta = meta
			ranks[key] = rank
		end
	end

	-- 1. Full quest log: count from C_QuestLog, item from the GLOBAL
	-- GetQuestLogSpecialItemInfo(logIndex). GetInfo may hand back questLogIndex.
	if C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == 'function' then
		local num = questLogCount()
		if num then
			for i = 1, num do
				local info = safeCall(C_QuestLog.GetInfo, i)
				if not readable(info) or type(info) ~= 'table' then info = nil end
				local questID = info and isPositiveInt(info.questID)
				if not questID and type(C_QuestLog.GetQuestIDForLogIndex) == 'function' then
					questID = isPositiveInt(safeCall(C_QuestLog.GetQuestIDForLogIndex, i))
				end
				if not questID and type(C_QuestLog.GetQuestIDForQuestLogIndex) == 'function' then
					questID = isPositiveInt(safeCall(C_QuestLog.GetQuestIDForQuestLogIndex, i))
				end
				-- GetInfo.questLogIndex wins outright.
				local index = info and isPositiveInt(info.questLogIndex)
				if questID and not index then index = questLogIndex(questID, i) end
				local itemID = questItem(index or i, questID)
				local ownedQuestItem
				if questID == 11617 and (not itemID or itemID == 34772) then
					ownedQuestItem = ownedQuest11617Item(C_QuestLog)
				end
				-- Ownership and quest state are enough for this item; do not
				-- require it to be usable before the player has a valid target.
				addQuestItem(itemID or ownedQuestItem, questID,
					itemID and 'questlog' or 'questfallback', ownedQuestItem)
			end
		end
	end

	-- 2. Watched quests: watch index -> questID -> log index -> item.
	if C_QuestLog and type(C_QuestLog.GetNumQuestWatches) == 'function'
		and type(C_QuestLog.GetQuestIDForQuestWatchIndex) == 'function' then
		local num = isPositiveInt(safeCall(C_QuestLog.GetNumQuestWatches))
		if num then
			for i = 1, num do
				local questID = isPositiveInt(safeCall(C_QuestLog.GetQuestIDForQuestWatchIndex, i))
				if questID then
					local itemID = questItem(questLogIndex(questID, nil), questID)
					addQuestItem(itemID, questID, 'watch')
				end
			end
		end
	end

	-- 2b. World quest watches (ExtraQuestButton reads these too): watch index
	-- -> questID -> log index -> item. Same item path and the same
	-- addCandidate(kind:id) dedupe as the regular watch list above, so a quest
	-- seen in the log or in a watch is never added twice.
	if C_QuestLog and type(C_QuestLog.GetNumWorldQuestWatches) == 'function'
		and type(C_QuestLog.GetQuestIDForWorldQuestWatchIndex) == 'function' then
		local num = isPositiveInt(safeCall(C_QuestLog.GetNumWorldQuestWatches))
		if num then
			for i = 1, num do
				local questID = isPositiveInt(safeCall(C_QuestLog.GetQuestIDForWorldQuestWatchIndex, i))
				if questID then
					local itemID = questItem(questLogIndex(questID, nil), questID)
					addQuestItem(itemID, questID, 'worldwatch')
				end
			end
		end
	end

	bagQuestItems = bagQuestItems or scanBagQuestItems(C_QuestLog)
	for _, row in ipairs(bagQuestItems) do
		if row.ambiguous then byItem[row.itemID] = false end
		if not row.ambiguous and (row.questID or not (excluded[row.itemID] or bagQuestItems.excluded[row.itemID])) then
			addQuestItem(row.itemID, row.questID, 'bag')
		end
	end

	table.sort(list, function(a, b) return rankBefore(ranks[a.key], ranks[b.key]) end)

	-- 3. Zone abilities NOT already present as action-bar buttons.
	local questCount = #list
	local C_ZoneAbility = rawget(_G, 'C_ZoneAbility')
	if C_ZoneAbility and type(C_ZoneAbility.GetActiveAbilities) == 'function' then
		local abilities = safeCall(C_ZoneAbility.GetActiveAbilities)
		if type(abilities) == 'table' then
			for _, ability in ipairs(abilities) do
				if #list - questCount >= MAX_NONQUEST_CANDIDATES then break end
				if type(ability) == 'table' then
					local spellID = isPositiveInt(ability.spellID or ability.id)
					if spellID then
						local onBar = false
						local C_ActionBar = rawget(_G, 'C_ActionBar')
						if C_ActionBar and type(C_ActionBar.FindSpellActionButtons) == 'function' then
							local buttons = safeCall(C_ActionBar.FindSpellActionButtons, spellID)
							if type(buttons) == 'table' and #buttons > 0 then onBar = true end
						end
						if not onBar then
							addCandidate(list, seen, 'spell', spellID, { source = 'zone' })
						end
					end
				end
			end
		end
	end

	-- 4. Native extra action, following the db.extra policy ('off' = no action).
	if #list - questCount < MAX_NONQUEST_CANDIDATES
		and (db.extra == 'on' or (db.extra == 'auto' and hasNativeExtraAction())) then
		addCandidate(list, seen, 'action', resolveExtraActionId(), { source = 'extra' })
	end

	lootRefresh.questArea.byItem = byItem
	db.candidates = list
	db.candidateIndex = 1
	for i, c in ipairs(list) do
		if c.key == previousKey then
			db.candidateIndex = i
			return list
		end
	end
	candidateActive = false -- the explicit key disappeared; resume AUTO, do not pin a replacement
	return list
end

local function selectedCandidate()
	return candidateActive and indexedCandidate() or nil
end

local function candidateLabel(c)
	if not c then return 'none' end
	local extra
	if c.kind == 'item' and c.meta and c.meta.questID then
		extra = 'quest=' .. c.meta.questID
	elseif c.kind == 'spell' and c.meta and c.meta.source == 'zone' then
		extra = 'zone'
	elseif c.kind == 'action' then
		extra = 'extra'
	end
	return c.key .. (extra and ('(' .. extra .. ')') or '')
end

-- 0.11.0 -- ITEM / SPELL ATTRIBUTES (pattern borrowed from ExtraQuestButton,
-- ExtraQuestButton/addon.lua:234-246 UpdateAttributes).
--
-- The secure `item` and `spell` attributes are kept in step with the action
-- state OUT OF COMBAT only:
--   * quest item -> SetAttribute('item', 'item:' .. itemID)
--   * no item, an assigned spell -> spell=<spellID>
--   * neither -> both nil (the state driver / useAction branch takes over)
-- They are read by the ATTRIBUTE_HANDLER snippet above (that is what shows the
-- button and registers the key) and they are set DIRECTLY -- no macro '/click'
-- chaining is ever needed or emitted (macro /click is blocked since 11.0.2).
--
-- The non-nil value is always written FIRST, so the button never sees a
-- transient 'nothing to run' state and flickers to hidden between the two
-- writes.
local function setTargetAttributes(itemValue, spellValue)
	if not button then return end
	if itemValue ~= nil then
		button:SetAttribute('item', itemValue)
		button:SetAttribute('spell', spellValue)
	elseif spellValue ~= nil then
		button:SetAttribute('spell', spellValue)
		button:SetAttribute('item', nil)
	else
		button:SetAttribute('item', nil)
		button:SetAttribute('spell', nil)
	end
end

-- Factor the protected action state: the legacy fallback and a selected
-- 'action' candidate use the exact same type=action path. OUT OF COMBAT only;
-- PRE still counts debugClicks and never overwrites these attributes.
local function applyActionState(id)
	actionId = isPositiveInt(id) or DEFAULT_ACTION_ID
	button:SetAttribute('mode', db.mode or 'item')
	useAction = true
	button:SetAttribute('useAction', true)
	button:SetAttribute('type', 'action')
	button:SetAttribute('action', actionId)
	-- No macro may remain that PRE could switch back to.
	button:SetAttribute('macrotext', nil)
	button:SetAttribute('macroItem1', nil)
	button:SetAttribute('macroItem2', nil)
	button:SetAttribute('macroItemSecondary', nil)
	button:SetAttribute('macroSpell1', nil)
	button:SetAttribute('macroSpell2', nil)
	button:SetAttribute('hasSecondary', false)
	-- No item/spell target: useAction (set above) is what the snippet reads.
	setTargetAttributes(nil, nil)
	fallback = 'extra-action(' .. actionId .. ')'
end

-- A selected spell/item candidate gets its own plain /cast or /use macros (no
-- /click chaining). The button's protected 'mode' attribute selects PRE's macro
-- family; db.mode is NEVER written by cycling or by this function.
local function applyCastState(kind, id, name)
	useAction = false
	button:SetAttribute('useAction', false)
	button:SetAttribute('mode', kind)
	button:SetAttribute('type', 'macro')
	button:SetAttribute('action', nil)
	button:SetAttribute('macrotext', nil)
	button:SetAttribute('macroItemSecondary', nil)
	button:SetAttribute('hasSecondary', false)
	if kind == 'spell' then
		button:SetAttribute('macroSpell1', pressOneMacro('/cast', name))
		button:SetAttribute('macroSpell2', secondCast('/cast', name))
		button:SetAttribute('macroItem1', nil)
		button:SetAttribute('macroItem2', nil)
		-- Direct secure attribute, no '/click' chain: spell=<spellID>.
		setTargetAttributes(nil, tonumber(id) or id)
		fallback = 'spell'
	else
		local subject = 'item:' .. id
		button:SetAttribute('macroItem1', pressOneMacro('/use', subject))
		button:SetAttribute('macroItem2', secondCast('/use', subject))
		button:SetAttribute('macroSpell1', nil)
		button:SetAttribute('macroSpell2', nil)
		-- Direct secure attribute, no '/click' chain: item='item:'..itemID.
		setTargetAttributes('item:' .. id, nil)
		fallback = 'item'
	end
end

-- OUT OF COMBAT only (all writes here are protected). Choose the secure state:
--   * action fallback: type='action', action=<id> -- CPEQButton itself runs the
--     extra action (no /click macro chaining, blocked since 11.0.2).
--   * macro state: type='macro' with the item/spell step macros; PRE stamps
--     macrotext. PRE never overwrites the action state.
-- db.extra: 'on' always action; 'off' never action; 'auto' action when the
-- native extra action is present, otherwise the item/spell macro or no payload.
-- Never writes a setting or another addon's state.
local appliedCandidate
function lootRefresh.questArea.stamp(itemID, meta)
	local questID = itemID and lootRefresh.questArea.byItem and lootRefresh.questArea.byItem[itemID]
	lootRefresh.questArea.applied = questID and meta and meta.questID == questID
		and {id = itemID, questID = questID} or nil
end
local function applyFallbackState()
	if not button then return end
	if inCombat() then pending = true; return end
	appliedCandidate = nil
	lootRefresh.questArea.applied = nil
	actionId = resolveExtraActionId()
	local hasItem = currentItem ~= nil
	local hasSpell = (db.mode == 'spell' and db.spell ~= nil
		and db.spell.name ~= nil)
	local wantAction
	if db.extra == 'off' then
		wantAction = false
	elseif db.extra == 'on' then
		wantAction = true
	else
		wantAction = hasNativeExtraAction()
	end
	if wantAction then
		-- Same protected type=action path a selected 'action' candidate uses.
		applyActionState(actionId)
		return
	end
	button:SetAttribute('mode', db.mode or 'item')
	useAction = false
	button:SetAttribute('useAction', false)
	button:SetAttribute('type', 'macro')
	button:SetAttribute('action', nil)
	button:SetAttribute('macroSpell1', nil)
	button:SetAttribute('macroSpell2', nil)
	button:SetAttribute('macroItemSecondary', nil)
	button:SetAttribute('hasSecondary', false)
	if hasItem then
		button:SetAttribute('macroItem1', pressOneBody('/use', currentItem))
		button:SetAttribute('macroItem2', secondCast('/use', currentItem))
	else
		button:SetAttribute('macroItem1', nil)
		button:SetAttribute('macroItem2', nil)
	end
	-- 0.11.0: mirror the same targets as direct secure attributes so the
	-- ATTRIBUTE_HANDLER snippet knows the button has something to run.
	setTargetAttributes(hasItem and currentItem or nil,
		hasSpell and db.spell.id or nil)
	if hasSpell then
		fallback = 'spell'
	elseif hasItem then
		fallback = 'item'
	else
		button:SetAttribute('macrotext', nil)
		fallback = 'none'
	end
end

local function bestAutoItem()
	local best = db.candidates[1]
	if best and best.kind == 'item' and best.meta.autoEligible then return best end
end

-- AUTO borrows Y for the highest-ranked eligible quest item.
-- ExtraQuestButton's item attribute does not prove association.
local function refreshItemMacro()
	if not button then return end
	if inCombat() then pending = true; return end
	if candidateActive then
		local c = selectedCandidate()
		if c then stampCandidate(c); return end
	end
	if isAddonLoaded('ExtraQuestButton') then eqbLoaded = true end

	local best = bestAutoItem()
	local resolved, source = best and best.key, best and best.meta.source
	if resolved ~= currentItem and db.mode == 'item' then button:SetAttribute('step', 1) end
	currentItem = resolved
	currentSource = resolved and source or 'fallback'
	applyFallbackState()
	if fallback == 'item' and db.mode == 'item' and best then lootRefresh.questArea.stamp(best.id, best.meta) end
end

--------------------------------------------------------------------------------
-- CROSSBAR Y-SLOT ICON OVERLAY                                                 --
--------------------------------------------------------------------------------
-- Shows what the Y (PAD4) press will actually run, anchored to the frame that
-- owns that action. Retail ConsolePort_Bar's visible PAD4 Group (Crossbar)
-- or unmodified Cluster button takes precedence over the sources below.
-- The overlay only anchors to frames that actually exist:
--   1. consoleport -- Legacy Camelot (Forever). Controller/GamepadActions.lua
--      opens with the Camelot-only guard (CPAPI's IsCamelotVersion early
--      return), and
--      Model/Game/Actionbar.lua fills Gamepad = { Format =
--      'CLICK ConsolePortGamepadBar%dSlot%d:LeftButton', Widget =
--      'ConsolePortGamepadBar%dSlot%d' } only on Camelot -- Retail 12.1.x
--      never creates those widgets. Read through the public
--      ConsolePort:GetCurrentBindings(), read-only.
--   2. pad4 -- Retail: GetBindingKey(bindParent/PAD4) -> GetBindingAction(key)
--      -> the frame that command targets ('CLICK <frame>:<button>', or the
--      Actionbar.lua:39-53 Action -> Widget name mapping).
--   3. extra -- Retail: ExtraActionButton1 (Actionbar.lua:39 maps
--      CPAPI.ExtraActionButtonID to it): the native extra action we mirror.
--   4. scan -- Retail: GetActionInfo slot scan for the extra action id; the
--      slot index is turned into a widget name only for the bar ranges whose
--      layout we can name positively, otherwise the scan gives up.
-- If no source resolves we draw nothing and report iconSlot=missing -- no
-- guessed frame name is ever used. The 0.11.1 hardcoded
-- ConsolePortGamepadBar*Slot* fallback list is gone with this: those frames do
-- not exist on Retail, so the fallback only ever reported a name the overlay
-- could not anchor to.
--
-- TOOLTIP EXCEPTION: the earlier "never create a GameTooltip" rule was about
-- SoftTip OWNERSHIP (ConsolePort already owns the soft-target tooltip). Here we
-- deliberately use BLIZZARD'S EXISTING GLOBAL GameTooltip for this overlay --
-- we never create a tooltip frame and only show/hide the shared one on hover.
-- This is intended and does not duplicate the SoftTip tooltip.
local iconOverlay, iconTexture, iconKeyText
local iconSlotName, iconSlotSource, iconSource, iconTextureID
local iconAnchor, iconAnchorTicker
local iconSlot, iconHideReason
local iconPayloadID
local iconCooldown, iconCooldownActionID
local cooldownKind, cooldownID, cooldownStart, cooldownDuration, cooldownRate

-- Forward: the binding readers are defined with the binding helpers below
-- (0.11.2 uses them for the Retail slot source).
local readBindingAction

-- Actionbar.lua Action -> Widget, in the retail bar names (39-53). Each entry
-- is { action pattern, widget format }; the capture is the button number.
local RETAIL_ACTION_WIDGETS = {
	{ '^EXTRAACTIONBUTTON(%d+)$',      'ExtraActionButton%d' },
	{ '^OVERRIDEACTIONBAR(%d+)$',      'OverrideActionBarButton%d' },
	{ '^ACTIONBUTTON(%d+)$',           'ActionButton%d' },
	{ '^MULTIACTIONBAR1BUTTON(%d+)$',  'MultiBarBottomLeftButton%d' },
	{ '^MULTIACTIONBAR2BUTTON(%d+)$',  'MultiBarBottomRightButton%d' },
	{ '^MULTIACTIONBAR3BUTTON(%d+)$',  'MultiBarRightButton%d' },
	{ '^MULTIACTIONBAR4BUTTON(%d+)$',  'MultiBarLeftButton%d' },
	{ '^MULTIACTIONBAR5BUTTON(%d+)$',  'MultiBar5Button%d' },
	{ '^MULTIACTIONBAR6BUTTON(%d+)$',  'MultiBar6Button%d' },
	{ '^MULTIACTIONBAR7BUTTON(%d+)$',  'MultiBar7Button%d' },
}

-- Retail action slot -> widget, using Blizzard's fixed slot layout (1-12 is
-- the main bar, then eight slots per extra bar). Only these ranges are named:
-- any other slot returns nil instead of a guess, and the caller still requires
-- the frame to exist.
local RETAIL_SLOT_BARS = {
	{ 13, 24, 'MultiBarBottomLeftButton' },
	{ 25, 36, 'MultiBarBottomRightButton' },
	{ 37, 48, 'MultiBarRightButton' },
	{ 49, 60, 'MultiBarLeftButton' },
	{ 61, 72, 'MultiBar5Button' },
	{ 73, 84, 'MultiBar6Button' },
	{ 85, 96, 'MultiBar7Button' },
}

local function widgetForSlot(slot)
	slot = tonumber(slot)
	if not slot then return nil end
	if slot >= 1 and slot <= 12 then
		return ('ActionButton%d'):format(slot)
	end
	for _, bar in ipairs(RETAIL_SLOT_BARS) do
		if slot >= bar[1] and slot <= bar[2] then
			return ('%s%d'):format(bar[3], slot - bar[1] + 1)
		end
	end
	return nil
end

-- Turn the command GetBindingAction returns into a real frame name.
local function widgetForAction(action)
	if type(action) ~= 'string' or action == '' or action == 'NONE' then
		return nil
	end
	local click = action:match('^CLICK%s+([%w_]+):')
	if click then return click end
	for _, map in ipairs(RETAIL_ACTION_WIDGETS) do
		local n = action:match(map[1])
		if n then return (map[2]):format(n) end
	end
	return nil
end

local function slotNameFromConsolePort()
	local cp = rawget(_G, 'ConsolePort')
	if not cp then return nil end
	local getter = cp.GetCurrentBindings or cp.GetBindings
	if type(getter) ~= 'function' then return nil end
	local ok, bindings = pcall(getter, cp)
	if not ok or type(bindings) ~= 'table' then return nil end
	local set = bindings['PAD4']
	if type(set) ~= 'table' then return nil end
	for _, binding in pairs(set) do
		if type(binding) == 'string' then
			local bar, index = binding:match('ConsolePortGamepadBar(%d+)Slot(%d+)')
			if bar and index then
				return ('ConsolePortGamepadBar%sSlot%s'):format(bar, index)
			end
		end
	end
	return nil
end

-- ConsolePort_Bar 3.3.20: Group.lua uses ConsolePortGroup<group>_<key>;
-- Cluster.lua uses CPB_<key>_<modifier>, with the empty suffix stripped.
-- Released layout widgets remain in _G, so check ancestor visibility too.
local RETAIL_CROSSBAR_Y, RETAIL_CLUSTER_Y = 'ConsolePortGroupCrossbar_PAD4', 'CPB_PAD4'

local function isRetailConsolePortY(name)
	return name == RETAIL_CROSSBAR_Y or name == RETAIL_CLUSTER_Y
end

local function slotFromRetailConsolePort()
	if db.bindParent == 'ALT-PAD4' then return nil end
	local slot = rawget(_G, RETAIL_CROSSBAR_Y)
	if slot and slot:IsVisible() then return RETAIL_CROSSBAR_Y, slot end
	slot = rawget(_G, RETAIL_CLUSTER_Y)
	if slot and slot:IsVisible() then return RETAIL_CLUSTER_Y, slot end
end

-- Retail source 2: the key the player presses -> the command it runs -> frame.
-- Our own button and the overlay itself are never anchors for themselves.
local function slotFromPad4()
	local actions = {}
	local parent = (db.bindParent and db.bindParent ~= 'off')
		and db.bindParent or 'PAD4'
	local getter = rawget(_G, 'GetBindingKey')
	if type(getter) == 'function' then
		local ok, key = pcall(getter, parent)
		if ok and type(key) == 'string' then
			local a = readBindingAction(key)
			if a then actions[#actions + 1] = a end
		end
	end
	local direct = readBindingAction(parent)
	if direct then actions[#actions + 1] = direct end
	for _, action in ipairs(actions) do
		local name = widgetForAction(action)
		if name and name ~= BUTTON_NAME and name ~= 'CPEQIconOverlay' then
			local slot = rawget(_G, name)
			if slot and (not isRetailConsolePortY(name) or slot:IsVisible()) then
				return name, slot
			end
		end
	end
	return nil
end

-- Retail source 4: find the extra action on a real bar slot (the player may
-- have dragged it off ExtraActionButton1) and map the slot to its widget.
local function slotFromActionScan()
	local get = rawget(_G, 'GetActionInfo')
	if type(get) ~= 'function' then
		local cab = rawget(_G, 'C_ActionBar')
		get = cab and cab.GetActionInfo or nil
		if type(get) ~= 'function' then return nil end
	end
	local want = resolveExtraActionId()
	for slot = 1, 180 do
		local ok, atype, id = pcall(get, slot)
		if ok and atype == 'action' and tonumber(id) == want then
			local name = widgetForSlot(slot)
			if name and name ~= BUTTON_NAME and rawget(_G, name) then
				return name, rawget(_G, name)
			end
		end
	end
	return nil
end

-- Returns frame name, frame, source tag (the tag is printed as slotSource=).
local function findIconSlot()
	local retail, widget = slotFromRetailConsolePort()
	if retail then return retail, widget, 'consoleport' end
	local name = slotNameFromConsolePort()
	if name and rawget(_G, name) then
		return name, rawget(_G, name), 'consoleport'
	end
	local n, f = slotFromPad4()
	if n then return n, f, 'pad4' end
	local extra = rawget(_G, 'ExtraActionButton1')
	if extra then return 'ExtraActionButton1', extra, 'extra' end
	local n2, f2 = slotFromActionScan()
	if n2 then return n2, f2, 'scan' end
	return nil, nil, nil
end
local function hideIconTooltip(owner)
	local tip = rawget(_G, 'GameTooltip')
	if not owner or not tip then return end
	pcall(function()
		if tip.IsForbidden and tip:IsForbidden() then return end
		if tip:IsOwned(owner) then tip:Hide() end
	end)
end

local function staleAfterNativeHandoff()
	-- The secure driver can release PAD4 before the deferred overlay refresh.
	return appliedBindingKey == 'PAD4' and button:GetAttribute('state-visible') == 'hide'
		and hasNativeExtraAction()
		and (iconSource ~= 'extra' or resolveExtraActionId() ~= iconPayloadID)
end

local function showIconTooltip(owner)
	local tip = rawget(_G, 'GameTooltip')
	if not owner or not owner:IsShown() or not tip then return end
	local setter, id = nil, iconPayloadID
	if staleAfterNativeHandoff() then
		hideIconTooltip(owner)
		return
	end
	if iconSource == 'item' then
		setter = tip.SetItemByID
	elseif iconSource == 'spell' then
		setter = tip.SetSpellByID
	elseif iconSource == 'extra' then
		setter = tip.SetAction
	end
	local fallback = iconSource == 'extra' and type(tip.SetText) == 'function'
	if type(setter) ~= 'function' and not fallback then return end
	local ok, shown = pcall(function()
		if tip.IsForbidden and tip:IsForbidden() then return false end
		tip:SetOwner(owner, 'ANCHOR_RIGHT')
		local populated, result
		if type(setter) == 'function' then
			populated, result = pcall(setter, tip, id)
		end
		if not populated or result == false then
			if not fallback or tip:SetText('Extra Action') == false then return false end
		end
		tip:Show()
		return true
	end)
	if not ok or not shown then hideIconTooltip(owner) end
end

local function itemTexture(item)
	local id = tonumber(tostring(item or ''):match('(%d+)'))
	if not id then return nil end
	local fn = rawget(_G, 'GetItemIcon') or rawget(_G, 'GetItemIconByID')
	if type(fn) == 'function' then
		local ok, tex = pcall(fn, id)
		if ok and tex then return tex end
	end
	local C_Item = rawget(_G, 'C_Item')
	if C_Item and type(C_Item.GetItemIconByID) == 'function' then
		local ok, tex = pcall(C_Item.GetItemIconByID, id)
		if ok and tex then return tex end
	end
	return nil
end

local function spellTexture(id)
	if type(id) ~= 'number' then return nil end
	local C_Spell = rawget(_G, 'C_Spell')
	if C_Spell and type(C_Spell.GetSpellTexture) == 'function' then
		local ok, tex = pcall(C_Spell.GetSpellTexture, id)
		if ok and tex then return tex end
	end
	local fn = rawget(_G, 'GetSpellTexture')
	if type(fn) == 'function' then
		local ok, tex = pcall(fn, id)
		if ok and tex then return tex end
	end
	return nil
end

-- Retail 12.1.5: ItemDocumentation returns a tuple (as used by
-- ExtraQuestButton). SpellDocumentation and ActionBarFrameDocumentation
-- return SpellCooldownInfo; the table or any timing field may be restricted.
local function readIconCooldown(kind, id)
	local function known(v)
		local isSecret, canAccess = _G.issecretvalue, _G.canaccessvalue
		return not (isSecret and isSecret(v)) and (not canAccess or canAccess(v))
	end
	local function positive(v)
		return known(v) and type(v) == 'number' and v > 0 and v < math.huge
	end
	local start, duration, rate, enabled
	if kind == 'item' then
		if not C_Item or not C_Item.GetItemCooldown then return end
		start, duration, enabled = C_Item.GetItemCooldown(id)
		rate = 1
	else
		local api, getter
		if kind == 'spell' then
			api, getter = C_Spell, 'GetSpellCooldown'
		else
			-- The native widget can change before our overlay is restamped.
			local texture = extraActionTexture()
			if not known(texture) or not known(iconTextureID) or texture ~= iconTextureID
				or resolveExtraActionId() ~= id then return end
			api, getter = C_ActionBar, 'GetActionCooldown'
		end
		if not api or not api[getter] then return end
		local info = api[getter](id)
		if not known(info) or type(info) ~= 'table' then return end
		local active = info.isActive
		if not known(active) or active ~= true then return end
		start, duration, rate, enabled = info.startTime, info.duration, info.modRate, info.isEnabled
	end
	if known(enabled) and enabled == true and positive(start) and positive(duration) and positive(rate) then
		return start, duration, rate
	end
end

local function clearIconCooldown()
	if iconCooldown and cooldownKind then
		iconCooldown:Clear()
		iconCooldown:Hide()
	end
	cooldownKind, cooldownID, cooldownStart, cooldownDuration, cooldownRate = nil, nil, nil, nil, nil
end

local function refreshIconCooldown()
	if not iconCooldown then return end
	if not db.icon or not iconTexture or not iconOverlay:IsVisible() then clearIconCooldown(); return end
	local kind, id = iconSource, iconPayloadID
	if kind == 'extra' then id = iconCooldownActionID end
	if not id then clearIconCooldown(); return end
	if kind ~= cooldownKind or id ~= cooldownID then clearIconCooldown() end
	local ok, start, duration, rate = pcall(readIconCooldown, kind, id)
	if not ok or not start then clearIconCooldown(); return end
	if start == cooldownStart and duration == cooldownDuration and rate == cooldownRate then return end
	iconCooldown:SetCooldown(start, duration, rate)
	cooldownKind, cooldownID, cooldownStart, cooldownDuration, cooldownRate = kind, id, start, duration, rate
	iconCooldown:Show()
end

local function ensureIconOverlay()
	if not db.icon then
		iconHideReason = 'disabled'
		if iconOverlay then iconOverlay:Hide() end
		return false
	end
	local name, slot, source = findIconSlot()
	iconSlotName, iconSlotSource, iconSlot = name, source, slot
	if not slot then
		iconHideReason = 'no-slot'
		if iconOverlay then iconOverlay:Hide() end
		return false
	end
	if not iconOverlay then
		if not CreateFrame then iconHideReason = 'no-overlay'; return false end
		iconOverlay = CreateFrame('Frame', 'CPEQIconOverlay', UIParent)
		iconOverlay:SetSize(32, 32)
		if iconOverlay.SetFrameStrata then iconOverlay:SetFrameStrata('MEDIUM') end
		-- Mouse hover (including ConsolePort's free cursor) must not steal clicks.
		if iconOverlay.SetMouseMotionEnabled and iconOverlay.SetMouseClickEnabled then
			iconOverlay:SetMouseMotionEnabled(true)
			iconOverlay:SetMouseClickEnabled(false)
		elseif iconOverlay.EnableMouse then
			iconOverlay:EnableMouse(true)
		end
		if iconOverlay.CreateTexture then
			iconTexture = iconOverlay:CreateTexture(nil, 'ARTWORK')
			iconTexture:SetAllPoints(iconOverlay)
		end
		if iconOverlay.CreateFontString then
			iconKeyText = iconOverlay:CreateFontString(nil, 'OVERLAY')
			if iconKeyText then
				iconKeyText:SetPoint('BOTTOMRIGHT', iconOverlay, 'BOTTOMRIGHT', 2, -2)
				iconKeyText:SetText('Y')
			end
		end
		iconOverlay:SetScript('OnEnter', showIconTooltip)
		iconOverlay:SetScript('OnLeave', hideIconTooltip)
		-- Native swipe only: preserve the icon size, label and click-through hover.
		iconCooldown = CreateFrame('Cooldown', nil, iconOverlay, 'CooldownFrameTemplate')
		iconCooldown:SetAllPoints(iconOverlay)
		iconCooldown:EnableMouse(false)
		iconCooldown:SetDrawEdge(false)
		iconCooldown:SetHideCountdownNumbers(true)
		iconCooldown:SetScript('OnCooldownDone', function(self) self:Hide() end)
		iconCooldown:Hide()
		iconOverlay:SetScript('OnHide', function(self)
			clearIconCooldown()
			hideIconTooltip(self)
		end)
	end
	if iconAnchor ~= slot then
		hideIconTooltip(iconOverlay)
		iconOverlay:ClearAllPoints()
		iconOverlay:SetPoint('CENTER', slot, 'CENTER')
		iconAnchor = slot
	end
	return true
end

-- Refresh the overlay texture + source. OUT OF COMBAT only: the overlay is an
-- insecure frame anchored to a secure ConsolePort slot, so we do not re-anchor
-- in combat. Icons therefore update after combat ends.
local function readAppliedIconPayload()
	local src, id, tex
	-- Match PRE's applied branch, even when both mirrors are present. A missing
	-- texture hides this payload; it never makes another payload executable.
	if button and button:GetAttribute('useAction') then
		src, id = 'extra', button:GetAttribute('action')
		if id == resolveExtraActionId() then tex = extraActionTexture() end
	elseif button and button:GetAttribute('mode') == 'spell' then
		src, id = 'spell', tonumber(button:GetAttribute('spell'))
		tex = spellTexture(id)
	elseif button then
		local item = button:GetAttribute('item')
		src, id = 'item', tonumber(tostring(item or ''):match('(%d+)'))
		if id then tex = itemTexture(item) end
	end
	return src, id, tex
end

-- Smart owns execution; ConsolePort owns presentation in this mode.
function lootRefresh.questArea.readApplied(itemID)
	local proof = lootRefresh.questArea.applied
	if not proof or proof.id ~= itemID or lootRefresh.questArea.byItem[itemID] ~= proof.questID then return end
	local item = safeCall(button.GetAttribute, button, 'item')
	local mode = safeCall(button.GetAttribute, button, 'mode')
	local action = safeCall(button.GetAttribute, button, 'useAction')
	if readable(item) and item == 'item:' .. itemID and readable(mode) and mode == 'item'
		and readable(action) and action == false then return proof.questID end
end

local function readSmartCrossbarPayload()
	if not db.icon or db.bindParent ~= 'PAD4' or appliedBindingKey ~= 'PAD4'
		or not button or not button:IsVisible() then return end
	local visibility = safeCall(button.GetAttribute, button, 'state-visible')
	if (issecretvalue and issecretvalue(visibility)) or (canaccessvalue and not canaccessvalue(visibility))
		or visibility == 'hide' then return end
	local action = safeCall(button.GetAttribute, button, 'useAction')
	local mode = safeCall(button.GetAttribute, button, 'mode')
	if not readable(action) or not readable(mode) then return end
	local payload = safeCall(button.GetAttribute, button, action and 'action' or mode == 'spell' and 'spell' or 'item')
	if not readable(payload) then return end
	local kind, id, texture = readAppliedIconPayload()
	if kind == 'extra' then kind = 'action' end
	if (kind ~= 'item' and kind ~= 'spell') or not id or not texture then return kind, id, texture end

	-- PRE overwrites macrotext and then advances step; read the next body.
	local ok, step = pcall(button.GetAttribute, button, 'step')
	if not ok or (issecretvalue and issecretvalue(step)) or (canaccessvalue and not canaccessvalue(step)) then
		return kind, id, texture, 'unknown'
	end
	step = step or 1
	if step ~= 1 and step ~= 2 then return kind, id, texture, 'unknown' end
	local item = kind == 'item'
	if item then
		local secondary = safeCall(button.GetAttribute, button, 'hasSecondary')
		if not readable(secondary) or secondary ~= false then return kind, id, texture, 'unknown' end
	end
	local macro = safeCall(button.GetAttribute, button, (item and 'macroItem' or 'macroSpell') .. step)
	if not readable(macro) or type(macro) ~= 'string' then return kind, id, texture, 'unknown' end
	local verb = item and '/use ' or '/cast '
	local subject = item and ('item:' .. id) or safeCall(C_Spell and C_Spell.GetSpellName, id)
	if not readable(subject) or type(subject) ~= 'string' or subject == '' then
		return kind, id, texture, 'unknown'
	end
	local questID = item and lootRefresh.questArea.readApplied(id) or nil
	if step == 2 then
		local prefix = '/stopspelltarget\n' .. verb
		if macro == prefix .. '[@cursor] ' .. subject then return kind, id, texture, 'cursor', questID end
		if macro == prefix .. '[@target] ' .. subject then return kind, id, texture, 'explicit-target', questID end
	elseif macro == verb .. subject then
		return kind, id, texture, 'aim', questID
	elseif macro == table.concat({
		verb .. '[@target,harm,exists,nodead] ' .. subject,
		verb .. '[@softenemy,exists,harm,nodead] ' .. subject,
		verb .. '[@softinteract,exists] ' .. subject,
		verb .. subject,
	}, '\n') then
		return kind, id, texture, 'soft', questID
	end
	return kind, id, texture, 'unknown'
end

local function refreshSmartCrossbar()
	local manager = rawget(_G, 'ConsolePortBarManager')
	local hasSeam = manager and manager.SetSmartCrossbarPresentation
	-- Never fall back to the floating frame over a known real Retail Y slot.
	if not hasSeam and not (db.bindParent == 'PAD4'
		and (rawget(_G, RETAIL_CROSSBAR_Y) or rawget(_G, RETAIL_CLUSTER_Y))) then return false end
	if inCombat() then return true end
	-- The seam replaces the overlay even when a payload is ineligible.
	if iconAnchorTicker then iconAnchorTicker:Cancel(); iconAnchorTicker = nil end
	if iconOverlay then hideIconTooltip(iconOverlay); iconOverlay:Hide() end
	clearIconCooldown()
	local _, widget = slotFromRetailConsolePort()
	if hasSeam then
		manager:SetSmartCrossbarPresentation(widget, readSmartCrossbarPayload)
	end
	return true
end

-- The state driver or bar can finish a native action or mount transition later.
-- Wait for the secure handler to finish changing the effective PAD4 route.
function lootRefresh.queueSmartCrossbarRefresh()
	local manager = rawget(_G, 'ConsolePortBarManager')
	if not (manager and manager.SetSmartCrossbarPresentation) or inCombat() or lootRefresh.queued then return end
	local nextFrame, timer = rawget(_G, 'RunNextFrame'), rawget(_G, 'C_Timer')
	local function refresh()
		lootRefresh.queued = false
		refreshSmartCrossbar()
	end
	lootRefresh.queued = true
	if type(nextFrame) == 'function' and pcall(nextFrame, refresh) then return end
	if timer and type(timer.After) == 'function' and pcall(timer.After, 0, refresh) then return end
	lootRefresh.queued = false
end

local function refreshIcon()
	if refreshSmartCrossbar() then return true end
	if not db.icon then clearIconCooldown() end
	if inCombat() then
		if staleAfterNativeHandoff() then hideIconTooltip(iconOverlay) end
		-- Native extra action can change independently of our deferred icon.
		if iconSource == 'extra' then iconCooldownActionID = nil; clearIconCooldown() end
		pending = true
		return false
	end
	-- The bar can create or release layout widgets without a Blizzard event.
	-- Poll only the two Retail candidates; do a full refresh on anchor changes.
	if db.icon then
		local timer = rawget(_G, 'C_Timer')
		if not iconAnchorTicker and timer and timer.NewTicker then
			iconAnchorTicker = timer.NewTicker(0.5, function()
				if inCombat() then refreshIconCooldown(); return end
				local _, slot = slotFromRetailConsolePort()
				if slot ~= nil then
					if slot ~= iconAnchor then refreshIcon(); return end
				elseif db.bindParent ~= 'ALT-PAD4' and isRetailConsolePortY(iconSlotName) then
					refreshIcon()
					return
				end
				refreshIconCooldown()
			end)
		end
	elseif iconAnchorTicker then
		iconAnchorTicker:Cancel()
		iconAnchorTicker = nil
	end
	if not ensureIconOverlay() then
		clearIconCooldown()
		iconSource, iconTextureID, iconPayloadID = 'none', nil, nil
		iconCooldownActionID = nil
		return false
	end

	local src, id, tex = readAppliedIconPayload()

	if tex then
		if src ~= iconSource or id ~= iconPayloadID then hideIconTooltip(iconOverlay) end
		iconHideReason = not iconTexture and 'no-texture-region' or nil
		iconSource, iconTextureID, iconPayloadID = src, tex, id
		iconCooldownActionID = (src == 'extra') and id or nil
		if iconTexture then iconTexture:SetTexture(tex) end
		iconOverlay:Show()
		if iconTexture then refreshIconCooldown() else clearIconCooldown() end
	else
		clearIconCooldown()
		iconCooldownActionID = nil
		iconHideReason = 'no-texture'
		iconSource, iconTextureID, iconPayloadID = 'none', nil, nil
		if iconTexture then iconTexture:SetTexture(nil) end
		iconOverlay:Hide()
	end
	return true
end

-- Stamp the selected auto candidate. OUT OF COMBAT only; in combat the existing
-- secure state keeps running and PLAYER_REGEN_ENABLED applies the new one.
-- db.mode / db.spell are never written here (only the button 'mode' attribute).
stampCandidate = function(c, keepStep)
	if not button or not c then return end
	if inCombat() then pending = true; return end
	local step = keepStep and button:GetAttribute('step') or 1
	if c.kind == 'action' then
		applyActionState(c.id)
		currentItem, currentSource = nil, 'fallback'
	elseif c.kind == 'spell' then
		local _, name = resolveSpell(c.id)
		if not name or name == '' then
			name = (c.meta and c.meta.name) or ('spell:' .. c.id)
		end
		applyCastState('spell', c.id, name)
		currentItem, currentSource = nil, 'fallback'
	else
		applyCastState('item', c.id)
		currentItem, currentSource = 'item:' .. c.id, 'candidate'
	end
	lootRefresh.questArea.stamp(c.kind == 'item' and c.id, c.meta)
	button:SetAttribute('step', step)
	appliedCandidate = c.key
	refreshIcon()
end

-- Re-read the read-only sources; a selected candidate is re-stamped only out of
-- combat (otherwise `pending` defers the change to PLAYER_REGEN_ENABLED).
local function applyRefreshedCandidate(previous)
	if not candidateActive and not previous then return end
	local c = selectedCandidate()
	if not c then candidateActive = false end
	if inCombat() then pending = true
	elseif c then
		stampCandidate(c, not pending and previous and previous.key == c.key)
	else
		refreshItemMacro()
		if not useAction and db.mode == 'spell' and db.spell then
			stampSpell(db.spell.id, db.spell.name)
		end
		if button then button:SetAttribute('step', 1) end
		refreshIcon()
	end
	return true
end

local function refreshCandidates()
	local previous = selectedCandidate()
	collectCandidates()
	return applyRefreshedCandidate(previous)
end

-- COMMAND ONLY (a Y press never advances this). Writes db.candidateIndex only;
-- db.mode stays exactly as the player set it. The next out-of-combat moment
-- stamps the new candidate immediately; combat defers via `pending`.
local function nextCandidate()
	local previous = selectedCandidate()
	bagQuestItems = nil
	local list = collectCandidates()
	local n = #list
	if n == 0 then
		applyRefreshedCandidate(previous)
		say('CPEQ: no candidates detected')
		return nil
	end
	local index = previous and not candidateActive and 0 or (isPositiveInt(db.candidateIndex) or 0)
	index = (index % n) + 1
	db.candidateIndex = index
	candidateActive = true
	local c = db.candidates[index]
	if button and inCombat() then
		pending = true
		say('CPEQ: candidate ' .. index .. '/' .. n .. ' -> ' .. candidateLabel(c)
			.. ' (applies after combat)')
		return c
	end
	if button then stampCandidate(c) end
	say('CPEQ: candidate ' .. index .. '/' .. n .. ' -> ' .. candidateLabel(c))
	return c
end

-- BINDING DIAGNOSTIC (READ-ONLY). This addon never writes key bindings; the
-- player sets Y (PAD4) in-game to '/click CPEQButton'. Everything below only
-- calls read APIs (GetBindingAction) and reads our own button/db state.
readBindingAction = function(key)
	local f = rawget(_G, 'GetBindingAction')
	if type(f) ~= 'function' then return nil end
	local ok, action = pcall(f, key)
	if not ok or action == nil then return nil end
	return tostring(action)
end

-- 'yes' only when PAD4 really runs our button. Read-only text comparison.
local function bindingMatch(action)
	if type(action) ~= 'string' or action == '' or action == 'NONE' then
		return 'unknown'
	end
	local want = ('click %s:leftbutton'):format(BUTTON_NAME):lower()
	if action:lower():find(want, 1, true) then return 'yes' end
	if action:find(BUTTON_NAME, 1, true) then return 'yes' end
	return 'no'
end
M.BindingMatch = bindingMatch

-- 0.11.0 -- SECURE SNIPPET BINDING (pattern borrowed from ExtraQuestButton,
-- ExtraQuestButton/addon.lua:97-130 UpdateBinding).
--
-- 역조회 결과에 선택한 키가 있어야 한다. 대체 명령도 같은 조건을 적용한다.
local function resolveBindingParent()
	local configured = db.bindParent
	if configured == 'off' or not configured then return configured, nil end
	local getter = rawget(_G, 'GetBindingKey')
	local function hasKey(cmd)
		if type(getter) ~= 'function' then return false end
		local ok, key1, key2 = pcall(getter, cmd)
		return ok and (key1 == configured or key2 == configured)
	end
	local command = readBindingAction(configured)
	if not command or command == '' or command == 'NONE' then
		command = configured
	end
	if hasKey(command) then return configured, command end
	if command ~= 'EXTRAACTIONBUTTON1' and configured:find('PAD', 1, true)
		and hasKey('EXTRAACTIONBUTTON1') then
		return configured, 'EXTRAACTIONBUTTON1'
	end
	return configured, nil
end
M.ResolveBindingParent = resolveBindingParent

local function bindingDiag()
	local pad4 = readBindingAction('PAD4') or 'none'
	local alt = readBindingAction('ALT-PAD4') or 'none'
	local shown, enabled = 'none', 'none'
	if button and type(button.IsShown) == 'function' then
		local ok, v = pcall(button.IsShown, button)
		if ok then shown = tostring(v == true) end
	end
	if button and type(button.IsEnabled) == 'function' then
		local ok, v = pcall(button.IsEnabled, button)
		if ok then enabled = tostring(v == true) end
	end
	local keyName, command = resolveBindingParent()
	local hint
	if db.bindParent == 'off' then
		hint = 'secure snippet off; set Y (PAD4) in game to /click CPEQButton'
	elseif bindingMatch(pad4) == 'yes' then
		hint = 'PAD4 already clicks our button; the snippet re-asserts it'
	elseif command then
		hint = ('secure snippet borrows %s from the %s binding')
			:format(tostring(keyName), tostring(command))
	else
		hint = 'secure snippet has no resolvable key for ' .. tostring(keyName)
	end
	return table.concat({
		('CPEQ bind: mode=%s key=PAD4 action=%s altAction=%s match=%s button=%s shown=%s enabled=%s bindParent=%s bindingCommand=%s driver=%s'):format(
			tostring(db.bindMode), pad4, alt, bindingMatch(pad4), BUTTON_NAME, shown, enabled,
			tostring(db.bindParent), tostring(command or 'none'),
			tostring(lastDriver or 'none')),
		'CPEQ bind: hint=' .. hint,
	}, '\n')
end
M.BindingDiag = bindingDiag

-- Stamp the snippet and the state driver. OUT OF COMBAT only; in combat we set
-- `pendingBind` and PLAYER_REGEN_ENABLED applies it (the ExtraQuestButton
-- `addon:DeferMethod(self, 'UpdateBinding')` defer pattern).
--
-- State driver (ExtraQuestButton/addon.lua:120):
--   * the default PAD4 key competes with the native extra action bar, so the
--     bar (and any pet battle) hides us -> releases the key to ConsolePort
--     or to the base EXTRAACTIONBUTTON1 binding;
--   * any other key only yields during a pet battle.
-- `bindingStamp` is written last: it always changes, so the freshly stamped
-- snippet runs once and (re)registers the key even when the driver's own
-- 'state-visible' value did not change.
local function updateBinding()
	if not button then return end
	if inCombat() then pendingBind = true; return end
	pendingBind = false

	local keyName, command = resolveBindingParent()
	local snippet, driver
	if command then
		local layers = rawget(_G, 'ConsolePortLayers')
		local routed = layers and type(button.SetFrameRef) == 'function'
			and type(layers.GetAttribute) == 'function'
			and type(layers:GetAttribute('Claim')) == 'string'
			and type(layers:GetAttribute('Release')) == 'string'
		if routed and not button:GetAttribute('frameref-CPEQLayers') then
			button:SetFrameRef('CPEQLayers', layers)
		end
		snippet = ATTRIBUTE_HANDLER:format(command, keyName, routed and 'true' or 'false')
		if keyName == 'PAD4' then
			driver = '[extrabar][petbattle] hide; show'
		else
			driver = '[petbattle] hide; show'
		end
	end

	if snippet ~= lastSnippet and lastSnippet ~= nil then
		-- 기존 핸들러가 살아 있을 때 보안 컨텍스트에서 소유 바인딩을 해제한다.
		button:SetAttribute('binding-release', bindingStamp + 1)
	end
	if snippet ~= lastSnippet then
		button:SetAttribute('_onattributechanged', snippet)
		lastSnippet = snippet
	end
	if driver ~= lastDriver then
		if type(UnregisterStateDriver) == 'function' then
			UnregisterStateDriver(button, 'visible')
		end
		if driver and type(RegisterStateDriver) == 'function' then
			RegisterStateDriver(button, 'visible', driver)
		end
		lastDriver = driver
		if not driver then
			-- 드라이버 해제는 이전 상태를 지우지 않으므로 수동 클릭 상태로 복구한다.
			button:SetAttribute('state-visible', nil)
			button:Show()
		end
	end

	bindingStamp = bindingStamp + 1
	button:SetAttribute('binding', bindingStamp)
	appliedBindingKey = command and keyName or nil
	refreshSmartCrossbar()
end
M.UpdateBinding = updateBinding

-- 0.11.2 (P4): UPDATE_BINDINGS must not re-stamp in the SAME frame.
-- Coalesce binding changes and let ConsolePort finish its deferred refresh
-- before resolving the underlying key again. In combat updateBinding only
-- sets pendingBind; PLAYER_REGEN_ENABLED applies protected changes.
local bindDeferred = false
local function deferUpdateBinding()
	if inCombat() then updateBinding(); return end
	if bindDeferred then return end
	local function run()
		bindDeferred = false
		updateBinding()
	end
	local nextFrame = rawget(_G, 'RunNextFrame')
	if type(nextFrame) == 'function' then
		bindDeferred = true
		local ok = pcall(nextFrame, run)
		if not ok then bindDeferred = false; updateBinding() end
		return
	end
	local timer = rawget(_G, 'C_Timer')
	if timer and type(timer.After) == 'function' then
		bindDeferred = true
		local ok = pcall(timer.After, 0, run)
		if not ok then bindDeferred = false; updateBinding() end
		return
	end
	-- No scheduler on this client: the old same-frame behaviour is the only
	-- thing left, and it is still guarded by `pendingBind` in combat.
	updateBinding()
end
M.DeferUpdateBinding = deferUpdateBinding

-- Factor the secure wiring so it can be re-applied on regen WITHOUT wrapping
-- twice (which would stack two PRE preBodies and corrupt the step sequence).
local function applyWiring()
	if not button then return end
	if not wrapped and SecureHandlerWrapScript then
		SecureHandlerWrapScript(button, 'OnClick', header, PRE)
		wrapped = true
	end
end

local function stampCurrent()
	if not button or inCombat() then return end
	if candidateActive then
		local c = selectedCandidate()
		if c then stampCandidate(c); return end
	end
	refreshItemMacro()
	-- In the action fallback state the item/spell macros are intentionally
	-- absent: PRE must not be given anything to switch back to.
	if useAction then return end
	if db.mode == 'spell' and db.spell then
		stampSpell(db.spell.id, db.spell.name)
	end
end

local function ensureButton()
	if button then return button end
	if inCombat() then pending = true; return nil end
	if not header then
		header = CreateFrame('Frame', 'CPEQHeader', nil, 'SecureHandlerBaseTemplate')
	end
	button = CreateFrame('Button', BUTTON_NAME, UIParent,
		'SecureActionButtonTemplate,SecureHandlerBaseTemplate,'
		.. 'SecureHandlerStateTemplate,SecureHandlerAttributeTemplate')
	-- 0.11.0: SecureHandlerAttributeTemplate is REQUIRED -- without it the
	-- '_onattributechanged' ATTRIBUTE_HANDLER snippet is never executed.
	-- SecureHandlerStateTemplate matches the ExtraQuestButton template list and
	-- backs the 'visible' state driver. LeftButtonUp only: one click per press.
	-- Registering AnyUp (or both Down/Up) can deliver two clicks or none
	-- depending on the input path.
	button:RegisterForClicks('LeftButtonUp')
	if button.HookScript then
		button:HookScript('OnShow', lootRefresh.queueSmartCrossbarRefresh)
		button:HookScript('OnHide', lootRefresh.queueSmartCrossbarRefresh)
	end
	-- ActionButtonUseKeyDown과 무관하게 이 버튼은 키를 뗄 때만 실행한다.
	button:SetAttribute('useOnKeyDown', false)
	-- The button is the binding target while it is shown. Since 0.11.0 the
	-- ATTRIBUTE_HANDLER snippet may hide it (extra action bar up / pet battle /
	-- nothing to run) and releases the key, so "hidden" is
	-- now a deliberate state and no longer a broken binding. When the snippet is
	-- switched off (`/cpsmart bind off`) the button is kept shown as before.
	-- There is no texture/anchor, so "shown" costs nothing on screen; do NOT
	-- replace this with SetAlpha(0) + Hide.
	if button.Enable then pcall(button.Enable, button) end
	if button.Show then pcall(button.Show, button) end
	button:SetAttribute('type', 'macro')
	button:SetAttribute('step', 1)
	button:SetAttribute('mode', db.mode or 'item')
	applyWiring()
	stampCurrent()
	-- Snippet + state driver last: stampCurrent() has already filled the
	-- item/spell attributes, so the first 'state-visible' evaluation sees the
	-- real state and registers the key.
	updateBinding()
	if lastSnippet == nil and button.Show then pcall(button.Show, button) end
	pending = false
	pendingBind = false
	return button
end

local function setSpell(input)
	local id, name = resolveSpell(input)
	if not name or name == '' then
		say('CPEQ: unknown spell: ' .. tostring(input))
		return false
	end
	-- An explicit manual choice takes over from a cycled candidate.
	candidateActive = false
	db.spell = { id = id, name = name }
	db.mode = 'spell'
	if button then
		if inCombat() then
			pending = true
		else
			button:SetAttribute('step', 1)
			-- stampCurrent re-derives the state: 'auto' may still prefer the
			-- action, in which case no spell macro is stamped at all.
			stampCurrent()
			refreshIcon()
		end
	end
	say('CPEQ: spell mode -> ' .. name .. (id and (' (' .. id .. ')') or ''))
	return true
end

local function resetStep()
	if not button or inCombat() then return false end
	button:SetAttribute('step', 1)
	return true
end

-- Changing the anchor re-stamps secure attributes, so it is INSECURE: out of
-- combat only. In combat we persist the choice and set pending; the
-- PLAYER_REGEN_ENABLED handler re-stamps both modes from the new value.
local function setAnchor(value)
	local anchor = (value == 'target') and 'target' or 'cursor'
	db.anchor = anchor
	if button then
		if inCombat() then
			pending = true
		else
			stampCurrent()
		end
	end
	say('CPEQ: anchor -> ' .. anchor
		.. ((button and inCombat()) and ' (applies after combat)' or ''))
	return anchor
end

-- Changing the press-1 cast mode re-stamps macro1, so it is INSECURE like the
-- anchor: out of combat only; in combat persist + pending, re-stamp on regen.
local function setCastMode(value)
	local mode = (value == 'aim') and 'aim' or 'soft'
	db.castmode = mode
	if button then
		if inCombat() then
			pending = true
		else
			stampCurrent()
		end
	end
	say('CPEQ: castmode -> ' .. mode
		.. ((button and inCombat()) and ' (applies after combat)' or ''))
	return mode
end

-- READ-ONLY diagnostics. Nothing in this block sets a CVar or a setting.
local function numText(v)
	if type(v) ~= 'number' then return 'none' end
	return ('%.1f'):format(v)
end

local function cursorXY()
	local getter = rawget(_G, 'GetCursorPosition')
	if type(getter) ~= 'function' then return nil end
	local ok, x, y = pcall(function() return getter() end)
	if ok and type(x) == 'number' and type(y) == 'number' then return x, y end
	return nil
end

local function frameCenter(f)
	if not f then return nil end
	if type(f.GetCenter) == 'function' then
		local ok, x, y = pcall(function() return f:GetCenter() end)
		if ok and type(x) == 'number' and type(y) == 'number' then return x, y end
	end
	if type(f.GetLeft) == 'function' and type(f.GetRight) == 'function'
		and type(f.GetBottom) == 'function' and type(f.GetTop) == 'function' then
		local ok, l, r, b, t = pcall(function()
			return f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
		end)
		if ok and l and r and b and t then return (l + r) / 2, (b + t) / 2 end
	end
	return nil
end

local function crosshairXY()
	local names = {
		'ConsolePort_CombatModeCrosshairFrame',
		'ConsolePortForeverModCrosshairFrame',
		'CPSoftTipFrame',
		'CPEQCrosshairFrame',
	}
	for _, name in ipairs(names) do
		local x, y = frameCenter(rawget(_G, name))
		if x then return x, y end
	end
	if M and M.CrosshairFrame then
		local x, y = frameCenter(M.CrosshairFrame)
		if x then return x, y end
	end
	return nil
end

local function cvarText(name)
	local getter = rawget(_G, 'GetCVar')
	if type(getter) ~= 'function' then return 'none' end
	local ok, v = pcall(function() return getter(name) end)
	if not ok or v == nil then return 'none' end
	return tostring(v)
end

-- READ-ONLY observation counter set by PRE on every click. Pure diagnostics.
local function debugClicksText()
	if not button then return 'none' end
	local ok, v = pcall(button.GetAttribute, button, 'debugClicks')
	if not ok then return 'none' end
	return tostring(v or 0)
end

local function stateText()
	return ('fallback=%s actionId=%s debugClicks=%s'):format(
		tostring(fallback), tostring(actionId), debugClicksText())
end

local function diag()
	local cx, cy = cursorXY()
	local hx, hy = crosshairXY()
	local cur = cx and ('cur=' .. numText(cx) .. ',' .. numText(cy)) or 'cur=none'
	local xh = hx and ('xh=' .. numText(hx) .. ',' .. numText(hy)) or 'xh=none'
	local delta
	if cx and hx then
		delta = ('dx=%s dy=%s'):format(numText(cx - hx), numText(cy - hy))
	else
		delta = 'delta=none'
	end
	local settings = rawget(_G, 'ConsolePortSettings')
	local mac = 'mac=none'
	if type(settings) == 'table' and settings.mouseAlwaysCentered ~= nil then
		mac = 'mac=' .. tostring(settings.mouseAlwaysCentered)
	end
	local sp = db.spell or {}
	return table.concat({
		'CPEQ diag: ' .. cur .. ' ' .. xh .. ' ' .. delta,
		(' ctr=%s emu=%s ypos=%s %s'):format(
			cvarText('GamePadCursorCentering'),
			cvarText('GamePadCursorCenteredEmulation'),
			cvarText('CursorCenteredYPos'), mac),
		(' mode=%s castmode=%s step=%s item=%s spell=%s anchor=%s extra=%s xhair=%s crosshair=%s'):format(
			tostring(db.mode), castModeName(),
			button and tostring(button:GetAttribute('step')) or 'none',
			tostring(currentItem), tostring(sp.name), tostring(db.anchor),
			tostring(db.extra),
			db.xhair == false and 'off' or 'on',
			usingShared and 'shared(SoftTip)' or 'own'),
		' CPEQ state: ' .. stateText(),
	}, '\n')
end

-- READ-ONLY unit probes for /cpsmart status. 'unknown' when the client API is
-- missing; these never change the target.
local function unitExistsText(unit)
	if type(UnitExists) ~= 'function' then return 'unknown' end
	local ok, v = pcall(UnitExists, unit)
	if not ok or type(v) ~= 'boolean' then return 'unknown' end
	return v and 'yes' or 'no'
end

local function unitHostileText(unit)
	local fn = rawget(_G, 'UnitCanAttack')
	if type(fn) == 'function' then
		local ok, v = pcall(fn, 'player', unit)
		if ok and type(v) == 'boolean' then return v and 'yes' or 'no' end
	end
	fn = rawget(_G, 'UnitIsEnemy')
	if type(fn) == 'function' then
		local ok, v = pcall(fn, 'player', unit)
		if ok and type(v) == 'boolean' then return v and 'yes' or 'no' end
	end
	return 'unknown'
end

-- First line of the stamped press-1 macro, for the status report.
local function macroHeadText()
	if not button then return 'none' end
	local key = (db.mode == 'spell') and 'macroSpell1' or 'macroItem1'
	local ok, text = pcall(button.GetAttribute, button, key)
	if not ok or type(text) ~= 'string' or text == '' then return 'none' end
	return (text:match('^[^\n]*') or 'none')
end

--------------------------------------------------------------------------------
-- CROSSHAIR (merged from ConsolePort_CombatModeCrosshair; local copy only)     --
--------------------------------------------------------------------------------
-- IMPORTANT: this section deliberately creates NO GameTooltip / tooltip frame.
-- ConsolePort already owns the soft-target tooltip; duplicating it here caused
-- two tooltips in-game. We ONLY draw the crosshair texture and recolor it from
-- the soft-target reaction events. Do not add a tooltip here.
local CROSSHAIR_SIZE = 64
local CROSSHAIR_ALPHA = 0.8
local STARTING_SCALE = 1
local ENDING_SCALE = 0.9
local SCALE_DURATION = 0.15
local CROSSHAIR_TEXTURE_BASE =
	'Interface\\AddOns\\ConsolePort_SmartExtraButton\\assets\\crosshairDefault'
local REACTION_COLORS = {
	hostile  = { 1, 0.2, 0.3, 1 },   -- red
	friendly = { 0, 1, 0.3, 0.8 },   -- green
	object   = { 1, 0.8, 0.2, 0.8 }, -- yellow
	base     = { 1, 1, 1, 0.5 },     -- white
}

local crosshairFrame, crosshairTexture, crosshairAnim, scaleAnim
local crosshairY = nil   -- cached Y fraction; set by InitCrosshair / y command
local crosshairScale = STARTING_SCALE

-- Same 0.6 fallback guard as the source addon: out-of-range / missing values
-- fall back instead of parking the crosshair off screen.
local function readCrosshairY()
	local v = safeCall(GetCVar, 'CursorCenteredYPos')
	local y = tonumber(v)
	if not y or y <= 0 or y > 1 then y = 0.6 end
	return y
end

local function getCrosshairYPos()
	local h = safeCall(GetScreenHeight)
	if type(h) ~= 'number' then h = 0 end
	return h * crosshairY
end

local function setCrosshairPosition(scale)
	if not crosshairFrame then return end
	crosshairFrame:SetPoint('CENTER', UIParent, 'BOTTOM', 0, getCrosshairYPos() / scale)
end

local function setCrosshairAppearance(state)
	if not crosshairTexture then return end
	local c = REACTION_COLORS[state] or REACTION_COLORS.base
	-- base -> default texture; hostile / friendly / object -> -hit texture.
	local textureToUse = CROSSHAIR_TEXTURE_BASE
		.. (state == 'base' and '' or '-hit') .. '.blp'
	local reverseAnimation = (state == 'base')
	if crosshairAnim then
		crosshairAnim:SetScript('OnFinished', function()
			local targetScale = (state == 'base') and STARTING_SCALE or ENDING_SCALE
			crosshairScale = targetScale
			if crosshairFrame then crosshairFrame:SetScale(targetScale) end
			setCrosshairPosition(targetScale)
		end)
	end
	crosshairTexture:SetTexture(textureToUse)
	crosshairTexture:SetVertexColor(c[1], c[2], c[3], c[4])
	if crosshairAnim then crosshairAnim:Play(reverseAnimation) end
	-- Set position immediately for base state to avoid animation delay.
	if state == 'base' then
		crosshairScale = STARTING_SCALE
		if crosshairFrame then crosshairFrame:SetScale(STARTING_SCALE) end
		setCrosshairPosition(STARTING_SCALE)
	end
end

local function handleCrosshairReaction(target)
	-- In shared mode ConsolePort_SoftTip owns the frame and recolors it from its
	-- own soft-target events. Do not duplicate that logic here.
	if usingShared then return end
	local exists = safeCall(UnitExists, target)
	local guid = safeCall(UnitGUID, target)
	local reaction = safeCall(UnitReaction, 'player', target)
	local isHostile = reaction and reaction <= 4
	local isFriendly = reaction and reaction >= 5
	local isObject = safeCall(UnitIsGameObject, target)
	local state = 'base'
	if exists and guid then
		state = isHostile and 'hostile' or (isFriendly and 'friendly' or 'base')
	elseif isObject then
		state = 'object'
	end
	setCrosshairAppearance(state)
end

-- Shared crosshair. When ConsolePort_SoftTip is installed it OWNS the crosshair;
-- this addon acquires the same frame instead of creating CPEQCrosshairFrame, so
-- two crosshairs are never drawn. Load order is handled by adoptShared on
-- ADDON_LOADED: a late SoftTip makes us hide our own frame and acquire the
-- shared one. Without SoftTip the previous local crosshair is used unchanged.
local function softTipApi()
	local api = rawget(_G, 'CPSoftTip')
	if type(api) == 'table'
		and type(api.AcquireCrosshair) == 'function'
		and type(api.ReleaseCrosshair) == 'function' then
		return api
	end
	return nil
end
M.GetSoftTip = softTipApi

local function isSharedCrosshair()
	return usingShared
end
M.IsCrosshairShared = isSharedCrosshair

local function releaseShared()
	if not usingShared then return false end
	local api = sharedOwner or softTipApi()
	usingShared = false
	sharedOwner = nil
	if api then pcall(api.ReleaseCrosshair, api, SHARE_KEY) end
	return true
end

local function adoptShared(api)
	api = api or softTipApi()
	if not api then return false end
	if usingShared then return true end
	usingShared = true
	sharedOwner = api
	-- Our own frame, if an earlier load order already built it, must go away.
	if crosshairFrame then
		crosshairFrame:Hide()
		if crosshairTexture then crosshairTexture:Hide() end
	end
	if db.xhair ~= false then
		pcall(api.AcquireCrosshair, api, SHARE_KEY)
	end
	return true
end
M.AdoptSoftTipCrosshair = function() return adoptShared() end
M.ReleaseSoftTipCrosshair = releaseShared

-- Toggle persisted in OUR CPEQDB. No CVar / ConsolePort write here.
-- Shared mode: the toggle releases / re-acquires our claim on SoftTip's
-- crosshair; SoftTip still draws it for its own claim while it is enabled.
local function setCrosshairEnabled(enabled)
	local on = enabled and true or false
	db.xhair = on
	if usingShared then
		local api = sharedOwner or softTipApi()
		if api then
			if on then
				pcall(api.AcquireCrosshair, api, SHARE_KEY)
			else
				pcall(api.ReleaseCrosshair, api, SHARE_KEY)
			end
		end
		if crosshairFrame and not on then
			crosshairFrame:Hide()
			if crosshairTexture then crosshairTexture:Hide() end
		end
		return on
	end
	if crosshairFrame then
		if on then
			crosshairFrame:Show()
			if crosshairTexture then crosshairTexture:Show() end
		else
			crosshairFrame:Hide()
			if crosshairTexture then crosshairTexture:Hide() end
		end
	end
	return on
end

local function initCrosshair()
	if usingShared then return nil end
	if crosshairFrame then return crosshairFrame end
	if not CreateFrame then return nil end
	crosshairY = readCrosshairY()
	crosshairFrame = CreateFrame('Frame', 'CPEQCrosshairFrame', UIParent)
	if crosshairFrame.CreateTexture then
		crosshairTexture = crosshairFrame:CreateTexture(nil, 'OVERLAY')
	end
	if crosshairFrame.CreateAnimationGroup then
		crosshairAnim = crosshairFrame:CreateAnimationGroup()
		if crosshairAnim and crosshairAnim.CreateAnimation then
			scaleAnim = crosshairAnim:CreateAnimation('Scale')
		end
	end
	if scaleAnim then
		scaleAnim:SetDuration(SCALE_DURATION)
		scaleAnim:SetScaleFrom(STARTING_SCALE, STARTING_SCALE)
		scaleAnim:SetScaleTo(ENDING_SCALE, ENDING_SCALE)
		scaleAnim:SetSmoothProgress(SCALE_DURATION)
		scaleAnim:SetSmoothing('IN_OUT')
	end
	if crosshairTexture then
		crosshairTexture:SetAllPoints(crosshairFrame)
		crosshairTexture:SetBlendMode('BLEND')
	end
	crosshairFrame:SetFrameStrata('LOW')
	crosshairFrame:SetPoint('CENTER', UIParent, 'BOTTOM', 0, getCrosshairYPos())
	crosshairFrame:SetSize(CROSSHAIR_SIZE, CROSSHAIR_SIZE)
	crosshairFrame:SetAlpha(CROSSHAIR_ALPHA)
	crosshairScale = STARTING_SCALE
	crosshairFrame:SetScale(STARTING_SCALE)
	setCrosshairAppearance('base')
	return crosshairFrame
end

-- /cpeq y writes ONLY the already-approved CursorCenteredYPos CVar and
-- repositions immediately. Never touches any other CVar or ConsolePort setting.
local function setCrosshairY(value)
	local n = tonumber(value)
	if not n or n < 0.01 or n > 0.99 then
		say('CPEQ: usage: /cpeq y <0.01..0.99>')
		return false
	end
	if SetCVar then SetCVar('CursorCenteredYPos', tostring(n)) end
	crosshairY = n
	setCrosshairPosition(crosshairScale or STARTING_SCALE)
	say('CPEQ: CursorCenteredYPos -> ' .. tostring(n))
	return true
end

local function slash(msg)
	local cmd, rest = tostring(msg or ''):match('^(%S+)%s*(.-)$')
	cmd = (cmd or ''):lower()
	if cmd == 'spell' then
		if rest and rest ~= '' then
			setSpell(rest)
		else
			say('CPEQ: usage: /cpeq spell <name|id>')
		end
	elseif cmd == 'item' then
		candidateActive = false -- explicit manual mode takes over
		db.mode = 'item'
		if button and not inCombat() then
			button:SetAttribute('step', 1)
			stampCurrent()
		else
			pending = true
		end
		refreshIcon()
		say('CPEQ: item mode')
	elseif cmd == 'next' or cmd == 'cycle' then
		-- A Y press never advances the index. In combat only the
		-- saved index changes; the secure stamp is applied on regen.
		nextCandidate()
	elseif cmd == 'candidates' then
		local previous = selectedCandidate()
		local previousBest = bestAutoItem()
		bagQuestItems = nil
		collectCandidates()
		local current, best = selectedCandidate(), bestAutoItem()
		if previous and (not current or previous.key ~= current.key) then
			applyRefreshedCandidate(previous)
		elseif not current and ((previousBest and previousBest.key) ~= (best and best.key)
				or (previousBest and previousBest.meta.source) ~= (best and best.meta.source)) then
			if inCombat() then pending = true else stampCurrent(); refreshIcon() end
		end
		local n = #db.candidates
		say(('CPEQ: candidates=%d index=%d'):format(n, db.candidateIndex or 1))
		say(('CPEQ: worldWatches=%d'):format(worldWatchCount() or 0))
		for i, c in ipairs(db.candidates) do
			say(('CPEQ candidate[%d] %s%s%s'):format(i, candidateLabel(c),
				c.meta.autoReason and (' auto=' .. c.meta.autoReason) or '',
				(i == db.candidateIndex and candidateActive) and ' <= selected' or ''))
		end
	elseif cmd == 'reset' then
		if resetStep() then
			say('CPEQ: step reset')
		else
			say('CPEQ: cannot reset while in combat')
		end
	elseif cmd == 'status' then
		local sp = db.spell or {}
		if isAddonLoaded('ExtraQuestButton') then eqbLoaded = true end
		local anchorText = tostring(db.anchor) .. (anchorWasMigrated and ' (migrated)' or '')
		local iconSlotText = iconSlotName or 'missing'
		local slotSourceText = iconSlotSource or 'none'
		local line = ('CPEQ: version=%s | mode=%s castmode=%s spell=%s(id=%s) item=%s itemSource=%s extraQuestButton=%s step=%s binding=off bindParent=%s bindingCommand=%s button=%s anchor=%s xhair=%s ypos=%s extra=%s iconSlot=%s iconSource=%s iconTexture=%s icon=%s slotSource=%s candidates=%d candidate=%s candidateActive=%s crosshair=%s'):format(
			M.Version, tostring(db.mode), castModeName(), tostring(sp.name), tostring(sp.id),
			tostring(currentItem or 'none'), tostring(currentSource),
			eqbLoaded and 'loaded' or 'absent',
			button and tostring(button:GetAttribute('step')) or 'none',
			tostring(db.bindParent),
			tostring((select(2, resolveBindingParent())) or 'none'),
			BUTTON_NAME,
			anchorText,
			db.xhair == false and 'off' or 'on',
			cvarText('CursorCenteredYPos'),
			tostring(db.extra),
			iconSlotText, tostring(iconSource), tostring(iconTextureID or 'none'),
			db.icon and 'on' or 'off', slotSourceText,
			#db.candidates, candidateLabel(indexedCandidate()),
			candidateActive and 'yes' or 'no',
			usingShared and 'shared(SoftTip)' or 'own')
		local targetLine = ('CPEQ cast: castmode=%s target exists=%s target hostile=%s softenemy exists=%s macro1=%s'):format(
			castModeName(), unitExistsText('target'), unitHostileText('target'),
			unitExistsText('softenemy'), macroHeadText())
		say(line .. ' macro conditional=none\n' .. targetLine
			.. '\nCPEQ state: ' .. stateText()
			.. '\n' .. diag()
			.. '\nCPEQ key: button=' .. BUTTON_NAME
			.. '; this addon does not bind keys. Set Y (PAD4) in the game to '
			.. "'/click " .. BUTTON_NAME .. "'."
			.. '\nCPEQ snippet: bindParent=' .. tostring(db.bindParent)
			.. ' command=' .. tostring((select(2, resolveBindingParent())) or 'none')
			.. ' driver=' .. tostring(lastDriver or 'none')
			.. ' handler=' .. (lastSnippet and 'on' or 'off')
			.. '\nCPEQ_Y=' .. macroStatusText('CPEQ_Y')
			.. '\nCPEQ_Clear=' .. macroStatusText('CPEQ_Clear')
			.. '\n' .. cvarDriftText()
			.. '\nCPEQ events: eventsSkipped=' .. tostring(eventsSkipped)
			.. '\nCPEQ world watches: worldWatches=' .. tostring(worldWatchCount() or 0))
	elseif cmd == 'macros' then
		-- READ-ONLY: current macro name / icon / first body line. Never edits.
		for _, line in ipairs(macroSummary()) do say(line) end
	elseif cmd == 'anchor' then
		local a = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if a == 'cursor' or a == 'target' then
			setAnchor(a)
		else
			say('CPEQ: usage: /cpeq anchor cursor|target')
		end
	elseif cmd == 'castmode' then
		local v = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if v == 'soft' or v == 'aim' then
			setCastMode(v)
		else
			say('CPEQ: usage: /cpsmart castmode soft|aim')
		end
	elseif cmd == 'target' then
		setAnchor('target')
	elseif cmd == 'extra' then
		local v = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if v == 'auto' or v == 'on' or v == 'off' then
			candidateActive = false -- explicit policy takes over
			db.extra = v
			if button and inCombat() then
				pending = true
				say('CPEQ: extra -> ' .. v .. ' (applies after combat)')
			else
				stampCurrent()
				refreshIcon()
				say('CPEQ: extra -> ' .. v)
			end
		else
			say('CPEQ: usage: /cpeq extra auto|on|off')
		end
	elseif cmd == 'bind' then
		-- SAVED BINDINGS ARE ALWAYS READ-ONLY: db.bindMode stays 'off' and no
		-- binding-write API exists in this file (the offline suite proves it).
		-- The arguments only choose WHICH KEY the secure snippet borrows while
		-- the button is shown (0.11.0, ExtraQuestButton pattern):
		--   pad4 -> 'PAD4' (default)   alt -> 'ALT-PAD4'   off -> snippet off
		-- The snippet itself (ATTRIBUTE_HANDLER + [extrabar]/[petbattle] state
		-- driver) is what actually registers and releases the key.
		local v = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if v == 'pad4' or v == 'alt' or v == 'off' then
			db.bindParent = (v == 'pad4' and 'PAD4')
				or (v == 'alt' and 'ALT-PAD4') or 'off'
			updateBinding()
			say(bindingDiag())
			say('CPEQ: bind -> ' .. v
				.. ': the secure snippet borrows that key while CPEQButton is shown;'
				.. ' saved bindings stay read-only and were not changed.')
		else
			say(bindingDiag())
			if rest and rest ~= '' then
				say('CPEQ: bind is read-only; no saved binding was changed. '
					.. 'Usage: /cpsmart bind pad4|alt|off')
			end
		end
	elseif cmd == 'icon' then
		local v = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if v == 'on' or v == 'off' then
			db.icon = (v == 'on')
			if not db.icon and iconOverlay then iconOverlay:Hide() end
			refreshIcon()
			say('CPEQ: icon ' .. v)
		else
			say('CPEQ: usage: /cpeq icon on|off')
		end
	elseif cmd == 'xhair' then
		local v = tostring(rest or ''):lower():match('^%s*(.-)%s*$') or ''
		if v == 'on' or v == 'off' then
			setCrosshairEnabled(v == 'on')
		else
			say('CPEQ: usage: /cpeq xhair on|off')
		end
	elseif cmd == 'y' then
		setCrosshairY(rest)
	elseif cmd == 'diag' or cmd == 'cursor' then
		-- Diagnostic alias only: /cpeq cursor prints read-only diagnostics,
		-- it does NOT set the anchor. Use /cpeq anchor cursor for that.
		say(diag())
	elseif cmd == 'cvars' then
		-- Read-only report: current vs wanted values and whether this session
		-- wrote them. Never calls SetCVar itself.
		local function wrote(name)
			for _, w in ipairs(lastCVarWrites) do
				if w.name == name then return 'yes' end
			end
			return 'no'
		end
		say(('CPEQ cvars: emu=%s(want=%s,wrote=%s) ypos=%s(want=%s,wrote=%s)')
			:format(cvarText('GamePadCursorCenteredEmulation'), WANT_CENTER_EMULATION,
				wrote('GamePadCursorCenteredEmulation'),
				cvarText('CursorCenteredYPos'), WANT_CROSSHAIR_Y,
				wrote('CursorCenteredYPos')) .. ' ' .. cvarDriftBody())
	else
		say('CPEQ: /cpeq spell <name|id> | item | reset | status | macros (read-only)'
			.. ' | next (alias cycle) | candidates | diag | cvars |'
			.. ' anchor cursor|target | target | castmode soft|aim | extra auto|on|off |'
			.. ' bind pad4|alt|off (saved bindings stay read-only) |'
			.. ' icon on|off | xhair on|off | y <0.01..0.99>')
	end
end

-- Movement can cross the radius without firing a zone event. Poll only
-- while there are associated items, and reuse the event-driven bag snapshot.
local function startProximityTicker()
	local timer = rawget(_G, 'C_Timer')
	if not (timer and type(timer.NewTicker) == 'function') then return end
	timer.NewTicker(2, function()
		if inCombat() or candidateActive or db.mode ~= 'item' then return end
		for _, c in ipairs(db.candidates) do
			if c.kind ~= 'item' then break end
			if c.meta.questID then
				collectCandidates()
				local best = bestAutoItem()
				if currentItem ~= (best and best.key) or (best and currentSource ~= best.meta.source) then
					stampCurrent()
					refreshIcon()
				end
				break
			end
		end
	end)
end

-- Everything that reads db runs here, ONCE, from our own ADDON_LOADED -- i.e.
-- only after adoptSaved() has merged the SavedVariables (the client loads them
-- after this file's scope ran). The file scope itself only registers events.
local initialized = false
local function initOnce()
	if initialized then return end
	initialized = true
	adoptSaved()
	collectCandidates()
	startProximityTicker()
	ensureButton()
	applyTargetingCVars()
	-- Global helper macros (create only when absent; no bindings are written).
	ensureMacros()
	-- Crosshair: share ConsolePort_SoftTip's frame when it is already loaded,
	-- otherwise build and own our own (previous behavior). A SoftTip that loads
	-- later is picked up by the ADDON_LOADED handler below.
	if softTipApi() then adoptShared() end
	initCrosshair()
	if db.xhair == false then setCrosshairEnabled(false) end
	-- Icon overlay last: it needs currentItem/mode from the initial stamp.
	refreshIcon()
end

-- 0.11.1 -- EVENT REGISTRATION GUARD ---------------------------------------
-- Same pattern as ConsolePort_SoftTip's EventValid/RegisterEventSafe, copied
-- into this file on purpose (these addons share no module).
--
-- Registration runs at FILE SCOPE, not inside our own ADDON_LOADED: a handler
-- can only ever fire for events registered before the client fires them, and
-- ADDON_LOADED fires right after this file's scope. A throw here would
-- therefore abort file scope -- the event list would stop mid-way and
-- initOnce() (button, icon, candidate scan) would never run. One event name
-- this client does not know must cost exactly that one event.

-- A "secret" (restricted) value cannot be compared; treat it as unknown and
-- let RegisterEvent itself decide.
local function Secret(value)
	local isSecret = rawget(_G, 'issecretvalue')
	if type(isSecret) ~= 'function' then return false end
	local ok, secret = pcall(isSecret, value)
	return ok and secret == true
end

local function EventValid(event)
	local ok, api = pcall(function()
		return C_EventUtils and C_EventUtils.IsEventValid
	end)
	if not ok or not api then return true end
	local ok2, valid = pcall(api, event)
	if not ok2 or valid == nil then return true end
	if Secret(valid) then return true end
	return valid ~= false
end

-- Returns false and bumps eventsSkipped instead of throwing. The pcall covers
-- the method lookup too, so even a frame without RegisterEvent cannot throw
-- from file scope.
local function RegisterEventSafe(f, event)
	if not EventValid(event) then
		eventsSkipped = eventsSkipped + 1
		return false
	end
	local ok = pcall(function() return f.RegisterEvent(f, event) end)
	if not ok then
		eventsSkipped = eventsSkipped + 1
		return false
	end
	return true
end

local function ensureEvents()
	if events then return events end
	events = CreateFrame('Frame', 'CPEQEvents')
	RegisterEventSafe(events, 'PLAYER_LOGIN')
	RegisterEventSafe(events, 'QUEST_LOG_UPDATE')
	RegisterEventSafe(events, 'PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED')
	RegisterEventSafe(events, 'QUEST_ACCEPTED')
	RegisterEventSafe(events, 'QUEST_TURNED_IN')
	RegisterEventSafe(events, 'ADDON_LOADED')
	RegisterEventSafe(events, 'ZONE_CHANGED')
	RegisterEventSafe(events, 'ZONE_CHANGED_INDOORS')
	RegisterEventSafe(events, 'ZONE_CHANGED_NEW_AREA')
	RegisterEventSafe(events, 'PLAYER_REGEN_ENABLED')
	RegisterEventSafe(events, 'ACTIONBAR_UPDATE_STATE')
	RegisterEventSafe(events, 'SPELLS_CHANGED')
	RegisterEventSafe(events, 'PLAYER_ENTERING_WORLD')
	-- 0.10.0 auto-candidate refresh. QUEST_LOG_UPDATE is kept (it was already
	-- here) but the watch/spell/action/bag paths below are the precise ones;
	-- every one of them only re-reads read-only client APIs.
	RegisterEventSafe(events, 'QUEST_WATCH_LIST_CHANGED')
	RegisterEventSafe(events, 'QUEST_WATCH_UPDATE')
	RegisterEventSafe(events, 'QUEST_DATA_LOAD_RESULT')
	RegisterEventSafe(events, 'UNIT_QUEST_LOG_CHANGED')
	RegisterEventSafe(events, 'ACTIONBAR_SLOT_CHANGED')
	RegisterEventSafe(events, 'BAG_UPDATE_DELAYED')
	RegisterEventSafe(events, 'ITEM_DATA_LOAD_RESULT')
	RegisterEventSafe(events, 'UPDATE_BINDINGS')
	RegisterEventSafe(events, 'UPDATE_EXTRA_ACTIONBAR')
	RegisterEventSafe(events, 'PLAYER_MOUNT_DISPLAY_CHANGED')
	-- Soft-target events for the merged crosshair. Reused on OUR event frame;
	-- no second (unnamed) event frame is created for the crosshair.
	RegisterEventSafe(events, 'PLAYER_SOFT_ENEMY_CHANGED')
	RegisterEventSafe(events, 'PLAYER_SOFT_INTERACT_CHANGED')
	-- 0.11.3 (P7): re-assert the two approved CVars when ConsolePort (or any
	-- other writer) changes them. Reuses this same event frame; no new frame.
	RegisterEventSafe(events, 'CVAR_UPDATE')
	RegisterEventSafe(events, 'BAG_UPDATE_COOLDOWN')
	RegisterEventSafe(events, 'SPELL_UPDATE_COOLDOWN')
	RegisterEventSafe(events, 'ACTIONBAR_UPDATE_COOLDOWN')
	RegisterEventSafe(events, 'ACTIONBAR_UPDATE_USABLE')
	local bagRefreshEvents = {
		BAG_UPDATE_DELAYED = true, PLAYER_LOGIN = true, PLAYER_ENTERING_WORLD = true,
		PLAYER_REGEN_ENABLED = true, QUEST_LOG_UPDATE = true, QUEST_ACCEPTED = true,
		QUEST_TURNED_IN = true, QUEST_WATCH_LIST_CHANGED = true, QUEST_WATCH_UPDATE = true,
		QUEST_DATA_LOAD_RESULT = true, UNIT_QUEST_LOG_CHANGED = true,
	}
	local function handleEvent(_, event, arg1, arg2)
		if event == 'PLAYER_MOUNT_DISPLAY_CHANGED' then
			lootRefresh.queueSmartCrossbarRefresh()
			return
		end
		if event == 'PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED' then
			local manager = rawget(_G, 'ConsolePortBarManager')
			if manager and manager.SetSmartCrossbarPresentation then manager:RefreshCrossbarPresentation() end
			return
		end
		if event == 'ITEM_DATA_LOAD_RESULT' then
			local itemID = isPositiveInt(arg1)
			if itemID then lootRefresh.requested[itemID] = nil end
			if not (itemID and bagQuestItems and bagQuestItems.carried[itemID]
				and readable(arg2) and arg2 == true) then return end
			bagQuestItems = nil
		end
		if bagRefreshEvents[event] then bagQuestItems = nil end
		if event == 'BAG_UPDATE_COOLDOWN' or event == 'SPELL_UPDATE_COOLDOWN'
			or event == 'ACTIONBAR_UPDATE_USABLE'
			or event == 'ACTIONBAR_UPDATE_COOLDOWN' then
			local manager = rawget(_G, 'ConsolePortBarManager')
			if manager and manager.SetSmartCrossbarPresentation then
				manager:RefreshCrossbarPresentation()
			else
				refreshIconCooldown()
			end
			return
		end
		if event == 'PLAYER_SOFT_ENEMY_CHANGED'
			or event == 'PLAYER_SOFT_INTERACT_CHANGED' then
			-- Soft-target readiness is independent of the crosshair setting.
			local manager = rawget(_G, 'ConsolePortBarManager')
			if manager and manager.SetSmartCrossbarPresentation then
				manager:RefreshCrossbarPresentation()
			end
			if db.xhair == false then return end
			handleCrosshairReaction(event == 'PLAYER_SOFT_ENEMY_CHANGED'
				and 'softenemy' or 'softinteract')
			return
		end
		if event == 'CVAR_UPDATE' then
			-- arg1 is the CVar that changed. Only our two approved keys are
			-- ever re-asserted; everything else is ignored (P7).
			handleCVarDrift(arg1)
			return
		end
		if event == 'ADDON_LOADED' then
			-- Our own ADDON_LOADED is where the SavedVariables (loaded by the
			-- client AFTER this file's scope ran) are adopted and where every
			-- db-reading initializer runs -- see initOnce(). It is idempotent:
			-- a second call only re-runs the branches below.
			if arg1 == ADDON_NAME then initOnce() end
			-- Any ADDON_LOADED may be the moment ConsolePort_SoftTip appears
			-- after us. Adopt its crosshair then, so load order does not matter.
			if not usingShared and softTipApi() then
				adoptShared()
				if db.xhair == false then setCrosshairEnabled(false) end
			end
			-- Keep optional addon presence diagnostic-only.
			if arg1 == 'ExtraQuestButton' then
				eqbLoaded = true
			elseif arg1 == 'ConsolePort' or arg1 == 'ConsolePort_Bar' then
				-- Slot frames may only exist after ConsolePort finishes loading.
				refreshIcon()
			end
			return
		end
		if event == 'ACTIONBAR_UPDATE_STATE' or event == 'SPELLS_CHANGED'
			or event == 'PLAYER_ENTERING_WORLD' or event == 'ACTIONBAR_SLOT_CHANGED'
			or event == 'UPDATE_EXTRA_ACTIONBAR' or event == 'UPDATE_BINDINGS' then
			local previousBest = bestAutoItem()
			local applied = refreshCandidates()
			local best = bestAutoItem()
			if not applied and (event == 'UPDATE_EXTRA_ACTIONBAR' or event == 'PLAYER_ENTERING_WORLD'
				or (previousBest and previousBest.key) ~= (best and best.key)
				or (previousBest and previousBest.meta.source) ~= (best and best.meta.source)) then
				if inCombat() then pending = true
				else stampCurrent() end
			end
			refreshIcon()
			-- 0.11.0: the extra bar coming up/down changes which key we may
			-- borrow and the player may have re-bound Y. Re-run UpdateBinding
			-- (deferred in combat via pendingBind).
			if event == 'UPDATE_BINDINGS' then
				-- 0.11.2 (P4): one frame later than ConsolePort's own
				-- re-claim, so the key contest is not decided in its favour.
				deferUpdateBinding()
			elseif event == 'UPDATE_EXTRA_ACTIONBAR'
				or event == 'PLAYER_ENTERING_WORLD' then
				updateBinding()
			end
			return
		end
		if event == 'PLAYER_REGEN_ENABLED' then
			-- Re-apply deferred targeting CVars before clearing `pending`.
			applyTargetingCVars()
			ensureButton()
			applyWiring()
			refreshCandidates()
			if button then button:SetAttribute('step', 1) end
			stampCurrent()
			refreshIcon()
			-- Deferred (in-combat) snippet / state driver update: the offline
			-- equivalent of ExtraQuestButton's
			-- `addon:DeferMethod(self, 'UpdateBinding')`.
			updateBinding()
			pending = false
			return
		end
		if event == 'PLAYER_LOGIN' then
			-- Re-assert after a fresh login in case load order differs.
			applyTargetingCVars()
			ensureMacros()
			refreshCandidates()
			refreshItemMacro()
			refreshIcon()
			updateBinding()
			return
		end
		-- Quest / bag / watch changes: re-read read-only candidate sources and
		-- the quest item out of combat only. No binding or setting is touched.
		if not refreshCandidates() then
			if inCombat() then pending = true else stampCurrent() end
		end
		refreshIcon()
	end

	-- Existing event dispatch is pcall-guarded (no global error handler is
	-- replaced): a failure is posted to chat so it is visible without a taint
	-- trace.
	events:SetScript('OnEvent', function(frame, event, arg1, arg2)
		local ok, err = pcall(handleEvent, frame, event, arg1, arg2)
		if not ok then
			say('CPEQ: event ' .. tostring(event) .. ' failed: ' .. tostring(err))
		end
	end)
end

-- The event frame is the only thing that has to exist before our own
-- ADDON_LOADED fires; initOnce() (see above) does the db-reading work from
-- that handler, once the client has loaded the SavedVariables.
-- KEPT AT FILE SCOPE, deliberately NOT inside the ADDON_LOADED handler: the
-- handler cannot run before this file has registered ADDON_LOADED. Every
-- registration goes through RegisterEventSafe() (0.11.1) precisely because
-- a throw here would abort file scope and initOnce() would never be reached.
ensureEvents()

M.PRE = PRE
-- 0.11.0 secure attribute snippet (test handle): the raw template with its
-- resolved binding command, configured key, and Layers availability. It is stamped into the button's
-- '_onattributechanged' attribute by updateBinding().
M.AttributeHandler = ATTRIBUTE_HANDLER
M.GetStateDriver = function() return lastDriver end
M.GetFallback = function() return fallback end
M.GetActionId = function() return actionId end
M.IsUseAction = function() return useAction end
M.ResolveExtraActionId = resolveExtraActionId
M.GetDebugClicks = debugClicksText
M.EnsureButton = ensureButton
M.SetSpell = setSpell
M.RefreshItemMacro = refreshItemMacro
M.GetButton = function() return button end
M.GetDB = function() return db end
M.GetHeader = function() return header end
M.GetItemSource = function() return currentSource end
M.SetInCombat = function(v) inCombatOverride = v end
M.ResetStep = resetStep
M.IsPending = function() return pending end
-- 0.11.2 (P4): the in-combat UPDATE_BINDINGS defer is observable without
-- running a state driver.
M.IsPendingBind = function() return pendingBind end
M.slash = slash
M.Diag = diag
M.SetAnchor = setAnchor
M.SetCastMode = setCastMode
M.GetCastMode = castModeName
M.ApplyCVars = applyTargetingCVars
M.GetCVarWrites = function() return lastCVarWrites end
-- Auto candidate test handles (0.10.0; read-only discovery, CPEQDB storage).
M.CollectCandidates = collectCandidates
M.GetCandidates = function() return db.candidates end
M.GetCandidateIndex = function() return db.candidateIndex end
M.GetCandidate = indexedCandidate
M.IsCandidateActive = function() return candidateActive end
M.NextCandidate = nextCandidate
M.CandidateLabel = candidateLabel
-- Global macro test handles (create-only, read-only reporting).
M.EnsureMacros = ensureMacros
M.GetMacroStatus = macroStatusText
M.GetMacroDefs = function() return MACRO_DEFS end
M.MacroSummary = macroSummary
-- Crosshair test handles (merged child addon).
M.InitCrosshair = initCrosshair
M.GetCrosshair = function() return crosshairFrame end
M.SetCrosshairEnabled = setCrosshairEnabled
M.SetCrosshairY = setCrosshairY
-- 읽기 전용 공개 스냅샷. 읽을 수 없는 값은 빠지며 프레임은 반환하지 않는다.
do
	local function checked(v)
		local ok, allowed = pcall(readable, v)
		return ok and allowed
	end
	local function scalar(v)
		if not checked(v) then return nil end
		local t = type(v)
		if t == 'boolean' or t == 'number' or t == 'string' then return v end
	end
	local function method(obj, name, arg)
		if not checked(obj) then return nil end
		local ok, value, relative = pcall(function()
			if arg == nil then return obj[name](obj) end
			return obj[name](obj, arg)
		end)
		if ok then return value, relative end
	end
	local function binding(key, effective)
		local v = safeCall(rawget(_G, 'GetBindingAction'), key, effective)
		if checked(v) and type(v) == 'string' then return v end
	end
	M.GetIconSnapshot = function()
		local point, relative = method(iconOverlay, 'GetPoint', 1)
		local function frameName(frame)
			if not checked(frame) then return nil end
			if type(frame) == 'string' then return frame end
			return scalar(method(frame, 'GetName'))
		end
		local shown = scalar(method(iconOverlay, 'IsShown'))
		local visible = scalar(method(iconOverlay, 'IsVisible'))
		local reason = iconHideReason
		if not reason then
			if not iconOverlay then reason = 'not-initialized'
			elseif shown == false then reason = 'overlay-not-shown'
			elseif visible == false then reason = 'overlay-not-visible'
			elseif visible == true then reason = 'none'
			else reason = 'unknown' end
		end
		local candidate = indexedCandidate()
		local key = appliedBindingKey or (db.bindParent ~= 'off' and db.bindParent or nil)
		return {
			version = M.Version, iconEnabled = db.icon, refreshPending = pending,
			anchor = frameName(relative), anchorPoint = scalar(point),
			slot = iconSlotName, slotSource = iconSlotSource, source = iconSource,
			texture = scalar(method(iconTexture, 'GetTexture')), hideReason = reason,
			slotShown = scalar(method(iconSlot, 'IsShown')),
			slotVisible = scalar(method(iconSlot, 'IsVisible')),
			slotStrata = scalar(method(iconSlot, 'GetFrameStrata')),
			slotLevel = scalar(method(iconSlot, 'GetFrameLevel')),
			slotEffectiveAlpha = scalar(method(iconSlot, 'GetEffectiveAlpha')),
			overlayShown = shown, overlayVisible = visible,
			overlayStrata = scalar(method(iconOverlay, 'GetFrameStrata')),
			overlayLevel = scalar(method(iconOverlay, 'GetFrameLevel')),
			overlayEffectiveAlpha = scalar(method(iconOverlay, 'GetEffectiveAlpha')),
			candidate = candidate and candidate.key, candidateActive = candidateActive,
			candidateAutoEligible = candidate and candidate.meta and scalar(candidate.meta.autoEligible),
			candidateAutoReason = candidate and candidate.meta and scalar(candidate.meta.autoReason),
			appliedCandidate = appliedCandidate,
			appliedItem = scalar(method(button, 'GetAttribute', 'item')),
			appliedSpell = scalar(method(button, 'GetAttribute', 'spell')),
			appliedAction = scalar(method(button, 'GetAttribute', 'action')),
			buttonType = scalar(method(button, 'GetAttribute', 'type')),
			buttonShown = scalar(method(button, 'IsShown')),
			buttonVisible = scalar(method(button, 'IsVisible')),
			driver = lastDriver, driverState = scalar(method(button, 'GetAttribute', 'state-visible')),
			bindingKey = key, appliedBindingKey = appliedBindingKey, bindingPending = pendingBind,
			bindingBase = key and binding(key, false), bindingEffective = key and binding(key, true),
		}
	end
end

-- Crossbar icon overlay test handles.
M.RefreshIcon = refreshIcon
M.GetIconOverlay = function() return iconOverlay end
M.GetIconState = function()
	return iconSlotName, iconSource, iconTextureID, iconSlotSource
end

-- Bindings.xml: WoW 키 설정에 표시할 이름. 기본 키는 지정하지 않는다.
_G.BINDING_HEADER_CPEQ_SMART_EXTRA_BUTTON = 'ConsolePort SmartExtraButton'
_G.BINDING_NAME_CPEQ_NEXT_CANDIDATE = GetLocale and GetLocale() == 'koKR'
	and '다음 후보 선택' or 'Select Next Candidate'

_G.SLASH_CPEQ1 = '/cpeq'
_G.SLASH_CPSMART1 = '/cpsmart'
_G.SLASH_CPSMART2 = '/cpsb'
_G.SlashCmdList = _G.SlashCmdList or {}
_G.SlashCmdList.CPEQ = slash
_G.SlashCmdList.CPSMART = slash

return M
