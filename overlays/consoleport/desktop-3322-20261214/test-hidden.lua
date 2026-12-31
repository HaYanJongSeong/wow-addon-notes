local hidden, visible = {}, {}
local function onEvent(self) self.calls = (self.calls or 0) + 1 end
hidden.OnEvent, visible.OnEvent = onEvent, onEvent
local list = {hidden, visible, hidden}
ActionBarButtonEventsFrame = { frames = list }
ActionBarActionEventsFrame = { frames = {[hidden]=hidden,[visible]=visible} }
ActionBarButtonUpdateFrame = { frames = {[hidden]=hidden} }
local noop = function() end
GetFrameMetatable = function() return {__index={Hide=noop,SetParent=noop,UnregisterAllEvents=noop,SetAttributeNoHandler=noop}} end
CPAPI = {Purge=function(t,k) t[k]=nil end}
local env = {UIHandler={}}
MultiBar5Button1 = hidden
assert(loadfile(arg[1]))('ConsolePort_Bar',env)
env.UIHandler:HideMultiBar('MultiBar5')
for _, dispatcher in ipairs({ActionBarButtonEventsFrame, ActionBarActionEventsFrame, ActionBarButtonUpdateFrame}) do
 for _, button in pairs(dispatcher.frames) do button:OnEvent('ACTIONBAR_UPDATE_COOLDOWN') end
end
assert(not hidden.calls, 'hidden button still receives Blizzard dispatch')
assert(visible.calls == 2 and list[2] == visible, 'visible button shifted or removed')
print('hidden dispatcher isolation OK')
