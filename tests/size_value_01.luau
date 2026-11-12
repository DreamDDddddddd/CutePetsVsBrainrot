--!strict
-- E-SIZE-VALUE-01 (SZV-01..10): value_mult sell hook, scale/value_mult never in HP.
-- Run: lune run tests/size_value_01

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local BaseHp = require("../src/ReplicatedStorage/Shared/BaseHp") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any
local HatchVfx = require("../src/ReplicatedStorage/Shared/HatchVfx") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual), 2)
	end
end
local function check(ok: boolean, message: string)
	if not ok then
		error(message, 2)
	end
end

local SizeTiers = cfg("SizeTiers")
local bundle: any = {
	constants = constants,
	qualities = cfg("Qualities"),
	rarityHpMult = cfg("RarityHpMult"),
	weightHp = cfg("WeightHp"),
	petSell = cfg("PetSell"),
	sizeTiers = SizeTiers,
}

-- SZV-01 + ST-01: table untouched except value_mult
eq(SizeTiers.byId[1].value_mult, 0.7, "S value_mult")
eq(SizeTiers.byId[2].value_mult, 1.0, "M value_mult")
eq(SizeTiers.byId[3].value_mult, 1.6, "L value_mult")
check(SizeTiers.byId[1].value_mult < SizeTiers.byId[2].value_mult, "S<M")
check(SizeTiers.byId[2].value_mult < SizeTiers.byId[3].value_mult, "M<L")
eq(SizeTiers.byId[1].weight + SizeTiers.byId[2].weight + SizeTiers.byId[3].weight, 100, "weights sum")
eq(SizeTiers.byId[1].weight, 60, "w1")
eq(SizeTiers.byId[2].weight, 30, "w2")
eq(SizeTiers.byId[3].weight, 10, "w3")
eq(SizeTiers.byId[1].battle_scale, 0.6, "s1")
eq(SizeTiers.byId[2].battle_scale, 1.0, "s2")
eq(SizeTiers.byId[3].battle_scale, 1.8, "s3")

-- SZV-02/04 + ST-03: HP identical across tiers, scale and value_mult not read
for _, rarity in { "Common", "Rare", "Mythic" } do
	local tpl = { rarity = rarity }
	local hp = {}
	for id = 1, 3 do
		hp[id] = BaseHp.petHp({ level = 1, quality_mutation = "Gold", size_tier = id }, tpl, bundle)
	end
	eq(hp[1], hp[2], rarity .. " HP S==M")
	eq(hp[2], hp[3], rarity .. " HP M==L")
	-- poison scale / value_mult on the instance: still no effect
	local poisoned = { level = 1, quality_mutation = "Gold", size_tier = 3, scale = 99, value_mult = 99 }
	eq(BaseHp.petHp(poisoned, tpl, bundle), hp[1], rarity .. " HP ignores scale/value_mult fields")
end
local src = fs.readFile("src/ReplicatedStorage/Shared/BaseHp.lua")
check(string.find(src, "SizeTiers", 1, true) == nil, "BaseHp must not reference SizeTiers")
check(string.find(src, "value_mult", 1, true) == nil, "BaseHp must not read value_mult")
check(string.find(src, "size_tier", 1, true) == nil, "BaseHp must not read size_tier")

-- SZV-03 + ST-02: sell order, all templates/rarities/qualities
for _, rarity in { "Common", "Rare", "Epic", "Legendary", "Mythic" } do
	for _, q in { "Normal", "Shiny", "Gold" } do
		local tpl = { rarity = rarity }
		local s = Economy.petSellValue({ quality_mutation = q, size_tier = 1 }, tpl, bundle)
		local m = Economy.petSellValue({ quality_mutation = q, size_tier = 2 }, tpl, bundle)
		local l = Economy.petSellValue({ quality_mutation = q, size_tier = 3 }, tpl, bundle)
		check(l >= m and m >= s, "sell order L>=M>=S " .. rarity .. q)
		check(l > s, "sell L>S " .. rarity .. q)
	end
end
eq(
	Economy.petSellValue({ quality_mutation = "Normal", size_tier = 2 }, { rarity = "Common" }, bundle),
	10,
	"M Common Normal = base"
)
eq(Economy.petSellValue({ quality_mutation = "Normal", size_tier = 3 }, { rarity = "Common" }, bundle), 16, "L = 1.6x")
eq(Economy.petSellValue({ quality_mutation = "Normal", size_tier = 1 }, { rarity = "Common" }, bundle), 7, "S = 0.7x")
eq(Economy.petSellValue({ quality_mutation = "Normal" }, { rarity = "Common" }, bundle), 10, "legacy no tier = mid")
-- SZV-13: changing the table changes price, HP unchanged
local row3 = SizeTiers.byId[3]
local saved = row3.value_mult
row3.value_mult = 2.0
eq(
	Economy.petSellValue({ quality_mutation = "Normal", size_tier = 3 }, { rarity = "Common" }, bundle),
	20,
	"table-driven"
)
eq(
	BaseHp.petHp({ level = 1, quality_mutation = "Normal", size_tier = 3 }, { rarity = "Common" }, bundle),
	80,
	"HP unchanged"
)
row3.value_mult = saved

