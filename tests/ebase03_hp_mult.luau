--!strict
-- E-BASE-03: rarity / weight -> pet HP (placeholder tables, not Studio-tuned).
-- Run: lune run tests/ebase03_hp_mult.luau

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local BaseHp = require("../src/ReplicatedStorage/Shared/BaseHp") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual), 2)
	end
end

local qualities = cfg("Qualities")
local rarityHp = cfg("RarityHpMult")
local weightHp = cfg("WeightHp")

local bare = { constants = constants, qualities = qualities }
local full = { constants = constants, qualities = qualities, rarityHpMult = rarityHp, weightHp = weightHp }

local function inst(w: number?): any
	return { level = 1, quality_mutation = "Normal", weight_norm = w }
end
local function tpl(rarity: string): any
	return { rarity = rarity }
end

-- 1 missing tables
eq(BaseHp.petHp(inst(1), tpl("Rare"), bare), 80, "bare bundle = legacy 80")
-- 2 Common x1, weight 0
eq(BaseHp.petHp(inst(0), tpl("Common"), full), 80, "Common w0 = 80")
eq(BaseHp.petHp({ level = 1, quality_mutation = "Normal" }, tpl("Common"), full), 80, "no weight field = 80")
-- 3 weight monotone
local a, b, c =
	BaseHp.petHp(inst(0), tpl("Rare"), full),
	BaseHp.petHp(inst(0.5), tpl("Rare"), full),
	BaseHp.petHp(inst(1), tpl("Rare"), full)
assert(a <= b and b <= c, "weight monotone")
-- 4 rarity ascending
local h = {}
for _, r in { "Common", "Rare", "Epic", "Legendary" } do
	table.insert(h, BaseHp.petHp(inst(0), tpl(r), full))
end
assert(h[1] < h[2] and h[2] < h[3] and h[3] < h[4], "rarity ascending")
-- 5 upgrade mult not used
local fakeConstants = table.clone(constants)
fakeConstants.RARITY_UPGRADE_MULT = { Common = 99, Rare = 99, Epic = 99, Legendary = 99, Mythic = 99 }
local fakeBundle = table.clone(full)
fakeBundle.constants = fakeConstants
eq(BaseHp.petHp(inst(0), tpl("Rare"), fakeBundle), 120, "Rare HP ignores RARITY_UPGRADE_MULT")
eq(BaseHp.petHp(inst(0), tpl("Rare"), full), 120, "Rare HP is 1.5 not 1.2")
-- 6 scale independent
local scaled: any = inst(0.5)
scaled.size_tier = "Giant"
scaled.battle_scale = 9
local t: any = tpl("Rare")
t.battle_scale = 5
eq(BaseHp.petHp(scaled, t, full), BaseHp.petHp(inst(0.5), tpl("Rare"), full), "size/scale no effect")
-- 7 sample table
eq(BaseHp.petHp(inst(0), tpl("Common"), full), 80, "C0")
eq(BaseHp.petHp(inst(1), tpl("Common"), full), 120, "C1")
eq(BaseHp.petHp(inst(0), tpl("Rare"), full), 120, "R0")
eq(BaseHp.petHp(inst(1), tpl("Rare"), full), 180, "R1")
-- clamp + template fallback
eq(BaseHp.petHp(inst(5), tpl("Common"), full), 120, "clamp high")
eq(BaseHp.petHp({ level = 1 }, { rarity = "Common", weight_norm = 1 }, full), 120, "template weight")
print("EBASE03_HP_MULT PASS")
