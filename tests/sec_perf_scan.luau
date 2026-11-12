--!strict
-- SEC-PERF-01: RemoteGuard cooldown / id-list helpers.
-- Run: lune run tests/sec_perf_scan.luau
local RemoteGuard = require("../src/Server/RemoteGuard")

local function check(cond: boolean, msg: string)
	if not cond then
		error("FAIL: " .. msg, 2)
	end
end

local t = 0
local cd = RemoteGuard.newCooldowns(function()
	return t
end)
check(cd.allow(1, "a", 1), "first allowed")
check(not cd.allow(1, "a", 1), "second blocked inside gap")
check(cd.allow(1, "b", 1), "other action independent")
check(cd.allow(2, "a", 1), "other user independent")
t = 1.01
check(cd.allow(1, "a", 1), "allowed after gap")
check(cd.size() == 3, "3 keys")
cd.clear(1)
check(cd.size() == 1, "clear drops only user 1 (user 11 prefix safe)")
cd.allow(11, "a", 1)
cd.clear(1)
check(cd.size() == 2, "clear(1) does not touch user 11")

check(RemoteGuard.idList(nil, 8) == nil, "nil rejected")
check(RemoteGuard.idList("x", 8) == nil, "string rejected")
check(RemoteGuard.idList({ 1, 2 }, 8) == nil, "non-string ids rejected")
check(RemoteGuard.idList({ "" }, 8) == nil, "empty id rejected")
check(RemoteGuard.idList({ string.rep("x", 65) }, 8) == nil, "long id rejected")
local big = {}
for i = 1, 9 do
	big[i] = "p" .. i
end
check(RemoteGuard.idList(big, 8) == nil, "oversize list rejected")
local ok = RemoteGuard.idList({ "a", "b", "c", "d" }, 8)
check(ok ~= nil and #ok == 4, "valid list passes")

print("PASS sec_perf_scan")
