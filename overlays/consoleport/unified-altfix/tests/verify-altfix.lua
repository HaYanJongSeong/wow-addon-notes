-- Extracted-path harness: ALT pad watcher block from Layers.lua.
-- Run: lua verify-altfix.lua <Layers.lua>
local layersPath = assert(arg[1])
local function textOf(p)
  local f = assert(io.open(p)); local t = f:read('*a'); f:close()
  return (t:gsub('\r\n', '\n'))
end
local text = textOf(layersPath)
local function seg(a, b)
  local s = assert(text:find(a, 1, true), a)
  local e = b and assert(text:find(b, s + #a, true), b) or #text + 1
  return text:sub(s, e - 1)
end

local calls = {}
local heldTable = {}
local physicalAlt = false
local frames = {}
_G.__Layers = {Execute = function(self, s) calls[#calls + 1] = s end}
_G.__db = {Gamepad = {GetModifiersHeld = function(self) return heldTable end}}
_G.CPAPI = {FormatSecureBody = function(params, body)
  return (body:gsub('{down}', '"' .. params.down .. '"'))
end}
_G.CreateFrame = function(...)
  local f = {scripts = {}, shown = false}
  function f:SetScript(k, fn) self.scripts[k] = fn end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  frames[#frames + 1] = f
  return f
end
_G.IsAltKeyDown = function() return physicalAlt end

local block = seg("-- WoW's secure [mod:alt] evaluation does not see", "\nfunction Layers:SetModifiers")
local SetAltPadWatcher = assert(load([[
local Layers = __Layers
local db = __db
local SetAltPadWatcher
]] .. block .. [[
return SetAltPadWatcher
]], '@altwatcher'))()

local n, fail = 0, 0
local function test(name, f)
  n = n + 1
  local ok, e = pcall(f)
  if not ok then fail = fail + 1; print('FAIL ' .. name .. ': ' .. tostring(e))
  else print('PASS ' .. name) end
end
local function eq(a, b) assert(a == b, tostring(a) .. ' != ' .. tostring(b)) end
local function tick(step)
  local f = assert(frames[1], 'watcher frame not created')
  assert(f.scripts.OnUpdate, 'no OnUpdate script')
  f.scripts.OnUpdate(f, step or 0.06)
end

test('sources: WoW layermod driver retained (physical Alt), watcher gated on ALT- prefix, fwd-decl order', function()
  assert(text:find("('[mod:%s] 1; 0'):format(prefix)", 1, true), 'layermod driver registration changed')
  assert(text:find("SetAltPadWatcher(db.Gamepad.Index.Modifier.Prefix['ALT-'] ~= nil)", 1, true), 'watcher gating missing')
  local fwd = assert(text:find('local SetAltPadWatcher;', 1, true))
  local rel = assert(text:find('function Layers:ReleaseModifiers()', 1, true))
  local def = assert(text:find('function SetAltPadWatcher(enabled)', 1, true))
  assert(fwd < rel and rel < def, 'forward declaration order wrong')
  assert(text:find("db.Gamepad:GetModifiersHeld()['ALT']", 1, true), 'reliable pad-state source not used')
end)

test('watcher: gamepad ALT press drives OnModifier ALT- 1 once (edge only); release drives 0', function()
  calls = {}
  SetAltPadWatcher(true)
  eq(frames[1].shown, true)
  heldTable = {ALT = 'PADRSHOULDER'}
  tick(); tick(); tick()
  eq(#calls, 1)
  assert(calls[1]:find("OnModifier('ALT-', \"1\")", 1, true), calls[1])
  heldTable = {}
  tick(); tick()
  eq(#calls, 2)
  assert(calls[2]:find("OnModifier('ALT-', \"0\")", 1, true), calls[2])
end)

test('watcher: physical Alt held suppresses gamepad-release clear (WoW driver owns it then)', function()
  calls = {}
  heldTable = {ALT = 'PADRSHOULDER'}
  tick()
  eq(#calls, 1)
  physicalAlt = true
  heldTable = {}
  tick()
  eq(#calls, 1) -- no false drive while physical Alt down
  physicalAlt = false
  heldTable = {ALT = 'PADRSHOULDER'}
  tick()
  eq(#calls, 2) -- re-press edge drives true again (snippet dedups)
  heldTable = {}
  tick()
  eq(#calls, 3)
  assert(calls[3]:find("OnModifier('ALT-', \"0\")", 1, true), calls[3])
end)

test('watcher: disable hides frame and resets edge state; re-enable re-derives', function()
  SetAltPadWatcher(true)
  heldTable = {ALT = 'PADRSHOULDER'}
  tick()
  local before = #calls
  SetAltPadWatcher(false)
  eq(frames[1].shown, false)
  tick() -- hidden frame would not fire in WoW; direct script call still only re-derives from reset state on next enable
  SetAltPadWatcher(true)
  eq(frames[1].shown, true)
  tick()
  eq(#calls, before + 1) -- disabled tick + re-enable tick coalesce to one new edge call if held (reset false->true)
end)

test('watcher: sub-throttle ticks do not poll held state', function()
  local polls = 0
  local orig = _G.__db.Gamepad.GetModifiersHeld
  _G.__db.Gamepad.GetModifiersHeld = function(self) polls = polls + 1; return heldTable end
  SetAltPadWatcher(true)
  heldTable = {}
  tick(0.01); tick(0.01); tick(0.01)
  eq(polls, 0)
  tick(0.06)
  assert(polls >= 1)
  _G.__db.Gamepad.GetModifiersHeld = orig
end)

print(('%d tests, %d failed'):format(n, fail))
os.exit(fail == 0 and 0 or 1)
