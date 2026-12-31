local nativePrint = print
local calls, lines = 0, {}
SlashCmdList = {}
print = function(line) lines[#lines + 1] = line end
Screenshot = function(...) assert(select('#', ...) == 0); calls = calls + 1 end
assert(loadfile(arg[1]))()
local slash = assert(SlashCmdList.CPBUGFIX)
assert(SLASH_CPBUGFIX1 == '/cpbugfix' and calls == 0)
local addon = CPBugFix
local db = addon.GetDB()
local command = '/cpbugfix screenshot'
assert(not addon.Dispatch('screenshot').ok and calls == 0)
db.queueLog = {}
db.queue = {command}
addon.QueueRun()
assert(db.queueLog[#db.queueLog].ok == false and calls == 0)
db.rpc = {cmd = command, id = 'screenshot-test'}
addon.RpcRun()
assert(db.rpcResult.ok == false and calls == 0)
for _, text in ipairs({'status', 'dump', 'state', 'screenshot extra'}) do
    local first = #lines
    slash(text)
    assert(#lines > first and calls == 0)
end
local first = #lines
slash('screenshot')
assert(calls == 1, 'registered screenshot command did not call native API exactly once')
assert(#lines == first, 'must not print a premature capture result')
slash('  ScReEnShOt  ')
assert(calls == 2)
Screenshot = nil
slash('screenshot')
assert(calls == 2 and lines[#lines] == 'CPBugFix: Screenshot() is unavailable')
nativePrint('PASS: registered slash, zero args, no load/dispatch/queue/RPC capture, diagnostic routing, exact match, missing API')
