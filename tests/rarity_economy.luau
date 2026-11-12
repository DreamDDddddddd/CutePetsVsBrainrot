--!strict
-- Rarity upgrade-cost multipliers, pet rarity assignments, stage_gold values.
--   lune run tests/rarity_economy.luau

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end
local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local constants = shared("Constants")
local pets = cfg("Pets")
local waves = cfg("Waves")

local function fail(message: string)
	error(message, 2)
end

local function near(actual: number, expected: number, label: string)
	if math.abs(actual - expected) > 1e-9 then
		fail(label .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
	end
end

-- Rarity assignments (Pets.lua)
local expectedRarity = {
	pet_01 = "Common",
	pet_02 = "Common",
	pet_03 = "Common",
	pet_04 = "Rare",
	pet_05 = "Rare",
	pet_06 = "Epic",
	pet_07 = "Epic",
	pet_08 = "Legendary",
}
for id, rarity in expectedRarity do
	local pet = pets.byId[id]
	if pet == nil or pet.rarity ~= rarity then
		fail(id .. " rarity is " .. tostring(pet and pet.rarity) .. ", expected " .. rarity)
	end
end
for _, pet in pets.list do
	if expectedRarity[pet.id] == nil and pet.rarity ~= "Common" then
		fail(pet.id .. " should be Common, is " .. tostring(pet.rarity))
	end
end

-- Multiplier table
local mult = constants.RARITY_UPGRADE_MULT
near(mult.Common, 1.0, "Common mult")
near(mult.Rare, 1.2, "Rare mult")
near(mult.Epic, 1.5, "Epic mult")
near(mult.Legendary, 2.0, "Legendary mult")

-- Common (and no rarity) keep the csv cost; others round(base*F^(n-2)*mult)
local function round10(value: number): number
	return math.floor(value / 10 + 0.5) * 10
end
local base = constants.upgradeCost(2)
local factor = constants.LEVEL_COST_FACTOR
for level = 1, constants.MAX_LEVEL do
	if constants.upgradeCost(level, "Common") ~= constants.upgradeCost(level) then
		fail("Common cost changed at level " .. tostring(level))
	end
	for rarity, m in mult do
		local expected = if level == 1 then 0 else round10(base * factor ^ (level - 2) * m)
		if constants.upgradeCost(level, rarity) ~= expected then
			fail(
				string.format(
					"%s level %d cost %d ~= %d",
					rarity,
					level,
					constants.upgradeCost(level, rarity),
					expected
				)
			)
		end
	end
end
-- Pinned values for the current csv: level 2 = 300, level 3 = 390
local pinned = {
	{ "Common", 2, 300 },
	{ "Rare", 2, 360 },
	{ "Epic", 2, 450 },
	{ "Legendary", 2, 600 },
	{ "Rare", 3, 470 },
	{ "Epic", 3, 590 },
	{ "Legendary", 3, 780 },
}
for _, row in pinned do
	local got = constants.upgradeCost(row[2] :: number, row[1] :: string)
	if got ~= row[3] then
		fail(
			string.format("%s level %d cost %d, expected %d", row[1] :: string, row[2] :: number, got, row[3] :: number)
		)
	end
end
local ok = pcall(constants.upgradeCost, 2, "Bogus")
if ok then
	fail("unknown rarity should error")
end

-- stage_gold = 189 * (1 + 0.15 * (n - 1))
near(constants.stageGold(1), 189, "stage 1")
near(constants.stageGold(8), 189 * 2.05, "stage 8")
near(constants.stageGold(14), 189 * 2.95, "stage 14")
near(constants.stageGold(8), 387.45, "stage 8 literal")
near(constants.stageGold(14), 557.55, "stage 14 literal")

-- clear payout = stageGold(n) for the n-th clear; MATCH_CLEAR_COINS is gone
if constants.MATCH_CLEAR_COINS ~= nil then
	fail("MATCH_CLEAR_COINS must be removed (stage_gold replaces it)")
end
for _, n in { 1, 2, 8, 14, 20 } do
	near(constants.clearGold(n), constants.stageGold(n), "clearGold " .. n)
end
near(constants.clearGold(0), 189, "clearGold floor")

local map = waves.byId.map_01
local expectedStage = { [4] = 8, [5] = 14 }
for index, wave in map.waves do
	if wave.stage ~= expectedStage[index] then
		fail(string.format("wave %d stage is %s", index, tostring(wave.stage)))
	end
end
near(map.waves[4].hp_mult, 5.0, "wave 4 hp_mult")
near(map.waves[5].hp_mult, 6.5, "wave 5 hp_mult")

print("rarity economy ok")