-- SZV-05 + ST-04: weight_norm independent of scale
local base = { level = 1, quality_mutation = "Normal", weight_norm = 0.5 }
local hpA = BaseHp.petHp(base, { rarity = "Rare" }, bundle)
base.size_tier = 3
eq(BaseHp.petHp(base, { rarity = "Rare" }, bundle), hpA, "weight_norm HP not moved by tier")
eq(base.weight_norm, 0.5, "weight_norm not rewritten")
local saveScale = SizeTiers.byId[3].battle_scale
SizeTiers.byId[3].battle_scale = 1.5
eq(base.weight_norm, 0.5, "changing scale does not write weight_norm")
SizeTiers.byId[3].battle_scale = saveScale
for _, f in { "src/ReplicatedStorage/Config/SizeTiers.lua", "src/Server/EggService.lua" } do
	check(string.find(fs.readFile(f), "weight_norm", 1, true) == nil, f .. " must not touch weight_norm")
end

-- SZV-06: all scaleOf call sites go through SizeTiers.scaleOf
local wr = fs.readFile("src/Server/WaveRunner.lua")
local db = fs.readFile("src/Server/DisplayBaseService.lua")
check(string.find(wr, 'scaleOf(instance.size_tier, "battle")', 1, true) ~= nil, "WaveRunner uses scaleOf")
check(string.find(db, 'scaleOf(pet.size_tier, "display")', 1, true) ~= nil, "DisplayBase uses scaleOf")
for id = 1, 3 do
	eq(SizeTiers.scaleOf(id, "battle"), SizeTiers.scaleOf(id, "display"), "battle==display scale tier " .. id)
end

-- SZV-07 + ST-13: wording scan
local banned = { "更肉", "更高伤", "更厚", "更耐打", "血量更高", "伤害更高", "大=肉" }
for _, row in SizeTiers.list do
	local text = HatchVfx.tierText(row) .. " · " .. HatchVfx.valueHint()
	check(string.find(text, "更值钱", 1, true) ~= nil, "hint says 更值钱")
	for _, w in banned do
		check(string.find(text, w, 1, true) == nil, "tierText banned: " .. w)
	end
	check(HatchVfx.parseLogLine("抽到 X · " .. text) ~= nil, "parseLogLine still parses")
end

-- SZV-08: small-tier-only squad has HP and can fight (no tier gate in HP)
local squad = {}
for i = 1, 6 do
	squad[i] = { pet_id = "p" .. i, level = 1, quality_mutation = "Normal", size_tier = 1 }
end
bundle.pets = { byId = {} }
for i = 1, 6 do
	bundle.pets.byId["p" .. i] = { rarity = "Common" }
end
eq(BaseHp.total(squad, bundle), 480, "all-small squad base HP = 6x80")

-- SZV-09: offline pay has no size input
local pay1 = Economy.offlinePay({ rate = 5, activePerMin = 10, tOffMinutes = 60, baseLevel = 1 }, constants)
local pay2 = Economy.offlinePay(
	{ rate = 5, activePerMin = 10, tOffMinutes = 60, baseLevel = 1, size_tier = 3 } :: any,
	constants
)
eq(pay1.pay, pay2.pay, "offline ignores size")
local econ = fs.readFile("src/ReplicatedStorage/Shared/Economy.lua")
local offlineSrc = string.match(econ, "function Economy%.offlinePay.-\nend\n") or ""
check(offlineSrc ~= "" and string.find(offlineSrc, "size", 1, true) == nil, "offlinePay source has no size")
for _, f in { "CombatPipeline", "Shield" } do
	local ok, text = pcall(fs.readFile, "src/ReplicatedStorage/Shared/" .. f .. ".lua")
	if ok then
		check(string.find(text, "value_mult", 1, true) == nil, f .. " must not read value_mult")
		check(string.find(text, "size_tier", 1, true) == nil, f .. " must not read size_tier")
	end
end

-- SZV-10 + ST-11: hatch analytics carries size_tier
local net = fs.readFile("src/Server/Net.lua")
local hatchCall = string.match(net, 'deps%.analytics%("hatch", {.-}%)') or ""
check(string.find(hatchCall, "size_tier = result.size_tier", 1, true) ~= nil, "hatch analytics has size_tier")
check(string.find(hatchCall, "pet_id", 1, true) ~= nil, "hatch analytics keeps pet_id")
local Analytics = require("../src/Server/Analytics") :: any
Analytics.track("hatch", { user_id = 1, pet_id = "x", size_tier = 3 })
Analytics.track("hatch", "pet_x") -- legacy string detail still accepted

print("size value 01 ok")
