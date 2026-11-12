--!strict
-- PERF-STATEPUSH-01: StateDiff diff/apply/estimateSize.
local D = require("../src/ReplicatedStorage/Shared/StateDiff") :: any

local function check(cond: boolean, msg: string)
	if not cond then
		error("FAIL: " .. msg, 2)
	end
end

local function sample(): any
	local pets = {}
	for i = 1, 30 do
		table.insert(pets, { instanceId = "pet_" .. i, id = "dog_basic", level = i % 5 + 1, element = "fire" })
	end
	local log = {}
	for i = 1, 12 do
		table.insert(log, "log line number " .. i)
	end
	return {
		coins = 100,
		egg_tokens = 5,
		pets = pets,
		materials = { { id = "ore", count = 3 } },
		gems = {},
		log = log,
		squad = { pet_1 = true, pet_2 = true },
		match = { active = false, wave = 0 },
		fieldAlert = "x",
	}
end

local function clone(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local o = {}
	for k, x in v do
		o[k] = clone(x)
	end
	return o
end

-- 1. no change
local a = sample()
check(D.diff(a, clone(a)) == nil, "identical -> nil patch")

-- 2. coins only
local b = clone(a)
b.coins = 150
local p = D.diff(a, b)
check(p ~= nil and p.coins == 150, "coins in patch")
local keys = 0
for _ in p do
	keys += 1
end
check(keys == 1, "patch has only coins")
check(D.estimateSize(p) * 10 < D.estimateSize(b), "coins patch much smaller than full")

-- 3. apply == next (incl. deleted key, changed nested)
local c = clone(b)
c.fieldAlert = nil
c.match = { active = true, wave = 2 }
c.pets[3].level = 9
local p2 = D.diff(b, c)
local merged = D.apply(b, p2)
check(D.deepEqual(merged, c), "apply(prev, patch) == next")
check(merged.fieldAlert == nil, "deleted key removed")
check(b.match.active == false, "apply does not mutate base")

-- 4. 20 log-line changes
local cur = sample()
local total = 0
local fullSize = D.estimateSize(cur)
local client = clone(cur)
for i = 1, 20 do
	local nxt = clone(cur)
	table.remove(nxt.log, 1)
	table.insert(nxt.log, "new line " .. i)
	local pp = D.diff(cur, nxt)
	check(pp ~= nil, "log change yields patch")
	total += D.estimateSize(pp)
	client = D.apply(client, pp)
	cur = nxt
	check(D.deepEqual(client, cur), "client state equals server state at step " .. i)
end
check(total < 20 * fullSize, "cumulative patch < 20x full")
print(("patch total=%d vs full x20=%d"):format(total, 20 * fullSize))

-- NaN equality
check(D.deepEqual({ x = 0 / 0 }, { x = 0 / 0 }), "NaN equal")
print("PASS statepush_delta")
