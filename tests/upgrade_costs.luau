--!strict
-- Upgrade costs from design/tables/MVP-upgrade-costs.csv.
--   lune run tests/upgrade_costs.luau

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local constants = shared("Constants")
local ProfileFactory = shared("ProfileFactory")
local LevelPresentation = shared("LevelPresentation")

local function fail(message: string)
	error(message, 2)
end

local factor = constants.LEVEL_COST_FACTOR
if type(factor) ~= "number" or factor < 1.25 or factor > 1.35 then
	fail("LEVEL_COST_FACTOR " .. tostring(factor) .. " is outside 1.25..1.35")
end
if type(constants.upgradeCost) ~= "function" or type(constants.upgradeCumulative) ~= "function" then
	fail("upgrade cost is not loaded from the csv")
end

local maxLevel = constants.MAX_LEVEL
if type(maxLevel) ~= "number" or maxLevel < 5 then
	fail("max level " .. tostring(maxLevel))
end

local previous = nil
local running = 0
for level = 1, maxLevel do
	local cost = constants.upgradeCost(level)
	running += cost
	if constants.upgradeCumulative(level) ~= running then
		fail("cumulative mismatch at level " .. tostring(level))
	end
	if previous ~= nil and not (cost > previous) then
		fail("cost at level " .. tostring(level) .. " is not above " .. tostring(previous))
	end
	previous = cost
	print(string.format("level %d cost=%d cum=%d", level, cost, running))
end
if constants.upgradeCost(1) ~= 0 then
	fail("level 1 cost is not 0")
end

local function between(level: number, low: number, high: number)
	local total = constants.upgradeCumulative(level)
	if total < low or total > high then
		fail(string.format("level %d total %d is outside %d..%d", level, total, low, high))
	end
end
between(5, 1800, 2300)
between(10, 8000, 12000)

local profile = ProfileFactory.new(constants)
profile.coins = 100000
local pet = ProfileFactory.addPet(profile, {
	pet_id = "pet_02",
	quality_mutation = "Normal",
	element_mutation = "fire",
	level = 1,
})
local spent = 0
while pet.level < constants.MAX_LEVEL do
	local nextCost = constants.upgradeCost(pet.level + 1)
	local beforeCoins = profile.coins
	local beforeLevel = pet.level
	local ok, reason = ProfileFactory.tryLevel(profile, pet.instance_id, constants)
	if ok ~= true or profile.coins ~= beforeCoins - nextCost or pet.level ~= beforeLevel + 1 then
		fail("tryLevel failed: " .. tostring(reason))
	end
	spent += nextCost
end
if spent ~= constants.upgradeCumulative(constants.MAX_LEVEL) then
	fail("tryLevel spent " .. tostring(spent))
end
local blocked, why = ProfileFactory.tryLevel(profile, pet.instance_id, constants)
if blocked ~= false or why ~= "max_level" then
	fail("max level still spends: " .. tostring(why))
end

local shown = LevelPresentation.levelText(3, constants.MAX_LEVEL)
if shown ~= string.format("Lv 3/%d", constants.MAX_LEVEL) then
	fail("level text is " .. shown)
end
local capped = LevelPresentation.levelText(constants.MAX_LEVEL, constants.MAX_LEVEL)
if capped ~= string.format("Lv %d/%d · MAX", constants.MAX_LEVEL, constants.MAX_LEVEL) then
	fail("max level text is " .. capped)
end
if LevelPresentation.levelText(3, 12) ~= "Lv 3/12" then
	fail("level text hardcoded the cap")
end

local short = LevelPresentation.upgradeControl({
	level = 2,
	maxLevel = constants.MAX_LEVEL,
	nextLevelCost = constants.upgradeCost(3),
}, 100)
if short.enabled ~= false or short.action ~= "short" then
	fail("short gold button stayed active")
end
local shortfall = constants.upgradeCost(3) - 100
if short.text ~= string.format("再放 %d 金币", shortfall) then
	fail("short gold text is " .. short.text)
end

local ready = LevelPresentation.upgradeControl({
	level = 2,
	maxLevel = constants.MAX_LEVEL,
	nextLevelCost = constants.upgradeCost(3),
}, constants.upgradeCost(3))
if ready.action ~= "level" or ready.enabled ~= true or ready.text ~= "升级选中的宠物" then
	fail("affordable upgrade button changed")
end

local done = LevelPresentation.upgradeControl({
	level = constants.MAX_LEVEL,
	maxLevel = constants.MAX_LEVEL,
	nextLevelCost = nil,
}, 0, 4)
if done.action ~= "exit" or done.enabled ~= true or done.text ~= "出口" then
	fail("max level button is " .. done.text)
end
local needFour = LevelPresentation.upgradeControl({
	level = constants.MAX_LEVEL,
	maxLevel = constants.MAX_LEVEL,
	nextLevelCost = nil,
}, 0, 3)
if needFour.action ~= "need" or needFour.enabled ~= false or needFour.text ~= "需要4只同种" then
	fail("short combine button is " .. needFour.text)
end
local kind = LevelPresentation.sameKindCount({
	{
		petId = "pet_02",
		element = "fire",
		quality = "Normal",
		level = constants.MAX_LEVEL,
		maxLevel = constants.MAX_LEVEL,
	},
	{
		petId = "pet_02",
		element = "fire",
		quality = "Shiny",
		level = constants.MAX_LEVEL,
		maxLevel = constants.MAX_LEVEL,
	},
	{
		petId = "pet_02",
		element = "water",
		quality = "Normal",
		level = constants.MAX_LEVEL,
		maxLevel = constants.MAX_LEVEL,
	},
	{
		petId = "pet_01",
		element = "fire",
		quality = "Normal",
		level = constants.MAX_LEVEL,
		maxLevel = constants.MAX_LEVEL,
	},
}, {
	petId = "pet_02",
	element = "fire",
	quality = "Normal",
	level = constants.MAX_LEVEL,
	maxLevel = constants.MAX_LEVEL,
})
if kind ~= 2 then
	fail("same-kind count is " .. tostring(kind))
end

do
	local function mk(level)
		return { petId = "p", element = "Fire", quality = "Normal", level = level, maxLevel = 5 }
	end
	local four = { mk(1), mk(2), mk(1), mk(3) }
	if LevelPresentation.sameKindCount(four, four[1], { requireMaxLevel = false }) ~= 4 then
		fail("anyLevel same-kind count should be 4")
	end
	if LevelPresentation.sameKindCount(four, four[1]) ~= 0 then
		fail("default same-kind count must still require max level")
	end
end

print(
	string.format(
		"upgrade factor %.2f, Lv5 cum %d, Lv10 cum %d, cap %d",
		factor,
		constants.upgradeCumulative(5),
		constants.upgradeCumulative(10),
		maxLevel
	)
)
print("upgrade costs ok")
