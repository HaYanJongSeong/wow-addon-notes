local function chunk(path, a, b, before, after)
  local f = assert(io.open(path)); local text = f:read('*a'); f:close()
  local start = assert(text:find(a, 1, true), a)
  local stop = b and assert(text:find(b, start + #a, true), b) or #text + 1
  return assert(load((before or '') .. text:sub(start, stop-1) .. (after or ''), '@' .. path))()
end
local baseline = 'base/'
local lab = assert(arg[1], 'candidate path required')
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
function methods:CreateTexture(_,layer,_,sub) local t=Obj(self); t:SetDrawLayer(layer,sub); return t end
function methods:CreateFontString(_,layer,font)
  local t=Obj(self); t.layer,t.font=layer,font; t.CreateAnimationGroup=function() error('dot must be static') end
  return t
end
function methods:SetText(text) self.text=text end
function methods:GetText() return self.text end
function methods:CreateAnimationGroup() local a=Obj(self); self.anim=a; return a end
function methods:CreateAnimation(kind) local a=Obj(self); self[kind]=a; return a end
function methods:SetLooping(v) self.looping=v end
function methods:SetFromAlpha(v) self.from=v end
function methods:SetToAlpha(v) self.to=v end
function methods:SetDuration(v) self.duration=v end
function methods:SetSmoothing(v) self.smoothing=v end
function methods:SetAtlas(v) self.atlas=v end
function methods:SetDrawLayer(layer,sub) self.layer,self.sub=layer,sub or 0 end
function methods:ClearAllPoints() self.points={} end
function methods:SetPoint(...) self.points=self.points or {}; table.insert(self.points,{...}) end
function methods:SetVertexColor(...) self.color={...} end
function methods:GetVertexColor() return table.unpack(self.color or {1,1,1,1}) end
function methods:SetFrameLevel(v) self.level=v end
function methods:GetFrameLevel() return self.level or 1 end
function methods:GetTexCoord() return 0,1,0,1 end
function methods:SetIgnoreParentAlpha(v) self.ignore=v end
function Obj(p) return setmetatable({parent=p}, {__index=function(_,key) return methods[key] or (key:match('^Set') or key=='ClearAllPoints') and function() end or nil end}) end
CreateFrame=function(_,_,parent) local f=Obj(parent); f:Show(); return f end
unpack=table.unpack or unpack
AnimateTexCoords=function() end
canaccessvalue=function(v) return v~='secret' end
local actual={}; LibStub=setmetatable({NewLibrary=function() return actual end},{__call=function() end})
assert(loadfile(lbg))()
LBG=actual
local display, hp, npc, exists, inRange, usable, dead, cooldown, rangeUnit, rangeCalls, units
UnitExists=function(u) if units then return units[u] end return exists end
UnitCanAttack=function(_,u) return u~='softinteract' end
UnitIsDeadOrGhost=function() return dead end
UnitGUID=function() return npc and ('Creature-0-1-2-3-' .. npc .. '-ABC') end
UnitHealth=function() return hp end
UnitHealthMax=function() return 100 end
C_Item={IsUsableItem=function() return usable end,IsItemInRange=function(_,u) rangeUnit=u; rangeCalls=rangeCalls+1; return inRange end,GetItemCooldown=function() return cooldown and 1 or 0,cooldown and 100 or 0,1 end}
local tickerFn, tickerSec, tickerNew, tickerCancelled = nil, nil, 0, false
C_Timer={NewTicker=function(sec,fn) tickerSec=sec; tickerFn=fn; tickerNew=tickerNew+1; return {Cancel=function() tickerCancelled=true end} end}
local displayCalls=0
local stockSource='blizzard/Shared/ActionButton.lua'
RANGE_INDICATOR=chunk(stockSource,'RANGE_INDICATOR =','local ',nil,'\nreturn RANGE_INDICATOR')
local nativeRange=chunk(stockSource,'function ActionButton_UpdateRangeIndicator',
  'function ActionBarActionButtonMixin:UpdateActionCombatRangeIndication',nil,'return ActionButton_UpdateRangeIndicator')
ACTIONBAR_HOTKEY_FONT_COLOR={GetRGB=function() return .6,.6,.6 end}
RED_FONT_COLOR={GetRGB=function() return 1,.1,.1 end}
GetTime=function() return 2 end
local prefix=[[
local lib={}
local UpdateCrossbarVisual, ShowOverlayGlow, HideOverlayGlow
local CrossbarGlowReason, CrossbarVisual, CrossbarTint = {}, {}, {}
local function CrossbarDisplay() return CurrentDisplay() end
]]
CurrentDisplay=function() displayCalls=displayCalls+1; return display end
local isY=chunk(lab,'local function IsCrossbarY','local function CanShowTooltip',nil,'return IsCrossbarY')
CurrentIsY=isY
local scope=chunk(lab,'local function CrossbarKnown','local function CrossbarCooldown',prefix .. 'local IsCrossbarY=CurrentIsY\n',[[
 return {lib=lib, ready=function(d) return CrossbarReadyState(d, CrossbarRangeEvidence(d)) end, update=UpdateCrossbarVisual,
  area=function(button) return QuestAreaRegions[button] end,
  dot=function(button) return CrossbarRangeDots[button] and CrossbarRangeDots[button].dot end, softRefresh=RefreshCrossbarSmartButtons,
  wire=function(show,hide) ShowOverlayGlow,HideOverlayGlow=show,hide end}
]])
LAB=scope.lib
HideForStock, ShowForStock=chunk(lab,'function ShowOverlayGlow(self)','local IsSpellOverlayed',[[
local ShowOverlayGlow, HideOverlayGlow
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
local skin=chunk(baseline .. 'ConsolePort_Bar/Widget/Cluster/Skins.lua','local function initializeSkinLayers',
  'local function setBackgroundColor',[[local Assets={EmptyIcon='empty'}
  local function SetUsingParentLevel() end
  ]],'return initializeSkinLayers')
local onHide=chunk(lab,'function Generic:OnHide()','-- Insecure drag handler',[[local Generic={}
  local CrossbarHover={}
  local function UpdateCrossbarVisual(...) return UpdateVisual(...) end
  local function CheckNeedsUpdate() end
  ]],'return Generic.OnHide')
local function button(mixin)
  local b = Obj(); b:Show(); b.NormalTexture=Obj(b)
  local host=Obj(b); host:Show()
  b.HotKey=host:CreateFontString(nil,'OVERLAY','NumberFontNormalSmallGray')
  b.HotKey:SetText('Y'); b.HotKey:SetPoint('TOPRIGHT',b,'TOPRIGHT',0,0); b.HotKey:Show()
  for k,v in pairs(mixin or {}) do b[k]=v end
  return b
end
local function fresh(id, input)
  display={key='PAD4',read=true,kind='item',id=id,itemInput=input or 'explicit-target'}
  hp,npc,exists,inRange,usable,dead,cooldown=34,26283,true,true,true,false,false
  rangeUnit,rangeCalls,units=nil,0,nil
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
test('Group stock proc clears at Smart takeover and resumes immediately on handoff',function()
  local b=button(groupMethods); display=nil
  ShowForStock(b); local o=assert(b.__LBGoverlay); o.animIn:Finish()
  fresh(36847); scope.update(b,display); eq(b.__LBGoverlay,nil); eq(o:IsShown(),false)
  for i=1,10 do poll(b); ShowForStock(b); LBG.ShowOverlayGlow(b); eq(b.__LBGoverlay,nil) end
  display=nil; ShowForStock(b); assert(b.__LBGoverlay:IsVisible())
  local stock=b.__LBGoverlay; stock.animIn:Finish()
  HideForStock(b); assert(stock.animOut:IsPlaying()); stock.animOut:Finish(); eq(b.__LBGoverlay,nil)
end)
test('Cluster Smart never starts intro/loop, native stock proc still starts',function()
  local b=button(clusterMethods); b.mod=0; b:SetProcGlowTexture({Loop='loop',Start='intro'})
  display=nil; ShowForStock(b); assert(b.procGlowIntro:IsPlaying())
  fresh(36847)
  for i=1,10 do poll(b); ShowForStock(b); LBG.ShowOverlayGlow(b) end
  assert(not b.procGlow:IsShown() and not b.procGlowIntro:IsPlaying() and not b.procGlowLoop:IsPlaying())
  eq(b.procGlowIntro.plays,1)
  display=nil; ShowForStock(b); assert(b.procGlowIntro:IsPlaying())
end)
local blob,atlasOK=true,true
C_Minimap={IsInsideQuestBlob=function(id) assert(id==678); return blob end}
local atlas='UI-QuestTrackerButton-QuestItem-Frame-Glow'
C_Texture={GetAtlasInfo=function(name) assert(name==atlas); return atlasOK and {} end}
local function questButton(mixin,key)
  fresh(36847); display.questID=678; hp='secret'; blob=true; atlasOK=true
  local b=button(mixin); _G[key]=b
  b.icon=b:CreateTexture(nil,'BACKGROUND'); b.icon:Show()
  return b
end
local function checkArea(v, icon)
  assert(v.texture:IsVisible() and v.pulse:IsPlaying())
  eq(v.texture:GetParent(),icon:GetParent()); eq(v.texture.atlas,atlas)
  eq(v.texture.layer,'BACKGROUND'); assert(v.texture.sub<icon.sub)
  eq(#v.texture.points,2); eq(v.texture.points[1][2],icon); eq(v.texture.points[2][2],icon)
  eq(v.texture.points[1][4],-3); eq(v.texture.points[1][5],3)
  eq(v.texture.points[2][4],3); eq(v.texture.points[2][5],-3)
  eq(v.texture:GetAlpha(),.16)
  eq(v.pulse.looping,'BOUNCE'); eq(v.pulse.Alpha.from,.16); eq(v.pulse.Alpha.to,.22)
  eq(v.pulse.Alpha.duration,1.8); eq(v.pulse.Alpha.smoothing,'IN_OUT')
end
local function stopped(v)
  assert(not v.texture:IsShown() and not v.pulse:IsPlaying())
end
test('Pinned Blizzard HotKey indicator matches dot glyph and gray/red/hidden semantics',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  local native=button()
  native.HotKey:SetText(RANGE_INDICATOR)
  for _,value in ipairs({true,false,'secret'}) do
    inRange=value; poll(b)
    nativeRange(native,value~='secret',value==true)
    local dot=assert(scope.dot(b))
    eq(dot:GetText(),native.HotKey:GetText()); eq(dot:IsShown(),native.HotKey:IsShown())
    if dot:IsShown() then
      local r,g,bl=dot:GetVertexColor(); local nr,ng,nb=native.HotKey:GetVertexColor()
      eq(r,nr); eq(g,ng); eq(bl,nb)
    end
  end
end)
test('Applied Smart next macro step controls the dot instead of old hard target',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  local attrs={useAction=false,mode='item',item='item:36847',hasSecondary=false,
    macroItem1='/use [@target,harm,exists,nodead] item:36847\n/use [@softenemy,exists,harm,nodead] item:36847\n/use [@softinteract,exists] item:36847\n/use item:36847',
    macroItem2='/stopspelltarget\n/use [@cursor] item:36847'}
  SmartAttrs=attrs
  local read=chunk(baseline..'ConsolePort_SmartExtraButton/ConsolePort_SmartExtraButton.lua',
    'local function readSmartCrossbarPayload','local function refreshSmartCrossbar',[[
    local db,appliedBindingKey={icon=true,bindParent='PAD4'},'PAD4'
    local button={IsVisible=function() return true end,GetAttribute=function(_,k) return SmartAttrs[k] end}
    local function safeCall(getter,...) return getter(...) end
    local function readable(v) return v~='secret' end
    local function readAppliedIconPayload() return 'item',36847,123 end
    local lootRefresh={questArea={readApplied=function() return 678 end}}
  ]],'return readSmartCrossbarPayload')
  local function step(n)
    attrs.step=n
    display.kind,display.id,display.texture,display.itemInput,display.questID=read()
    poll(b)
  end
  units={target=false,softenemy=true}; hp=34; step(1)
  eq(display.itemInput,'soft'); eq(rangeUnit,'softenemy'); assert(scope.dot(b):IsShown())
  local calls=rangeCalls; step(2)
  eq(display.itemInput,'cursor'); eq(rangeCalls,calls); assert(not scope.dot(b):IsShown())
end)
test('Group Y native halo stays behind icon and coexists with gray/red static dot and red tint',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4'); scope.update(b,display)
  local v=assert(scope.area(b)); checkArea(v,b.icon); eq(b.icon:GetVertexColor(),1)
  local dot=assert(scope.dot(b)); eq(dot:GetVertexColor(),.6); eq(dot:GetText(),'●')
  eq(dot.layer,'OVERLAY'); eq(dot.font,'NumberFontNormalSmallGray'); eq(dot:GetParent(),b.HotKey:GetParent())
  eq(dot.points[1][1],'TOPRIGHT'); eq(dot.points[1][2],b.icon)
  eq(b.HotKey:GetText(),'Y'); eq(b.HotKey:GetVertexColor(),1); assert(b.HotKey:IsShown())
  poll(b); eq(v.pulse.plays,1)
  hp=34; inRange=false; poll(b); checkArea(v,b.icon); eq(b.icon:GetVertexColor(),.8)
  local _,green=dot:GetVertexColor(); eq(green,.1)
  inRange=true; hp=34; poll(b); checkArea(v,b.icon); eq(b.icon:GetVertexColor(),1); eq(b.__LBGoverlay,nil)
  eq(scope.dot(b),dot); eq(dot:GetVertexColor(),.6); eq(dot.anim,nil); eq(v.pulse.plays,1)
end)
test('Same selected unit/range draw once; cooldown/wrong unit do not fake red; opaque and aim/cursor hide',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='soft'; units={target=false,softenemy=true}; cooldown=true; hp=35
  poll(b); eq(rangeCalls,1); eq(rangeUnit,'softenemy'); local dot=assert(scope.dot(b))
  assert(dot:IsShown()); eq(dot:GetVertexColor(),.6); eq(b.icon:GetVertexColor(),.8)
  units={target=false,softenemy=false,softinteract=true}; poll(b); eq(rangeUnit,'softinteract')
  units={target=true,softenemy=true}; poll(b); eq(rangeUnit,'target')
  units={target='secret',softenemy=true}; local before=rangeCalls; poll(b); eq(rangeCalls,before); assert(not dot:IsShown())
  units={target=true}; display.itemInput='explicit-target'; inRange='secret'; poll(b); assert(not dot:IsShown())
  for _,input in ipairs({'aim','cursor','unknown'}) do
    display.itemInput=input; inRange=false; poll(b); assert(not dot:IsShown())
  end
end)
test('Cluster Y follows real skin reparent and preserves cast frame; hide and blob exit stop loop',function()
  local b=questButton(clusterMethods,'CPB_PAD4'); scope.update(b,display)
  local v=assert(scope.area(b)); checkArea(v,b.icon)
  local slot=b:CreateTexture(); slot.AddMaskTexture=function() end
  local function masked() local t=Obj(); t.AddMaskTexture=function() end; t.RemoveMaskTexture=function() end; return t end
  b.SpellCastAnimFrame=Obj(b)
  b.SpellCastAnimFrame.Fill={CastFill=masked(),InnerGlowTexture=masked()}
  b.SpellCastAnimFrame.EndBurst={GlowRing=masked()}
  skin(b,Obj(b),slot)
  eq(b.icon:GetParent():GetParent(),b)
  eq(b.SpellCastAnimFrame:GetFrameLevel(),2)
  poll(b); checkArea(v,b.icon); assert(v.texture.sub>slot.sub); eq(v.pulse.plays,1)
  eq(b.SpellCastAnimFrame:GetFrameLevel(),2)
  local replacement=b.icon:GetParent():CreateTexture(nil,'BACKGROUND'); replacement:Show()
  b.icon=replacement; poll(b); checkArea(v,replacement); eq(v.pulse.plays,1)
  local dot=assert(scope.dot(b)); eq(dot.points[1][2],replacement); eq(dot:GetParent(),b.HotKey:GetParent())
  blob=false; poll(b); stopped(v)
  blob=true; poll(b); checkArea(v,b.icon); eq(v.pulse.plays,2)
  b.OnHide=onHide; b:Hide(); stopped(v); assert(not dot:IsShown())
  b:Show(); poll(b); checkArea(v,b.icon); assert(dot:IsShown())
  display=nil; scope.update(b,display); stopped(v); assert(not dot:IsShown())
end)
test('Only Y, finite positive quest IDs, unambiguous blob hit and available native atlas',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  local nonY=button(); nonY.icon=nonY:CreateTexture(nil,'BACKGROUND'); nonY.icon:Show()
  scope.update(nonY,display); eq(scope.area(nonY),nil); eq(scope.dot(nonY),nil)
  for _,invalid in ipairs({0,-1,1.25,math.huge,'secret'}) do
    display.questID=invalid; scope.update(b,display); eq(scope.area(b),nil)
  end
  display.questID=678; blob='secret'; scope.update(b,display); eq(scope.area(b),nil)
  blob=true; atlasOK=false; scope.update(b,display); eq(scope.area(b),nil)
  atlasOK=true; scope.update(b,display); checkArea(assert(scope.area(b)),b.icon)
end)
test('Area cue without texture animation remains faint and hides on exit',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  local make=b.CreateTexture
  b.CreateTexture=function(self,...)
    local t=make(self,...); t.CreateAnimationGroup=false; return t
  end
  scope.update(b,display)
  local v=assert(scope.area(b))
  eq(v.pulse,nil); eq(v.texture:GetAlpha(),.16); eq(v.texture:IsVisible(),true)
  blob=false; poll(b); eq(v.texture:IsShown(),false)
end)

test('dotfix sources: no ticker machinery; soft events registered + handled; no SOFT_TARGET_CHANGED registration',function()
  local f=assert(io.open(arg[1])); local text=f:read('*a'):gsub('\r\n','\n'); f:close()
  assert(not text:find('NewTicker',1,true), 'NewTicker present in LAB')
  assert(not text:find('CrossbarDotTick',1,true), 'ticker remnants present')
  assert(text:find('lib.eventFrame:RegisterEvent("PLAYER_SOFT_ENEMY_CHANGED")',1,true))
  assert(text:find('lib.eventFrame:RegisterEvent("PLAYER_SOFT_FRIEND_CHANGED")',1,true))
  assert(text:find('lib.eventFrame:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")',1,true))
  assert(not text:find('RegisterEvent("PLAYER_SOFT_TARGET_CHANGED")',1,true), 'nonexistent event registered')
  assert(text:find('RefreshCrossbarSmartButtons()',1,true))
  eq(tickerNew,0)
end)
test('dotfix event: softinteract change flips dot gray->red same-frame, no poll/timer',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='soft'; display.questID=nil; units={target=false,softenemy=false,softinteract=true}; hp=34
  local oldRange=C_Item.IsItemInRange
  local byUnit={softinteract=true}
  C_Item.IsItemInRange=function(_,u) rangeUnit=u; rangeCalls=rangeCalls+1; return byUnit[u] end
  local ok,err=pcall(function()
    poll(b)
    eq(rangeUnit,'softinteract')
    local dot=assert(scope.dot(b)); eq(dot:GetVertexColor(),.6)
    byUnit.softinteract=false -- new softinteract GUID, farther away; no poll/update/event dispatch except handler below
    scope.softRefresh() -- simulates PLAYER_SOFT_INTERACT_CHANGED handler (payload GUIDs ignored by design)
    eq(rangeUnit,'softinteract')
    local r,g=dot:GetVertexColor(); eq(r,1); eq(g,.1)
  end)
  C_Item.IsItemInRange=oldRange
  if not ok then error(err) end
end)
test('dotfix evidence: hard friendly skipped, softenemy decides (macro order)',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='soft'; units={target=true,softenemy=true,softinteract=true}
  local oldAttack, oldRange = UnitCanAttack, C_Item.IsItemInRange
  local byUnit={softenemy=false,softinteract=true,target=true}
  UnitCanAttack=function(_,u) if u=='target' then return false end return u~='softinteract' end
  C_Item.IsItemInRange=function(_,u) rangeUnit=u; rangeCalls=rangeCalls+1; return byUnit[u] end
  local ok,err=pcall(poll,b)
  UnitCanAttack=oldAttack; C_Item.IsItemInRange=oldRange
  if not ok then error(err) end
  eq(rangeUnit,'softenemy')
  local dot=assert(scope.dot(b)); assert(dot:IsShown())
  local r,g=dot:GetVertexColor(); eq(r,1); eq(g,.1) -- softenemy out of range: red despite softinteract near
end)
test('dotfix aim: dot stays hidden (documented absence; bare macro has no unit proof)',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='aim'; units={target=true}; hp=34
  inRange=true; poll(b); assert(not scope.dot(b) or not scope.dot(b):IsShown())
  inRange=false; poll(b); assert(not scope.dot(b) or not scope.dot(b):IsShown())
  scope.softRefresh(); assert(not scope.dot(b) or not scope.dot(b):IsShown())
end)
test('dotfix soft event with payload removed/hidden: no-op after unregister',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='explicit-target'; units={target=true}; inRange=true
  poll(b); assert(scope.dot(b) and scope.dot(b):IsShown())
  display=nil; scope.update(b,nil) -- existing payload-removal cleanup path
  assert(not scope.dot(b) or not scope.dot(b):IsShown())
  scope.softRefresh() -- unregisters; no visual call
  local afterRemoval=displayCalls
  inRange=false; scope.softRefresh()
  eq(displayCalls,afterRemoval)
  fresh(36847); display.itemInput='explicit-target'; inRange=true
  poll(b); assert(scope.dot(b):IsShown())
  b.OnHide=onHide; b:Hide()
  assert(not scope.dot(b) or not scope.dot(b):IsShown())
  scope.softRefresh()
  local afterHide=displayCalls; scope.softRefresh()
  eq(displayCalls,afterHide)
end)
test('dotfix secret evidence: hidden, no error, no promotion past unreadable hard target',function()
  local b=questButton(groupMethods,'ConsolePortGroupCrossbar_PAD4')
  display.itemInput='soft'; units={target='secret',softenemy=true}; inRange=true
  poll(b); scope.softRefresh()
  assert(not scope.dot(b) or not scope.dot(b):IsShown())
end)

print(('%d tests, %d failed'):format(n,fail)); os.exit(fail==0 and 0 or 1)
