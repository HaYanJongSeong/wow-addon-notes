local function chunk(path, a, b, before, after)
  local f = assert(io.open(path)); local text = f:read('*a'); f:close()
  local start = assert(text:find(a, 1, true), a)
  local stop = b and assert(text:find(b, start + #a, true), b) or #text + 1
  return assert(load((before or '') .. text:sub(start, stop-1) .. (after or ''), '@' .. path))()
end
local baseline = arg[1] == 'baseline' and 'baseline-' or ''
local lab = baseline .. 'ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua'
local lbg = baseline .. 'ConsolePort/Libs/External/LibButtonGlow-1.0/LibButtonGlow-1.0.lua'
local wrapper = baseline .. 'ConsolePort/Libs/Local/ActionButton.lua'
local cluster = baseline .. 'ConsolePort_Bar/Widget/Cluster/Buttons.lua'
local group = baseline .. 'ConsolePort_Bar/Widget/Group/Group.lua'
local methods = {}
function methods:SetScript(k,v) self[k]=v end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false; if self.OnHide then self:OnHide() end end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:Play() self.playing=true; self.plays=(self.plays or 0)+1; if self.OnPlay then self:OnPlay() end end
function methods:Stop() self.playing=false end
function methods:Finish() self:Stop(); if self.OnFinished then self:OnFinished() end end
function methods:IsPlaying() return self.playing end
function methods:SetAlpha(v) self.alpha=v end
function methods:GetAlpha() return self.alpha or 1 end
function methods:GetSize() return 40,40 end
function methods:GetWidth() return 40 end
function methods:GetHeight() return 40 end
function methods:GetFrameLevel() return 1 end
function methods:SetParent(p) self.parent=p end
function methods:GetParent() return self.parent end
function methods:CreateTexture() return Obj(self) end
function methods:CreateAnimationGroup() return Obj(self) end
function methods:CreateAnimation() return Obj(self) end
function methods:GetTexCoord() return 0,1,0,1 end
function methods:SetIgnoreParentAlpha(v) self.ignore=v end
function Obj(p) return setmetatable({parent=p}, {__index=function(_,key) return methods[key] or (key:match('^Set') or key=='ClearAllPoints') and function() end or nil end}) end
CreateFrame=function() return Obj() end
AnimateTexCoords=function() end
canaccessvalue=function(v) return v~='secret' end
local actual={}; LibStub=setmetatable({NewLibrary=function() return actual end},{__call=function() end})
assert(loadfile(lbg))()
LBG=actual
local display, hp, npc, exists, inRange, usable, dead, cooldown
UnitExists=function() return exists end
UnitCanAttack=function(_,u) return u~='softinteract' end
UnitIsDeadOrGhost=function() return dead end
UnitGUID=function() return npc and ('Creature-0-1-2-3-' .. npc .. '-ABC') end
UnitHealth=function() return hp end
UnitHealthMax=function() return 100 end
C_Item={IsUsableItem=function() return usable end,IsItemInRange=function() return inRange end,GetItemCooldown=function() return cooldown and 1 or 0,cooldown and 100 or 0,1 end}
GetTime=function() return 2 end
local prefix=[[
local lib={}
local UpdateCrossbarVisual, ShowOverlayGlow, HideOverlayGlow
local CrossbarGlowReason, CrossbarVisual, CrossbarTint = {}, {}, {}
local function CrossbarDisplay() return CurrentDisplay() end
]]
CurrentDisplay=function() return display end
local scope=chunk(lab,'local function CrossbarKnown','local function CrossbarCooldown',prefix,[[
return {lib=lib, ready=CrossbarReadyState, update=UpdateCrossbarVisual,
  wire=function(show,hide) ShowOverlayGlow,HideOverlayGlow=show,hide end}
]])
LAB=scope.lib
HideForStock, ShowForStock=chunk(lab,'function ShowOverlayGlow(self, crossbar)','local IsSpellOverlayed',[[
local ShowOverlayGlow, HideOverlayGlow
local lib=LAB
local CrossbarVisual=setmetatable({}, {__index=function(_,b) return LAB:GetSmartCrossbarGlowState(b) end})
local function CrossbarSmartPayload(d) return d and d.key=='PAD4' and d.read end
local function CrossbarDisplay() return CurrentDisplay() end
local function UpdateCrossbarVisual(...) return UpdateVisual(...) end
]],'return HideOverlayGlow, ShowOverlayGlow')
UpdateVisual=scope.update
scope.wire(ShowForStock,HideForStock)
chunk(wrapper,'local ShowOverlayGlow, HideOverlayGlow = LBG.ShowOverlayGlow','local AlertFrameDummy')
local clusterMethods=chunk(cluster,'local function createProcFade','-- Cluster button factory',[[
local Button={}
local NOMOD=0
local PROC_LOOP_PADDING, PROC_INTRO_PADDING, PROC_FLYOUT_PADDING = 0,0,0
]],'\nreturn Button')
local groupMethods=chunk(group,'function Button:OnOverlayGlow','function Button:OnLoad',[[
local Button={AlphaState={OverlayActive=function(_,on) return on and 1 or 0 end}}
]],'return Button')
local poll=chunk(lab,'function OnUpdate(_, elapsed)','function UpdateRangeIndicator',[[
local rangeTimer, TOOLTIP_UPDATE_TIME = 0, .2
local OnUpdate, OnUpdateButtons, NonActionButtons, CrossbarItems = nil, {}, {}, {}
local function CrossbarDisplay() return CurrentDisplay() end
local function UpdateUsable() end
local function UpdateCrossbarVisual(...) return UpdateVisual(...) end
]],[[return function(b)
  CrossbarItems[b]=true
  OnUpdate(nil,.21)
  CrossbarItems[b]=nil
end
]])
local function button(mixin)
  local b = Obj(); b:Show(); b.NormalTexture=Obj(b)
  for k,v in pairs(mixin or {}) do b[k]=v end
  return b
end
local function fresh(id, input)
  display={key='PAD4',read=true,kind='item',id=id,itemInput=input or 'explicit-target'}
  hp,npc,exists,inRange,usable,dead,cooldown=34,26283,true,true,true,false,false
end
local n, fail=0,0
local function test(name,f)
  n=n+1; local ok,e=pcall(f); if not ok then fail=fail+1; print('FAIL '..name..': '..e) else print('PASS '..name) end
end
local function eq(a,b) assert(a==b,tostring(a)..' != '..tostring(b)) end
local function state(s) eq(scope.ready(display),s) end
test('unknown quest item never positive; red range/cooldown retained',function()
  fresh(999999); state('neutral'); inRange=false; state('blocked'); inRange=true; cooldown=true; state('blocked')
end)
test('verified target, HP boundary, opaque readings, input, range, cooldown',function()
  fresh(36847); state('ready'); hp=35; state('blocked'); hp=34; npc=26284; state('blocked')
  npc=26283; hp='secret'; state('neutral'); hp=34; inRange=false; state('blocked'); inRange=true
  cooldown=true; state('blocked'); cooldown=false; display.itemInput='cursor'; state('neutral')
  display.itemInput='aim'; state('neutral'); display.itemInput='soft'; state('ready')
end)
test('Group native loop, stock shim isolation, and immediate hide',function()
  fresh(36847); local b=button(groupMethods); scope.update(b,display)
  local o=assert(b.__LBGoverlay); local intro=o.animIn; intro:Finish()
  assert(b.ignore and o:IsVisible()); eq(o.ants:GetAlpha(),1)
  for i=1,10 do o:OnUpdate(.2); poll(b); LBG.HideOverlayGlow(b); HideForStock(b) end
  eq(intro.plays,1); assert(o:IsVisible()); eq(o.ants:GetAlpha(),1)
  hp=35; scope.update(b,display); eq(b.__LBGoverlay,nil); eq(o:IsShown(),false); eq(b.ignore,false)
end)
test('Group missing renderer recovered in steady loop, no intro replay',function()
  fresh(36847); local b=button(groupMethods); scope.update(b,display)
  local o=assert(b.__LBGoverlay); o.animIn:Finish(); local plays=o.animIn.plays
  LBG.HideOverlayGlow(b,true); eq(b.__LBGoverlay,nil)
  scope.update(b,display); local r=assert(b.__LBGoverlay); assert(r:IsVisible()); eq(r.ants:GetAlpha(),1); eq(r.animIn.plays,plays)
end)
test('Cluster loop runs after intro and recovers interrupted visual without replay',function()
  fresh(36847); local b=button(clusterMethods); b.mod=0; b:SetProcGlowTexture({Loop='loop',Start='intro'})
  scope.update(b,display); local intro=b.procGlowIntro; local loop=b.procGlowLoop; intro:Finish()
  for i=1,10 do poll(b); LBG.HideOverlayGlow(b); HideForStock(b) end
  assert(b.procGlow:IsVisible() and loop:IsPlaying()); eq(intro.plays,1); eq(loop.plays,1)
  loop:Stop(); b.procGlow:Hide(); poll(b)
  assert(b.procGlow:IsVisible() and loop:IsPlaying()); eq(intro.plays,1); eq(loop.plays,2); eq(b.__LBGoverlay,nil)
  hp=35; scope.update(b,display); assert(not b.procGlow:IsShown() and not loop:IsPlaying())
end)
test('Cluster interrupted intro settles directly into loop',function()
  fresh(36847); local b=button(clusterMethods); b.mod=0; b:SetProcGlowTexture({Loop='loop',Start='intro'})
  scope.update(b,display); local intro=b.procGlowIntro; intro:Stop(); poll(b)
  assert(b.procGlow:IsVisible() and b.procGlowLoop:IsPlaying()); eq(intro.plays,1); eq(b.procGlowBurst:IsShown(),false)
end)
test('stock hide and show work after Smart ownership clears',function()
  fresh(36847); local b=button(groupMethods); scope.update(b,display)
  local o=assert(b.__LBGoverlay); o.animIn:Finish(); display=nil
  HideForStock(b); eq(o:IsShown(),false); eq(b.__LBGoverlay,nil)
  ShowForStock(b); local stock=assert(b.__LBGoverlay); assert(stock:IsVisible()); HideForStock(b)
  assert(stock.animOut:IsPlaying()); stock.animOut:Finish(); eq(b.__LBGoverlay,nil)
end)
-- Run the deployed manager callback and Smart mount event/queued refresh.
local managerPath='ConsolePort_Bar/Controller/Manager/Manager.lua'
local smartPath='ConsolePort_SmartExtraButton/ConsolePort_SmartExtraButton.lua'
local layer, chord, route, mountQueue, active, nativeProc
local callback
local manager=button()
ConsolePortBarManager=manager
CPAPI={AdvancedSecureMixin={}}
Mixin=function(a) return a end
local env={IsActive=function(_,b) return b==active end, LAB={}}
env.db={Layers={GetActiveLayer=function() return layer end,GetActiveChord=function() return chord end},
  RegisterCallback=function(_,event,fn,owner) eq(event,'OnLayerChanged'); callback=function() fn(owner) end end,
  TriggerEvent=function(_,event) eq(event,"OnLayerChanged"); callback() end}
GetBindingAction=function() return route end
function env.LAB:SetCrossbarPresentationProvider(b,provider)
  b.provider=provider
  b:RefreshCrossbarPresentation()
end
local managerStart=assert(io.open(managerPath)); local managerText=managerStart:read('*a'); managerStart:close()
local managerEnd=assert(managerText:find('Manager.Env =',1,true))
assert(load(managerText:sub(1,managerEnd-1),'@'..managerPath))(nil,env)
TestLayerDB=env.db
local layerEvent=chunk("ConsolePort/Controller/Layers.lua","function Layers:OnLayerChanged","---------------------------------------------------------------",[[
local Layers,db={},TestLayerDB
]],"return Layers.OnLayerChanged")
local function changeLayer() layerEvent(nil,layer,chord) end
local mount=chunk(smartPath,'local function refreshSmartCrossbar()','local function refreshIcon(',[[
local lootRefresh={}
local iconAnchorTicker, iconOverlay
local function inCombat() return false end
local function clearIconCooldown() end
local function slotFromRetailConsolePort() return nil, TestWidget:IsVisible() and TestWidget or nil end
local function readSmartCrossbarPayload() return ReadTestPayload() end
]],'return lootRefresh')
MountRefresh=mount
local fireMount=chunk(smartPath,"\tlocal function handleEvent(_, event, arg1, arg2)","\t\tif event == 'ITEM_DATA_LOAD_RESULT'",[[
local lootRefresh=MountRefresh
]],'end; return handleEvent')
RunNextFrame=function(fn) mountQueue=fn end
local updateProc=chunk(lab,'function UpdateOverlayGlow(self)','-- Update the glow on all buttons for a spell',[[
local function CrossbarDisplay(b) return b.provider and b.provider(b) end
local function CrossbarSmartPayload(d) return d and d.key=='PAD4' and d.read and (d.kind=='item' or d.kind=='spell') end
local function IsSpellOverlayed() return IsNativeProc() end
local CustomOverlayGlowSpells={}
local ShowOverlayGlow,HideOverlayGlow=ShowForStock,HideForStock
local UpdateCrossbarVisual=UpdateVisual
]],'return UpdateOverlayGlow')
IsNativeProc=function() return nativeProc end
local payload
ReadTestPayload=function() return payload.kind,payload.id,123,payload.itemInput end
local function newCase()
  fresh(36847); payload=display
  local b=button(groupMethods)
  -- Model a faded parent: Group's real OnOverlayGlow must lift inherited alpha.
  function b:GetSpellId() return 7 end
  function b:GetName() return 'ConsolePortGroupCrossbar_PAD4' end
  function b:RefreshCrossbarPresentation()
    display=self.provider and self.provider(self)
    updateProc(self)
  end
  _G[b:GetName()]=b
  b._state_type='action'; active,TestWidget=b,b
  layer,chord,route,nativeProc='','','CLICK CPEQButton:LeftButton',false
  fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); assert(mountQueue); mountQueue()
  local glow=assert(b.__LBGoverlay); glow.animIn:Finish()
  return b,glow
end
local function effectiveAlpha(glow)
  return glow:GetAlpha() * (glow:GetParent().ignore and 1 or 0)
end
local function steady(b)
  local o=assert(b.__LBGoverlay); assert(o:IsVisible()); eq(o.ants:GetAlpha(),1); eq(effectiveAlpha(o),1)
end
test('mount refresh while continuously ready never tears down the renderer',function()
  local b,o=newCase(); local plays=o.animIn.plays; local provider=b.provider
  fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); assert(mountQueue); mountQueue()
  steady(b); eq(b.provider,provider); eq(b.__LBGoverlay,o); eq(o.animIn.plays,plays)
end)
test('LT/RT callback releases Smart to native proc and restores only when eligible',function()
  local b,o=newCase(); local intro=o.animIn.plays
  layer,chord,route,nativeProc='SHIFT-','SHIFT-','ACTIONBUTTON4',true
  changeLayer(); assert(b.__LBGoverlay:IsVisible()); assert(b.__LBGoverlay.animIn:IsPlaying()); eq(o.animIn.plays,intro+1)
  b.__LBGoverlay.animIn:Finish()
  layer,chord,route,nativeProc='','','CLICK CPEQButton:LeftButton',false
  changeLayer(); steady(b)
  layer,chord,route='CTRL-','CTRL-','ACTIONBUTTON4'; changeLayer()
  hp=35; layer,chord,route='','','CLICK CPEQButton:LeftButton'; changeLayer()
  eq(b.__LBGoverlay,nil); eq(scope.lib:GetSmartCrossbarGlowState(b),'blocked')
end)
test('mount native route and dismount re-read current payload, not cached ready',function()
  local b=newCase()
  route='EXTRAACTIONBUTTON1'; fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); mountQueue()
  eq(scope.lib:GetSmartCrossbarGlowState(b),'unknown')
  route='CLICK CPEQButton:LeftButton'; fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); mountQueue()
  steady(b)
  route='EXTRAACTIONBUTTON1'; fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); mountQueue()
  hp='secret'; route='CLICK CPEQButton:LeftButton'; fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); mountQueue()
  eq(b.__LBGoverlay,nil); eq(scope.lib:GetSmartCrossbarGlowState(b),'unknown')
end)
test('mount can sample a hidden Y without forgetting Smart on show',function()
  local b=newCase()
  b:Hide()
  fireMount(nil,'PLAYER_MOUNT_DISPLAY_CHANGED'); mountQueue()
  eq(b.__LBGoverlay,nil)
  b:Show(); b:RefreshCrossbarPresentation()
  steady(b)
end)
test('direct Blizzard shim show does not adopt the Smart renderer',function()
  local b,o=newCase(); local plays=o.animIn.plays
  route='EXTRAACTIONBUTTON1'; display=nil
  LBG.ShowOverlayGlow(b)
  assert(b.__LBGoverlay.animIn:IsPlaying()); eq(o.animIn.plays,plays+1)
  eq(scope.lib:GetSmartCrossbarGlowState(b),'unknown')
  LBG.HideOverlayGlow(b); assert(b.__LBGoverlay.animOut:IsPlaying())
end)
print(('%d tests, %d failed'):format(n,fail)); os.exit(fail==0 and 0 or 1)
