-- Presentation module (0.13.0 split): CPEQButton/header frames, payload
-- provider + readers, refreshIcon, ConsolePort_Bar seam client calls,
-- mount queue, crossbar Y icon overlay.
local ns = select(2, ...)
if type(ns) ~= 'table' then ns = rawget(_G, 'ConsolePortExtraSmartNS') end
if type(ns) ~= 'table' then ns = {} end
_G.ConsolePortExtraSmartNS = ns
if type(ns.S) ~= 'table' then ns.S = { db = {}, lootRefresh = { requested = {} } } end
local S = ns.S
local M = ns.M or {}
if ns.M == nil then ns.M = M end
local db = S.db
local lootRefresh = S.lootRefresh
local say = ns.Core.say
local inCombat = ns.Core.inCombat
local readable = ns.Core.readable
local safeCall = ns.Core.safeCall
local hasNativeExtraAction = ns.Candidates.hasNativeExtraAction
local resolveExtraActionId = ns.Core.resolveExtraActionId
local BUTTON_NAME = ns.Core.BUTTON_NAME
local PRE = ns.Core.PRE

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

-- CROSSBAR Y-SLOT ICON OVERLAY                                                 --
--------------------------------------------------------------------------------
-- Shows what the Y (PAD4) press will actually run, anchored to the frame that
-- owns that action. Retail ConsolePort_Bar's visible PAD4 Group (Crossbar)
-- or unmodified Cluster S.button takes precedence over the sources below.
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
-- ConsolePortGamepadBar*Slot* S.fallback list is gone with this: those frames do
-- not exist on Retail, so the S.fallback only ever reported a name the overlay
-- could not anchor to.
--
-- TOOLTIP EXCEPTION: the earlier "never create a GameTooltip" rule was about
-- SoftTip OWNERSHIP (ConsolePort already owns the soft-target tooltip). Here we
-- deliberately use BLIZZARD'S EXISTING GLOBAL GameTooltip for this overlay --
-- we never create a tooltip frame and only show/hide the shared one on hover.
-- This is intended and does not duplicate the SoftTip tooltip.
local iconOverlay
local iconTexture, iconKeyText
local iconAnchor, iconAnchorTicker
local iconSlot, iconHideReason
local iconPayloadID
local iconCooldown, iconCooldownActionID
local cooldownKind, cooldownID, cooldownStart, cooldownDuration, cooldownRate

