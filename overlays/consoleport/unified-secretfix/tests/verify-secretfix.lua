-- Extracted-path harness for the 12.1.7 secret-cooldown fix.
-- Run: lua verify-secretfix.lua <fixed-or-old LAB.lua> <Presentation.lua>
local labPath, presPath = assert(arg[1]), assert(arg[2])
local function textOf(p)
  local f = assert(io.open(p)); local t = f:read('*a'); f:close()
  return (t:gsub('\r\n', '\n'))
end
local function seg(text, a, b)
  local s = assert(text:find(a, 1, true), a)
  local e = b and assert(text:find(b, s + #a, true), b) or #text + 1
  return text:sub(s, e - 1)
end
_G.issecretvalue = function(v) return v == 'secret' end
_G.canaccessvalue = function(v) return v ~= 'secret' end

local n, fail = 0, 0
local function test(name, f)
  n = n + 1
  local ok, e = pcall(f)
  if not ok then fail = fail + 1; print('FAIL ' .. name .. ': ' .. tostring(e))
  else print('PASS ' .. name) end
end
local function eq(a, b) assert(a == b, tostring(a) .. ' != ' .. tostring(b)) end

local lab = textOf(labPath)
local pres = textOf(presPath)
local crossbarKnown = seg(lab, 'local function CrossbarKnown', '\nlocal function CrossbarFlag')
local setOrClear = seg(lab, 'local function SetOrClearCooldown', '\n\tfunction UpdateCooldown(self)')

local function cooldownObj()
  local o = {clears = 0, fromDuration = 0, setScript = 0, edge = 0, swipe = 0, bling = 0}
  function o:Clear() self.clears = self.clears + 1 end
  function o:SetCooldownFromDurationObject() self.fromDuration = self.fromDuration + 1 end
  function o:SetCooldown() error('SetCooldown must never be called with test values') end
  function o:SetDrawBling(v) self.bling = v end
  function o:GetEffectiveAlpha() return 1 end
  function o:SetEdgeTexture() self.edge = self.edge + 1 end
  function o:SetSwipeColor() self.swipe = self.swipe + 1 end
  function o:SetScript() self.setScript = self.setScript + 1 end
  return o
end
local function mockSelf(infos)
  local s = {
    config = {lossOfControlCooldown = true},
    cooldown = cooldownObj(), chargeCooldown = cooldownObj(), lossOfControlCooldown = cooldownObj(),
  }
  function s:GetCooldownInfo() return infos.cd end
  function s:GetChargeInfo() return infos.charge end
  function s:GetLoCCooldownInfo() return infos.loc end
  function s:GetCooldownDuration() return infos.dur end
  function s:GetChargeDuration() return infos.cdur end
  function s:GetLoCCooldownDuration() return infos.ldur end
  function s:HasAction() return true end
  return s
end
local function loadFeat(display, crossCooldown)
  local code = seg(lab, 'function UpdateCooldown(self)\n\t\tlocal display = CrossbarDisplay(self)', '\n\tend\nelse\n')
  code = code .. '\n\tend\n'
  return assert(load([[
local CrossbarDisplay = function() return __display end
local UpdateCrossbarVisual = function() end
local CrossbarCooldown = function() return __crossCooldown() end
local CrossbarInfoFlag = function(info, f) if type(info) == 'table' then return info[f] end end
local defaultCooldownInfo = {startTime = 0, duration = 0, isEnabled = false, isActive = false, modRate = 0, shouldReplaceNormalCooldown = false}
local defaultChargeInfo = {currentCharges = 0, maxCharges = 0, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 0, isActive = false}
local defaultLossOfControlInfo = {startTime = 0, duration = 0, modRate = 0, isActive = false, shouldReplaceNormalCooldown = false}
]] .. crossbarKnown .. '\n' .. setOrClear .. '\n' .. code .. [[
return UpdateCooldown
]], '@feat'))()
end
local function loadLegacy()
  local code = seg(lab,
    'function UpdateCooldown(self)\n\t\tlocal cooldownInfo = self:GetCooldownInfo() or defaultCooldownInfo\n\t\tlocal chargeInfo = self:GetChargeInfo() or defaultChargeInfo\n\t\tlocal lossOfControlInfo = self:GetLoCCooldownInfo() or defaultLossOfControlInfo',
    '\n\tend\nend\n\nfunction CheckNeedsUpdate')
  code = code .. '\n\tend\n'
  return assert(load([[
local defaultCooldownInfo = {startTime = 0, duration = 0, isEnabled = false, isActive = false, modRate = 0}
local defaultChargeInfo = {currentCharges = 0, maxCharges = 0, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 0, isActive = false}
local defaultLossOfControlInfo = {startTime = 0, duration = 0, modRate = 0, isActive = false, shouldReplaceNormalCooldown = false}
local COOLDOWN_TYPE_NORMAL, COOLDOWN_TYPE_LOSS_OF_CONTROL = 'normal', 'loc'
local OnCooldownDone = nil
local function UpdateCooldownNumberHidden() end
local function ClearChargeCooldown() end
local function StartChargeCooldown() end
]] .. crossbarKnown .. '\n' .. code .. [[
return UpdateCooldown
]], '@legacy'))()
end

test('LAB purge: button removed from both Blizzard dispatchers, eventsRegistered set', function()
  local code = seg(lab, '-- 12.1.7 secrets: template OnLoad registers this button', 'button.eventsRegistered = true') .. 'button.eventsRegistered = true'
  local other1, other2 = {}, {}
  local button = {}
  _G.ActionBarActionEventsFrame = {frames = {[button] = true, [other1] = true}}
  _G.ActionBarButtonEventsFrame = {frames = {other1, button, other2}}
  assert(load('local button = ...\n' .. code .. '\nreturn button', '@purge'))(button)
  eq(ActionBarActionEventsFrame.frames[button], nil)
  eq(ActionBarActionEventsFrame.frames[other1], true)
  eq(#ActionBarButtonEventsFrame.frames, 2)
  eq(ActionBarButtonEventsFrame.frames[1], other1)
  eq(ActionBarButtonEventsFrame.frames[2], other2)
  eq(button.eventsRegistered, true)
end)

test('Presentation purge: CPEQButton removed from both dispatchers', function()
  local code = seg(pres, '-- 12.1.7 secrets: template OnLoad registers CPEQButton', 'S.button.eventsRegistered = true') .. 'S.button.eventsRegistered = true'
  local button, other = {}, {}
  _G.ActionBarActionEventsFrame = {frames = {[button] = true}}
  _G.ActionBarButtonEventsFrame = {frames = {other, button}}
  local S = {button = button}
  assert(load('local S = ...\n' .. code .. '\nreturn S.button', '@prespurge'))(S)
  eq(ActionBarActionEventsFrame.frames[button], nil)
  eq(#ActionBarButtonEventsFrame.frames, 1)
  eq(button.eventsRegistered, true)
end)

test('Feat branch: secret isActive -> no SetCooldownFromDurationObject, cleared, no error', function()
  _G.__display = nil
  local update = loadFeat()
  local s = mockSelf({
    cd = {isActive = 'secret'}, charge = {isActive = false}, loc = {isActive = false, shouldReplaceNormalCooldown = false},
    dur = {isActive = true}, cdur = nil, ldur = nil})
  update(s)
  eq(s.cooldown.fromDuration, 0)
  assert(s.cooldown.clears >= 1)
end)

test('Feat branch: non-secret active -> duration-object swipe updates as before', function()
  _G.__display = nil
  local update = loadFeat()
  local s = mockSelf({
    cd = {isActive = true}, charge = {isActive = false}, loc = {isActive = false, shouldReplaceNormalCooldown = false},
    dur = {isActive = true}, cdur = nil, ldur = nil})
  update(s)
  eq(s.cooldown.fromDuration, 1)
end)

test('Feat branch seam display: spell presentation cooldown still updates via duration object', function()
  _G.__display = {kind = 'spell', id = 123}
  _G.__crossCooldown = function() return {isActive = true}, {dur = true}, nil, nil, nil, nil end
  local update = loadFeat()
  local s = mockSelf({cd = {}, charge = {}, loc = {}})
  update(s)
  eq(s.cooldown.fromDuration, 1)
  _G.__display = nil
end)

test('Legacy branch: secret startTime -> no CooldownFrame_Set, cleared, no error', function()
  _G.CDSetCalls = 0
  _G.CooldownFrame_Set = function() _G.CDSetCalls = _G.CDSetCalls + 1 end
  local update = loadLegacy()
  local s = mockSelf({
    cd = {startTime = 'secret', duration = 5, isEnabled = true, modRate = 1, isActive = true},
    charge = {currentCharges = 0, maxCharges = 0, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1, isActive = false},
    loc = {startTime = 0, duration = 0, modRate = 1, isActive = false}})
  update(s)
  eq(_G.CDSetCalls, 0)
  assert(s.cooldown.clears >= 1)
end)

test('Legacy branch: non-secret values -> CooldownFrame_Set called as before', function()
  _G.CDSetCalls = 0
  _G.CooldownFrame_Set = function(_, a, b) _G.CDSetCalls = _G.CDSetCalls + 1; _G.CDArgs = {a, b} end
  local update = loadLegacy()
  local s = mockSelf({
    cd = {startTime = 10, duration = 5, isEnabled = true, modRate = 1, isActive = true},
    charge = {currentCharges = 0, maxCharges = 0, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1, isActive = false},
    loc = {startTime = 0, duration = 0, modRate = 1, isActive = false}})
  update(s)
  eq(_G.CDSetCalls, 1)
  eq(_G.CDArgs[1], 10); eq(_G.CDArgs[2], 5)
end)

print(('%d tests, %d failed'):format(n, fail))
os.exit(fail == 0 and 0 or 1)
