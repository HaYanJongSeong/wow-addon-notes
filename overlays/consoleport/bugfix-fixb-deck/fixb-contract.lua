local output, writes, lookups, screenshots = {}, 0, 0, 0
local say = print
print = function(msg) output[#output + 1] = msg end
SlashCmdList = {}
local original = '/cleartarget\n/dismount [mounted]'
local prefix = '/stopspelltarget\n/stopcasting\n'
local body, name, index, combat, editMode
InCombatLockdown = function() return combat end
GetMacroIndexByName = function(target)
	assert(target == 'CPEQ_Clear')
	lookups = lookups + 1
	return index
end
GetMacroInfo = function(i)
	assert(i == index)
	return name, 5145511, body
end
EditMacro = function(...)
	assert(select('#', ...) == 4)
	local i, newName, icon, newBody = ...
	assert(i == index and newName == nil and icon == nil)
	writes = writes + 1
	if editMode == 'blocked' then error('blocked') end
	if editMode ~= 'noop' then body = newBody end
end
SetBinding = function() error('unexpected binding change') end
SetBindingMacro = SetBinding
SaveBindings = SetBinding
CreateMacro = function() error('unexpected macro creation') end
Screenshot = function() screenshots = screenshots + 1 end
dofile(assert(arg[1]))
assert(writes == 0 and lookups == 0)
local slash = assert(SlashCmdList.CPBUGFIX)
local function reset()
	body, name, index, combat, editMode = original, 'CPEQ_Clear', 7, false, nil
	writes, lookups = 0, 0
end
local function message(expected)
	assert((output[#output] or ''):find(expected, 1, true), output[#output])
end
reset()
slash('fixb')
message('updated and verified')
assert(body == prefix .. original and writes == 1)
slash(' FIXB ')
message('already has both')
assert(body == prefix .. original and writes == 1)

reset()
body = '  /STOPCASTING \r\n' .. original:gsub('\n', '\r\n')
local old = body
slash('fixb')
assert(body == '/stopspelltarget\r\n' .. old and writes == 1)
slash('fixb')
assert(writes == 1)
reset()
body = '/stopspelltarget\n' .. original
old = body
slash('fixb')
assert(body == '/stopcasting\n' .. old and writes == 1)
reset()
slash('fixb CPEQ_Clear')
slash('fixbb')
slash('fixb\nfixb')
assert(writes == 0 and lookups == 0 and body == original)
reset()
index = 0
slash('fixb')
message('not found')
assert(writes == 0)
reset()
name = 'cpeq_clear'
slash('fixb')
message('not found by exact name')
assert(writes == 0)
for _, invalid in ipairs({ false, '', '  ', '/cleartarget\0', '/cleartarget\r/dismount' }) do
	reset()
	body = invalid
	slash('fixb')
	message('invalid')
	assert(writes == 0)
end
for _, lockdown in ipairs({ true, 'unknown' }) do
	reset()
	combat = lockdown
	slash('fixb')
	message(lockdown == true and 'not allowed in combat' or 'combat state unavailable')
	assert(writes == 0 and lookups == 0)
end
reset()
body = '/' .. ('x'):rep(255 - #prefix)
slash('fixb')
message('would exceed 255 bytes')
assert(writes == 0)
body = body:sub(1, -2)
slash('fixb')
message('updated and verified')
assert(writes == 1 and #body == 255)
for _, mode in ipairs({ 'blocked', 'noop' }) do
	reset()
	editMode = mode
	slash('fixb')
	message(mode == 'blocked' and 'blocked' or 'readback mismatch')
	assert(writes == 1 and body == original)
end

reset()
CPBugFixDB.queueLog = {}
CPBugFixDB.queue = { '/cpbugfix fixb', '/cpbugfix FIXB CPEQ_Clear' }
CPBugFix.QueueRun()
for _, row in ipairs(CPBugFixDB.queueLog) do
	assert(not row.ok and row.reason == 'command not allowed: fixb')
end
assert(#CPBugFixDB.queueLog == 2)
CPBugFixDB.rpc = { id = 'refuse', cmd = '/cpbugfix fixb' }
CPBugFix.RpcRun()
assert(not CPBugFixDB.rpcResult.ok and CPBugFixDB.rpcResult.reason == 'command not allowed: fixb')
assert(not CPBugFix.Dispatch('fixb').ok)
CPBugFix.slash('fixb')
assert(writes == 0 and lookups == 0 and body == original)
slash('screenshot')
assert(screenshots == 1 and writes == 0)
say('fixb contract PASS (offline mocks; no client interaction)')
