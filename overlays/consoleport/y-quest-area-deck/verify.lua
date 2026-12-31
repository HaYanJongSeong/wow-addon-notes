local root = assert(arg[1])
local function extract(path, first, last)
  local f = assert(io.open(root .. '/' .. path)); local s = f:read('*a'); f:close()
  local i = assert(s:find(first, 1, true)); return s:sub(i, assert(s:find(last, i, true)) - 1)
end
local smart = 'ConsolePort_SmartExtraButton/ConsolePort_SmartExtraButton.lua'
local manager = 'ConsolePort_Bar/Controller/Manager/Manager.lua'
local lab = 'ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua'
local attrs = {useAction=false, mode='item', item='item:123', hasSecondary=false, macroItem1='/use item:123'}
local db = {icon=true, bindParent='PAD4'}
local visible, route = true, 'CLICK CPEQButton:LeftButton'
local button = {IsVisible=function() return visible end, GetAttribute=function(_, k) return attrs[k] end}
local proof = {byItem={[123]=444}, applied={id=123, questID=444}}
C_Item = {IsUsableItem=function() return false end}
local read = assert(loadstring([[
local db, button, questArea = ...
local lootRefresh = {questArea=questArea}
local appliedBindingKey = 'PAD4'
local function itemTexture() return 111 end
]] .. extract(smart, 'local function readable(v)', '-- ExtraQuestButton is OPTIONAL')
   .. extract(smart, 'local function readAppliedIconPayload()', 'local function refreshSmartCrossbar()') .. '\nreturn readSmartCrossbarPayload'))(db, button, proof)
local region, pulse, atlas = false, false
local function noop() end
local widget = {
  GetName=function() return 'CPB_PAD4' end, IsVisible=function() return visible end, _state_type='action',
  CreateTexture=function(self)
    assert(self == CPB_PAD4)
    return {SetAtlas=function(_, a) atlas=a end, SetPoint=noop, SetAlpha=noop,
      Show=function() region=true end, Hide=function() region=false end,
      CreateAnimationGroup=function() return {SetLooping=noop, Play=function() pulse=true end, Stop=function() pulse=false end,
        CreateAnimation=function() return {SetOrder=noop,SetFromAlpha=noop,SetToAlpha=noop,SetDuration=noop,SetSmoothing=noop} end} end}
  end,
}
CPB_PAD4 = widget
GetBindingAction = function() return route end
local LIB, mgr, provider = {}, {IsVisible=function() return true end}
local env = {IsActive=function() return true end, LAB={SetCrossbarPresentationProvider=function(_, w, p) assert(w == widget); provider=p end}}
local empty = function() return '' end
assert(loadstring('local Manager, db, env = ...\n' .. extract(manager, 'local CrossbarSelection', '-- Call after binding/visibility transitions')))(mgr, {Layers={GetActiveLayer=empty,GetActiveChord=empty}}, env)
assert(mgr:SetSmartCrossbarPresentation(widget, read))
assert(provider(widget).questID == 444, 'applied matching item must publish its quest ID')
local readiness
local update = assert(loadstring([[
local lib, state = ...
local function SetCrossbarTint() end
local function ShowOverlayGlow() end
local function HideOverlayGlow() end
]] .. extract(lab, 'local CrossbarProviders', 'local function CrossbarReadyState') .. [[
local function CrossbarReadyState() return state() end
]] .. extract(lab, 'local function CrossbarTexture', 'local function CrossbarTooltip'):sub(1,0)
   .. extract(lab, '-- Separate from the proc', 'local function CrossbarCooldown') .. '\nreturn UpdateCrossbarVisual'))(LIB, function() return readiness end)
C_Texture = {GetAtlasInfo=function() return {} end}
local secret, inside, queries = {}, true, 0
issecretvalue = function(v) return v == secret end
C_Minimap = {IsInsideQuestBlob=function(id) assert(id==444); queries=queries+1; return inside end}
local function check(expected)
  update(widget, provider(widget)); assert(region==expected and pulse==expected, 'unexpected area visual')
end
local function noProbe()
  local before=queries; check(false); assert(queries==before)
end
check(true); assert(atlas == 'UI-QuestTrackerButton-QuestItem-Frame-Glow')
inside=false; check(false)
inside=secret; check(false)
inside=true; readiness='blocked'; check(true)
readiness='ready'; noProbe(); readiness=nil; check(true)
route='CLICK CPB_PAD4:LeftButton'; noProbe(); route='CLICK CPEQButton:LeftButton'; assert(mgr:SetSmartCrossbarPresentation(widget, read)); check(true)
visible=false; noProbe(); visible=true; assert(mgr:SetSmartCrossbarPresentation(widget, read)); check(true)
proof.byItem[123]=555; noProbe(); proof.byItem[123]=444
attrs.item='item:124'; noProbe(); attrs.item='item:123'
attrs.macroItem1='/use item:999'; noProbe(); attrs.macroItem1='/use item:123'
attrs.hasSecondary=secret; noProbe(); attrs.hasSecondary=false
attrs.mode=secret; noProbe(); attrs.mode='item'
proof.applied=nil; noProbe()
print('PASS: real owned Y stock-area art, leave/handoff/secret cleanup, no probe without applied matching proof, readiness priority and blocked independence')
