local path = assert(arg[1], "pass Controller/Scripts.lua")
local acquire
local env = { OnAddonLoaded = function(name, run)
	if name == "Blizzard_MapCanvas" or name == "Blizzard_SharedMapDataProviders" then run() end
end }
CPAPI = {
	GetEnv = function() return env, {} end,
	Proxy = function(t, f) return setmetatable(t, {__index = f}) end,
	Static = function(v) return function() return v end end,
	IsModernVersion = true, Log = error,
}
function hooksecurefunc(_, name, f) assert(name == "AcquirePin"); acquire = f end
function Mixin(t, m) for k,v in pairs(m) do t[k] = v end end
function wipe(t) for k in pairs(t) do t[k] = nil end end
local secret = {}
function issecretvalue(v) return v == secret end
local events, pins, map = {}, {}, {}
function map:EnumeratePinsByTemplate() return coroutine.wrap(function()
	for _, pin in ipairs(pins) do coroutine.yield(pin) end
end) end
function map:TriggerEvent(...) events[#events+1] = {...} end
MAP_AREA_LABEL_TYPE = {POI = 9}
EventRegistry = map
local native, widgets, leaves, seen, legends = 0, 0, 0, 0, 0
AreaPOIPinMixin = {
	OnMouseEnter = function(self) native = native+1; self:TryShowTooltip() end,
	TryShowTooltip = function(self) if self.poiInfo.tooltipWidgetSet then widgets = widgets+1 end end,
	OnMouseLeave = function() leaves = leaves+1 end,
	GetMap = function() return map end,
	GetDisplayName = function(self) return self.poiInfo.name end,
	HasDisplayName = function(self) assert(self.poiInfo.name ~= secret); return self.poiInfo.name ~= "" end,
	MarkUnseenIconSeen = function() seen = seen+1 end,
	OnLegendPinMouseEnter = function() legends = legends+1 end,
	GetScript = function(self, key) return key == "OnEnter" and self.OnMouseEnter or self.OnMouseLeave end,
}
local pin = {poiInfo = {name="POI", description="desc", areaPoiID=12, tooltipWidgetSet=7},
	description="fallback", highlightWorldQuestsOnHover=true, highlightVignettesOnHover=true, pinHoverHighlightType=3}
Mixin(pin, AreaPOIPinMixin)
local other = {OnMouseEnter=function() native=native+1 end, GetScript=pin.GetScript, OnMouseLeave=pin.OnMouseLeave}
pins = {pin, other}
dofile(path)
acquire(map, "AreaPOIPinTemplate")
local function enter() events = {}; env.ExecuteScript(pin, "OnEnter") end
enter()
assert(widgets == 0, "simulated POI hover entered widget path")
assert(pin.SetPassThroughButtons and other.SetPropagateMouseClicks and not pin.UpdateTooltip)
assert(seen == 1 and legends == 1 and #events == 4)
assert(table.concat(events[1], ":") == "SetAreaLabel:9:POI:desc")
local e = events[2]
assert(e[1]=="AreaPOIPin.MouseOver" and e[2]==pin and e[3]==false and e[4]==12 and e[5]=="POI")
assert(events[3][1]=="HighlightMapPins.WorldQuests" and events[4][1]=="HighlightMapPins.Vignettes")
assert(events[3][2]==3 and events[4][2]==3)
env.ExecuteScript(pin, "OnLeave")
assert(leaves==1)
pin:OnMouseEnter()
assert(widgets==1 and native==1)
pin.poiInfo.description=nil
enter()
assert(events[1][4]=="fallback")
pin.poiInfo.description, pin.description, pin.poiInfo.tooltipWidgetSet = secret, secret, secret
enter()
assert(events[1][4]==nil and widgets==1)
pin.poiInfo.name=secret
enter()
assert(#events==0)
pin.poiInfo.name=""
enter()
assert(#events==0)
pin.poiInfo.name, pin.poiInfo.tooltipWidgetSet="POI", nil
enter()
assert(native==2 and widgets==1)
pin.poiInfo.tooltipWidgetSet=7
pin.TryShowTooltip=function() widgets=widgets+1 end
enter()
assert(native==3 and widgets==2)
env.ExecuteScript(other,"OnEnter")
assert(native==4)
print("cursor compatibility passed")
