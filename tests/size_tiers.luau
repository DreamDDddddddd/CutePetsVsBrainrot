--!strict
-- E-SIZE-01 visual tiers: scales in band, weighted roll sees ≥3 tiers.

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local SizeTiers = cfg("SizeTiers")
local Roll = require("../src/ReplicatedStorage/Shared/Roll")

local function fail(message: string)
	error(message, 2)
end

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		fail(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

eq(#SizeTiers.list >= 3, true, ">=3 visual bands")
eq(SizeTiers.DEFAULT_ID, 2, "default mid")
eq(SizeTiers.centerY(1), 2.4, "centerY s=1")
eq(SizeTiers.scaleOf(1, "battle"), 0.6, "small battle")
eq(SizeTiers.scaleOf(3, "battle"), 1.8, "large battle")
eq(SizeTiers.scaleOf(nil, "display"), 1.0, "nil → default display")

local sx, sy, sz = SizeTiers.battleSize(1.8)
eq(sx, 5.4, "battle width at 1.8")
eq(sy, 6.3, "battle height at 1.8")
eq(sz, 5.4, "battle depth at 1.8")
-- horizontal safety vs slot gap 7: 5.4 < 7
eq(sx < 7, true, "1.8 width under slot gap")

-- Deterministic 20-draw coverage with a cycling rng that hits all bands.
local seq = {
	0.05, -- 1
	0.70, -- 2 (acc past 60)
	0.95, -- 3 (acc past 90)
	0.10,
	0.65,
	0.92,
	0.20,
	0.80,
	0.99,
	0.30,
	0.61,
	0.91,
	0.40,
	0.75,
	0.97,
	0.50,
	0.85,
	0.93,
	0.15,
	0.88,
}
local i = 0
local function rng(): number
	i += 1
	return seq[((i - 1) % #seq) + 1]
end
local seen: { [number]: boolean } = {}
local distinct = 0
for _ = 1, 20 do
	local row = Roll.weighted(rng, SizeTiers.list, function(r)
		return r.weight
	end)
	if row == nil then
		fail("size roll nil")
	end
	if seen[row.id] ~= true then
		seen[row.id] = true
		distinct += 1
	end
end
eq(distinct >= 3, true, "20 draws see >=3 tiers")

print("size tiers ok")