-- Actionbar.lua Action -> Widget, in the retail bar names (39-53). Each entry
-- is { action pattern, widget format }; the capture is the S.button number.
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
-- Our own S.button and the overlay itself are never anchors for themselves.
local function slotFromPad4()
	local actions = {}
	local parent = (db.bindParent and db.bindParent ~= 'off')
		and db.bindParent or 'PAD4'
	local getter = rawget(_G, 'GetBindingKey')
	if type(getter) == 'function' then
		local ok, key = pcall(getter, parent)
		if ok and type(key) == 'string' then
			local a = S.readBindingAction(key)
			if a then actions[#actions + 1] = a end
		end
	end
	local direct = S.readBindingAction(parent)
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
	return S.appliedBindingKey == 'PAD4' and S.button:GetAttribute('state-visible') == 'hide'
		and hasNativeExtraAction()
		and (S.iconSource ~= 'extra' or resolveExtraActionId() ~= iconPayloadID)
end

local function showIconTooltip(owner)
	local tip = rawget(_G, 'GameTooltip')
	if not owner or not owner:IsShown() or not tip then return end
	local setter, id = nil, iconPayloadID
	if staleAfterNativeHandoff() then
		hideIconTooltip(owner)
		return
	end
	if S.iconSource == 'item' then
		setter = tip.SetItemByID
	elseif S.iconSource == 'spell' then
		setter = tip.SetSpellByID
	elseif S.iconSource == 'extra' then
		setter = tip.SetAction
	end
	local fallback = S.iconSource == 'extra' and type(tip.SetText) == 'function'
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
			if not known(texture) or not known(S.iconTextureID) or texture ~= S.iconTextureID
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
	if not db.icon or not iconTexture or not S.iconOverlay:IsVisible() then clearIconCooldown(); return end
	local kind, id = S.iconSource, iconPayloadID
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
		if S.iconOverlay then S.iconOverlay:Hide() end
		return false
	end
	local name, slot, source = findIconSlot()
	S.iconSlotName, S.iconSlotSource, iconSlot = name, source, slot
	if not slot then
		iconHideReason = 'no-slot'
		if S.iconOverlay then S.iconOverlay:Hide() end
		return false
	end
	if not S.iconOverlay then
		if not CreateFrame then iconHideReason = 'no-overlay'; return false end
		iconOverlay = CreateFrame('Frame', 'CPEQIconOverlay', UIParent)
		S.iconOverlay = iconOverlay
		S.iconOverlay:SetSize(32, 32)
		if S.iconOverlay.SetFrameStrata then S.iconOverlay:SetFrameStrata('MEDIUM') end
		-- Mouse hover (including ConsolePort's free cursor) must not steal clicks.
		if S.iconOverlay.SetMouseMotionEnabled and S.iconOverlay.SetMouseClickEnabled then
			S.iconOverlay:SetMouseMotionEnabled(true)
			S.iconOverlay:SetMouseClickEnabled(false)
		elseif S.iconOverlay.EnableMouse then
			S.iconOverlay:EnableMouse(true)
		end
		if S.iconOverlay.CreateTexture then
			iconTexture = S.iconOverlay:CreateTexture(nil, 'ARTWORK')
			iconTexture:SetAllPoints(S.iconOverlay)
		end
		if S.iconOverlay.CreateFontString then
			iconKeyText = S.iconOverlay:CreateFontString(nil, 'OVERLAY')
			if iconKeyText then
				iconKeyText:SetPoint('BOTTOMRIGHT', S.iconOverlay, 'BOTTOMRIGHT', 2, -2)
				iconKeyText:SetText('Y')
			end
		end
		S.iconOverlay:SetScript('OnEnter', showIconTooltip)
		S.iconOverlay:SetScript('OnLeave', hideIconTooltip)
		-- Native swipe only: preserve the icon size, label and click-through hover.
		iconCooldown = CreateFrame('Cooldown', nil, S.iconOverlay, 'CooldownFrameTemplate')
		iconCooldown:SetAllPoints(S.iconOverlay)
		iconCooldown:EnableMouse(false)
		iconCooldown:SetDrawEdge(false)
		iconCooldown:SetHideCountdownNumbers(true)
		iconCooldown:SetScript('OnCooldownDone', function(self) self:Hide() end)
		iconCooldown:Hide()
		S.iconOverlay:SetScript('OnHide', function(self)
			clearIconCooldown()
			hideIconTooltip(self)
		end)
	end
	if iconAnchor ~= slot then
		hideIconTooltip(S.iconOverlay)
		S.iconOverlay:ClearAllPoints()
		S.iconOverlay:SetPoint('CENTER', slot, 'CENTER')
		iconAnchor = slot
	end
	return true
end

-- Refresh the overlay texture + source. OUT OF COMBAT only: the overlay is an
-- insecure frame anchored to a secure ConsolePort slot, so we do not re-anchor
-- in combat. Icons therefore update after combat ends.
-- Seam payload readers live on lootRefresh (not top-level locals):
-- the merged chunk is at Lua's 200-local limit (see snapshot block).
function lootRefresh.readAppliedIconPayload()
	local src, id, tex
	-- Match PRE's applied branch, even when both mirrors are present. A missing
	-- texture hides this payload; it never makes another payload executable.
	if S.button and S.button:GetAttribute('useAction') then
		src, id = 'extra', S.button:GetAttribute('action')
		if id == resolveExtraActionId() then tex = extraActionTexture() end
	elseif S.button and S.button:GetAttribute('mode') == 'spell' then
		src, id = 'spell', tonumber(S.button:GetAttribute('spell'))
		tex = spellTexture(id)
	elseif S.button then
		local item = S.button:GetAttribute('item')
		src, id = 'item', tonumber(tostring(item or ''):match('(%d+)'))
		if id then tex = itemTexture(item) end
	end
	return src, id, tex
end

-- Smart owns execution; ConsolePort owns presentation in this mode.
function lootRefresh.questArea.readApplied(itemID)
	local proof = lootRefresh.questArea.applied
	if not proof or proof.id ~= itemID or lootRefresh.questArea.byItem[itemID] ~= proof.questID then return end
	local item = safeCall(S.button.GetAttribute, S.button, 'item')
	local mode = safeCall(S.button.GetAttribute, S.button, 'mode')
	local action = safeCall(S.button.GetAttribute, S.button, 'useAction')
	if readable(item) and item == 'item:' .. itemID and readable(mode) and mode == 'item'
		and readable(action) and action == false then return proof.questID end
end

-- Soft press-1 body, cached per verb+subject (pure strings; the provider
-- runs on every crossbar refresh, so avoid rebuilding the concat each time).
local softBodyCacheKey, softBodyCacheVal
local function softMacroText(verb, subject)
	local key = verb .. '\0' .. subject
	if softBodyCacheKey ~= key then
		softBodyCacheKey = key
		softBodyCacheVal = table.concat({
			verb .. '[@target,harm,exists,nodead] ' .. subject,
			verb .. '[@softenemy,exists,harm,nodead] ' .. subject,
			verb .. '[@softinteract,exists] ' .. subject,
			verb .. subject,
		}, '\n')
	end
	return softBodyCacheVal
end

function lootRefresh.readSmartCrossbarPayload()
	if db.enabled == false or not db.icon or db.bindParent ~= 'PAD4' or S.appliedBindingKey ~= 'PAD4'
		or not S.button or not S.button:IsVisible() then return end
	local visibility = safeCall(S.button.GetAttribute, S.button, 'state-visible')
	if (issecretvalue and issecretvalue(visibility)) or (canaccessvalue and not canaccessvalue(visibility))
		or visibility == 'hide' then return end
	local action = safeCall(S.button.GetAttribute, S.button, 'useAction')
	local mode = safeCall(S.button.GetAttribute, S.button, 'mode')
	if not readable(action) or not readable(mode) then return end
	local payload = safeCall(S.button.GetAttribute, S.button, action and 'action' or mode == 'spell' and 'spell' or 'item')
	if not readable(payload) then return end
	local kind, id, texture = lootRefresh.readAppliedIconPayload()
	if kind == 'extra' then kind = 'action' end
	if (kind ~= 'item' and kind ~= 'spell') or not id or not texture then return kind, id, texture end

	-- PRE overwrites macrotext and then advances step; read the next body.
	local ok, step = pcall(S.button.GetAttribute, S.button, 'step')
	if not ok or (issecretvalue and issecretvalue(step)) or (canaccessvalue and not canaccessvalue(step)) then
		return kind, id, texture, 'unknown'
	end
	step = step or 1
	if step ~= 1 and step ~= 2 then return kind, id, texture, 'unknown' end
	local item = kind == 'item'
	if item then
		local secondary = safeCall(S.button.GetAttribute, S.button, 'hasSecondary')
		if not readable(secondary) or secondary ~= false then return kind, id, texture, 'unknown' end
	end
	local macro = safeCall(S.button.GetAttribute, S.button, (item and 'macroItem' or 'macroSpell') .. step)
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
	elseif macro == softMacroText(verb, subject) then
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
	if S.iconOverlay then hideIconTooltip(S.iconOverlay); S.iconOverlay:Hide() end
	clearIconCooldown()
	local _, widget = slotFromRetailConsolePort()
	if hasSeam then
		manager:SetSmartCrossbarPresentation(widget, lootRefresh.readSmartCrossbarPayload)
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
	if db.enabled == false then
		clearIconCooldown()
		if S.iconOverlay then hideIconTooltip(S.iconOverlay); S.iconOverlay:Hide() end
		return false
	end
	if not db.icon then clearIconCooldown() end
	if inCombat() then
		if staleAfterNativeHandoff() then hideIconTooltip(S.iconOverlay) end
		-- Native extra action can change independently of our deferred icon.
		if S.iconSource == 'extra' then iconCooldownActionID = nil; clearIconCooldown() end
		S.pending = true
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
				elseif db.bindParent ~= 'ALT-PAD4' and isRetailConsolePortY(S.iconSlotName) then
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
		S.iconSource, S.iconTextureID, iconPayloadID = 'none', nil, nil
		iconCooldownActionID = nil
		return false
	end

	local src, id, tex = lootRefresh.readAppliedIconPayload()

	if tex then
		if src ~= S.iconSource or id ~= iconPayloadID then hideIconTooltip(S.iconOverlay) end
		iconHideReason = not iconTexture and 'no-texture-region' or nil
		S.iconSource, S.iconTextureID, iconPayloadID = src, tex, id
		iconCooldownActionID = (src == 'extra') and id or nil
		if iconTexture then iconTexture:SetTexture(tex) end
		S.iconOverlay:Show()
		if iconTexture then refreshIconCooldown() else clearIconCooldown() end
	else
		clearIconCooldown()
		iconCooldownActionID = nil
		iconHideReason = 'no-texture'
		S.iconSource, S.iconTextureID, iconPayloadID = 'none', nil, nil
		if iconTexture then iconTexture:SetTexture(nil) end
		S.iconOverlay:Hide()
	end
	return true
end

local function applyWiring()
	if not S.button then return end
	if not S.wrapped and SecureHandlerWrapScript then
		SecureHandlerWrapScript(S.button, 'OnClick', S.header, PRE)
		S.wrapped = true
	end
end

local function ensureButton()
	if S.button then return S.button end
	if inCombat() then S.pending = true; return nil end
	if not S.header then
		S.header = CreateFrame('Frame', 'CPEQHeader', nil, 'SecureHandlerBaseTemplate')
	end
	S.button = CreateFrame('Button', BUTTON_NAME, UIParent,
		'SecureActionButtonTemplate,SecureHandlerBaseTemplate,'
		.. 'SecureHandlerStateTemplate,SecureHandlerAttributeTemplate')
	-- 12.1.7 secrets: template OnLoad registers CPEQButton with Blizzard's
	-- action dispatchers (upstream CP purgeFromDispatchers pattern). Its
	-- OnEvent -> Update -> SetCooldown path rejects secret cooldown values
	-- on this addon-created secure button; Smart updates CPEQButton itself,
	-- so remove it from both dispatchers and block re-registration.
	if ActionBarActionEventsFrame and ActionBarActionEventsFrame.frames then
		ActionBarActionEventsFrame.frames[S.button] = nil
	end
	if ActionBarButtonEventsFrame and ActionBarButtonEventsFrame.frames then
		local frames = ActionBarButtonEventsFrame.frames
		frames[S.button] = nil
		for i = #frames, 1, -1 do
			if frames[i] == S.button then table.remove(frames, i) end
		end
	end
	S.button.eventsRegistered = true
	-- 0.11.0: SecureHandlerAttributeTemplate is REQUIRED -- without it the
	-- '_onattributechanged' ATTRIBUTE_HANDLER snippet is never executed.
	-- SecureHandlerStateTemplate matches the ExtraQuestButton template list and
	-- backs the 'visible' state driver. LeftButtonUp only: one click per press.
	-- Registering AnyUp (or both Down/Up) can deliver two clicks or none
	-- depending on the input path.
	S.button:RegisterForClicks('LeftButtonUp')
	if S.button.HookScript then
		S.button:HookScript('OnShow', lootRefresh.queueSmartCrossbarRefresh)
		S.button:HookScript('OnHide', lootRefresh.queueSmartCrossbarRefresh)
	end
	-- ActionButtonUseKeyDown과 무관하게 이 버튼은 키를 뗄 때만 실행한다.
	S.button:SetAttribute('useOnKeyDown', false)
	-- The S.button is the binding target while it is shown. Since 0.11.0 the
	-- ATTRIBUTE_HANDLER snippet may hide it (extra action bar up / pet battle /
	-- nothing to run) and releases the key, so "hidden" is
	-- now a deliberate state and no longer a broken binding. When the snippet is
	-- switched off (`/cpsmart bind off`) the S.button is kept shown as before.
	-- There is no texture/anchor, so "shown" costs nothing on screen; do NOT
	-- replace this with SetAlpha(0) + Hide.
	if S.button.Enable then pcall(S.button.Enable, S.button) end
	if S.button.Show then pcall(S.button.Show, S.button) end
	S.button:SetAttribute('type', 'macro')
	S.button:SetAttribute('step', 1)
	S.button:SetAttribute('mode', db.mode or 'item')
	applyWiring()
	ns.Actions.stampCurrent()
	-- Snippet + state driver last: ns.Actions.stampCurrent() has already filled the
	-- item/spell attributes, so the first 'state-visible' evaluation sees the
	-- real state and registers the key.
	ns.Actions.updateBinding()
	if S.lastSnippet == nil and S.button.Show then pcall(S.button.Show, S.button) end
	S.pending = false
	S.pendingBind = false
	return S.button
end

-- All set* apply functions below are the SINGLE apply path for a setting:
-- slash handlers and CP registry callbacks both go through them (the CP
-- path passes quiet=true; the combat deferral/S.pending behavior inside is
-- identical). Callbacks must NEVER stamp secure attributes directly.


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
		local point, relative = method(S.iconOverlay, 'GetPoint', 1)
		local function frameName(frame)
			if not checked(frame) then return nil end
			if type(frame) == 'string' then return frame end
			return scalar(method(frame, 'GetName'))
		end
		local shown = scalar(method(S.iconOverlay, 'IsShown'))
		local visible = scalar(method(S.iconOverlay, 'IsVisible'))
		local reason = iconHideReason
		if not reason then
			if not S.iconOverlay then reason = 'not-initialized'
			elseif shown == false then reason = 'overlay-not-shown'
			elseif visible == false then reason = 'overlay-not-visible'
			elseif visible == true then reason = 'none'
			else reason = 'unknown' end
		end
		local candidate = ns.Candidates.indexedCandidate()
		local key = S.appliedBindingKey or (db.bindParent ~= 'off' and db.bindParent or nil)
		return {
			version = M.Version, iconEnabled = db.icon, refreshPending = S.pending,
			anchor = frameName(relative), anchorPoint = scalar(point),
			slot = S.iconSlotName, slotSource = S.iconSlotSource, source = S.iconSource,
			texture = scalar(method(iconTexture, 'GetTexture')), hideReason = reason,
			slotShown = scalar(method(iconSlot, 'IsShown')),
			slotVisible = scalar(method(iconSlot, 'IsVisible')),
			slotStrata = scalar(method(iconSlot, 'GetFrameStrata')),
			slotLevel = scalar(method(iconSlot, 'GetFrameLevel')),
			slotEffectiveAlpha = scalar(method(iconSlot, 'GetEffectiveAlpha')),
			overlayShown = shown, overlayVisible = visible,
			overlayStrata = scalar(method(S.iconOverlay, 'GetFrameStrata')),
			overlayLevel = scalar(method(S.iconOverlay, 'GetFrameLevel')),
			overlayEffectiveAlpha = scalar(method(S.iconOverlay, 'GetEffectiveAlpha')),
			candidate = candidate and candidate.key, candidateActive = S.candidateActive,
			candidateAutoEligible = candidate and candidate.meta and scalar(candidate.meta.autoEligible),
			candidateAutoReason = candidate and candidate.meta and scalar(candidate.meta.autoReason),
			appliedCandidate = S.appliedCandidate,
			appliedItem = scalar(method(S.button, 'GetAttribute', 'item')),
			appliedSpell = scalar(method(S.button, 'GetAttribute', 'spell')),
			appliedAction = scalar(method(S.button, 'GetAttribute', 'action')),
			buttonType = scalar(method(S.button, 'GetAttribute', 'type')),
			buttonShown = scalar(method(S.button, 'IsShown')),
			buttonVisible = scalar(method(S.button, 'IsVisible')),
			driver = S.lastDriver, driverState = scalar(method(S.button, 'GetAttribute', 'state-visible')),
			bindingKey = key, appliedBindingKey = S.appliedBindingKey, bindingPending = S.pendingBind,
			bindingBase = key and binding(key, false), bindingEffective = key and binding(key, true),
		}
	end
end
ns.Presentation.refreshIcon = refreshIcon
ns.Presentation.refreshIconCooldown = refreshIconCooldown
ns.Presentation.refreshSmartCrossbar = refreshSmartCrossbar
ns.Presentation.ensureButton = ensureButton
ns.Presentation.applyWiring = applyWiring
M.EnsureButton = ensureButton
M.RefreshIcon = refreshIcon
M.GetIconOverlay = function() return iconOverlay end
M.GetIconState = function()
	return S.iconSlotName, S.iconSource, S.iconTextureID, S.iconSlotSource
end

-- Bindings.xml: WoW 키 설정에 표시할 이름. 기본 키는 지정하지 않는다.
_G.BINDING_HEADER_CPEQ_SMART_EXTRA_BUTTON = 'ConsolePort SmartExtraButton'
