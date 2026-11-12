--!strict
-- PR #6 static-review checks. Run from the repo root:
--   lune run tests/pr6_review.luau

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local function server(name: string): any
	return require("../src/Server/" .. name)
end

local fs = require("@lune/fs")

local pets = cfg("Pets")
local qualities = cfg("Qualities")
local elements = cfg("Elements")
local constants = shared("Constants")
local DesignTables = shared("DesignTables")
local ProfileFactory = shared("ProfileFactory")
local SquadPlan = shared("SquadPlan")
local CombatPipeline = server("CombatPipeline")
local WaveRunner = server("WaveRunner")
local rogueCards = cfg("RogueCards")

local function fail(message: string)
	error(message, 2)
end

local function compose(pet: any, rogue: any): any
	return CombatPipeline.compose({
		pet = pet,
		instance = {
			quality_mutation = "Normal",
			element_mutation = pet.element_default,
			level = 1,
			equip_slots = {},
			event_traits = {},
		},
		gems = {},
		morphsById = {},
		qualitiesById = qualities.byId,
		elements = elements,
		cosmeticsById = {},
		fusionsById = {},
		gemSets = { list = {} },
		flags = cfg("FeatureFlags"),
		constants = constants,
		targetElement = pet.element_default,
		rogue = rogue,
	})
end

local melee = pets.byId.pet_01
local ranged = pets.byId.pet_02
local aoe = pets.byId.pet_04
local longRange = pets.byId.pet_08
if melee.range_class ~= "Melee" or ranged.range_class ~= "Ranged" then
	fail("expected pet_01 Melee and pet_02 Ranged")
end

local card = rogueCards.byId.card_range
if card == nil or card.stat.range_add ~= 3 then
	fail("card_range no longer grants range_add 3")
end
local bonus = { range_add = card.stat.range_add }
if melee.attack_range ~= 9 or pets.byId.pet_05.attack_range ~= 9 then
	fail(
		"melee attack_range should be 9, got "
			.. tostring(melee.attack_range)
			.. " and "
			.. tostring(pets.byId.pet_05.attack_range)
	)
end
if melee.base_range ~= 12 or pets.byId.pet_05.base_range ~= 8 then
	fail("base_range was rewritten")
end
local meleeReach = compose(melee, bonus).range
if meleeReach ~= 9 then
	fail("melee absorbed range_add: " .. tostring(meleeReach))
end
if meleeReach > 10 then
	fail("melee range is above 10: " .. tostring(meleeReach))
end
local inflated = table.clone(melee)
inflated.attack_range = 14
if compose(inflated, bonus).range ~= 10 then
	fail("melee cap did not hold at 10")
end
if compose(ranged, bonus).range ~= ranged.attack_range + 3 then
	fail("ranged did not gain range_add")
end
if compose(aoe, bonus).range ~= aoe.attack_range + 3 then
	fail("RangedAoE did not gain range_add")
end
if compose(longRange, bonus).range ~= longRange.attack_range + 3 then
	fail("RangedLong did not gain range_add")
end
if compose(melee, {}).range ~= melee.attack_range then
	fail("empty rogue changed melee range")
end
print(
	string.format(
		"rogue range_add=%s melee stays %s; ranged %s -> %s",
		tostring(card.stat.range_add),
		tostring(meleeReach),
		tostring(ranged.attack_range),
		tostring(compose(ranged, bonus).range)
	)
)

local petZ = WaveRunner.petZ()
if petZ ~= 18 then
	fail("pet z moved: " .. tostring(petZ))
end
if WaveRunner.leakZ() ~= 46 or WaveRunner.baseLineZ() ~= WaveRunner.leakZ() then
	fail("base line z is not 46 / leakZ")
end
if not (WaveRunner.enemySpawnZ(0) < petZ and petZ < WaveRunner.baseLineZ()) then
	fail("order must be spawn < pet < base line (enemies walk +z)")
end
if constants.SQUAD_SIZE ~= 6 then
	fail("SQUAD_SIZE is " .. tostring(constants.SQUAD_SIZE))
end
local expectedSlots = { -17.5, -10.5, -3.5, 3.5, 10.5, 17.5 }
for index, expected in expectedSlots do
	local x = WaveRunner.petSlotX(index, 6)
	if math.abs(x - expected) > 1e-9 then
		fail("slot " .. tostring(index) .. " x is " .. tostring(x))
	end
end
local seenColumn = { [-5] = false, [0] = false, [5] = false }
for spawned = 1, 6 do
	local x = WaveRunner.enemyLaneX(spawned)
	if seenColumn[x] == nil then
		fail("enemy column " .. tostring(x))
	end
	seenColumn[x] = true
	local z = WaveRunner.enemySpawnZ(spawned)
	if z > -22 or z < -28 or (-22 - z) % 2 ~= 0 then
		fail("enemy spawn z " .. tostring(z))
	end
end
for column, seen in seenColumn do
	if seen ~= true then
		fail("missing enemy column " .. tostring(column))
	end
end

local function assertEdge(petX: number, enemyX: number, reach: number)
	local z = WaveRunner.firstHitZ(petX, enemyX, reach)
	if z == nil then
		fail(string.format("expected a hit z for dx=%s reach=%s", tostring(petX - enemyX), tostring(reach)))
	end
	local edge = math.sqrt(WaveRunner.dist2(petX, petZ, enemyX, z :: number))
	if edge - reach > 1e-6 then
		fail("first hit z is outside reach")
	end
	if not WaveRunner.inReach(petX, petZ, enemyX, (z :: number) + 0.01, reach) then
		fail("just inside the edge is out of reach")
	end
	if WaveRunner.inReach(petX, petZ, enemyX, (z :: number) - 0.05, reach) then
		fail("still in reach past the edge")
	end
	return z :: number
end

local aligned = assertEdge(0, 0, 28)
if math.abs(aligned - (petZ - 28)) > 1e-6 then
	fail("aligned 28 fires at " .. tostring(aligned))
end
print(string.format("aligned ranged 28 first fires at enemy z=%.4f (pet z=%.1f)", aligned, petZ))

local inner = WaveRunner.innerSlotXs()
local outer = WaveRunner.outerSlotXs()
if math.abs(inner[1] - -3.5) > 1e-9 or math.abs(inner[2] - 3.5) > 1e-9 then
	fail("inner slots are not x=±3.5")
end
if
	math.abs(outer[1] - -10.5) > 1e-9
	or math.abs(outer[2] - 10.5) > 1e-9
	or math.abs(outer[3] - -17.5) > 1e-9
	or math.abs(outer[4] - 17.5) > 1e-9
then
	fail("outer slots are not x=±10.5 then ±17.5")
end

local function assertMeleeInner(classes: { string }, label: string)
	local xs = WaveRunner.assignSlotXs(classes)
	for index, className in classes do
		local x = xs[index]
		local onInner = math.abs(x - -3.5) < 1e-9 or math.abs(x - 3.5) < 1e-9
		local onOuter = math.abs(math.abs(x) - 10.5) < 1e-9 or math.abs(math.abs(x) - 17.5) < 1e-9
		if className == "Melee" and not onInner then
			fail(label .. " put melee at " .. tostring(x))
		end
		if className == "Melee" and onOuter then
			fail(label .. " put melee on an outer slot")
		end
		if className ~= "Melee" and not onInner and not onOuter then
			fail(label .. " ranged left the 6-slot line")
		end
	end
	return xs
end

local mixed = assertMeleeInner({ "Melee", "Ranged", "Melee", "RangedLong" }, "mixed")
if mixed[1] ~= -3.5 or mixed[3] ~= 3.5 or mixed[2] ~= -10.5 or mixed[4] ~= 10.5 then
	fail(
		"mixed squad slots "
			.. tostring(mixed[1])
			.. ","
			.. tostring(mixed[2])
			.. ","
			.. tostring(mixed[3])
			.. ","
			.. tostring(mixed[4])
	)
end
local oneMelee = assertMeleeInner({ "Ranged", "Melee", "RangedAoE", "Ranged" }, "one melee")
if oneMelee[2] ~= -3.5 then
	fail("single melee was not on an inner slot")
end
local allRanged = assertMeleeInner({ "Ranged", "Ranged", "RangedAoE", "RangedLong" }, "all ranged")
if allRanged[1] ~= -10.5 or allRanged[2] ~= 10.5 then
	fail("ranged did not take the outer slots first")
end
local meleeSave = ProfileFactory.new(constants)
for index = 1, 4 do
	ProfileFactory.addPet(meleeSave, {
		pet_id = if index % 2 == 0 then "pet_05" else "pet_01",
		quality_mutation = "Normal",
		element_mutation = "grass",
		level = 5 - index,
	})
end
ProfileFactory.addPet(meleeSave, {
	pet_id = "pet_01",
	quality_mutation = "Normal",
	element_mutation = "grass",
	level = 1,
})
local meleeBundle = {
	pets = pets,
	constants = constants,
	flags = cfg("FeatureFlags"),
	waves = cfg("Waves"),
}
local opened = SquadPlan.resolve(meleeSave, meleeBundle)
if #opened.squad == 0 or #opened.squad > 6 then
	fail("four melee save fielded " .. tostring(#opened.squad))
end
local openedClasses = {}
local openedMelee = 0
for index, instance in opened.squad do
	local className = pets.byId[instance.pet_id].range_class
	openedClasses[index] = className
	if className == "Melee" then
		openedMelee += 1
	end
end
if openedMelee > 2 then
	fail("four melee save kept " .. tostring(openedMelee) .. " melee")
end
local openedSlots = WaveRunner.assignSlotXs(openedClasses)
for index, className in openedClasses do
	if className == "Melee" then
		local x = openedSlots[index]
		if math.abs(math.abs(x) - 3.5) > 1e-9 then
			fail("auto-swapped melee stood at " .. tostring(x))
		end
	end
end
local matchOk, matchWhy = WaveRunner.start({ UserId = 11, Parent = nil }, meleeSave, {
	bundle = meleeBundle,
	spawn = function(callback: () -> ())
		callback()
	end,
	log = function(_: string) end,
	push = function() end,
})
if matchOk ~= true or matchWhy ~= "ok" then
	fail("four melee save did not start: " .. tostring(matchWhy))
end
if string.find(fs.readFile("src/Server/WaveRunner.lua"), "assignSlotXs(rangeClasses)", 1, true) == nil then
	fail("the match loop is not using assignSlotXs")
end
print("four melee save opens with at most 2 melee on x=±3.5")

local meleeReachBand = 9
for _, petX in inner do
	for _, enemyX in { -5, 0, 5 } do
		local z = WaveRunner.firstHitZ(petX, enemyX, meleeReachBand)
		if z == nil then
			fail(string.format("inner melee x=%s cannot reach column %s at range 9", tostring(petX), tostring(enemyX)))
		end
		assertEdge(petX, enemyX, meleeReachBand)
	end
end
if WaveRunner.firstHitZ(10.5, 0, meleeReachBand) ~= nil then
	fail("outer x=10.5 can melee the center column at range 9")
end
local rangedFar = assertEdge(10.5, -5, 22)
print(string.format("inner melee range 9 reaches all three columns; outer ranged 22 hits x=-5 at z=%.2f", rangedFar))

if WaveRunner.projectileLength() < 1.5 then
	fail("projectile length " .. tostring(WaveRunner.projectileLength()))
end
if math.abs(WaveRunner.projectileLife(0) - 0.3) > 1e-9 then
	fail("flight time dropped under 0.3s")
end
if math.abs(WaveRunner.projectileLife(9) - 0.3) > 1e-9 then
	fail("melee-length shot is shorter than 0.3s")
end
if math.abs(WaveRunner.projectileLife(22) - 0.3) > 1e-9 then
	fail("22 stud shot should sit on the 0.3s floor")
end
if math.abs(WaveRunner.projectileLife(36) - (36 / 80)) > 1e-9 then
	fail("36 stud life is not distance/80")
end
if math.abs(WaveRunner.projectileLife(36) - 0.45) > 1e-9 then
	fail("36 stud shot is not about 0.45s")
end
local shotSource = fs.readFile("src/Server/WaveRunner.lua")
if string.find(shotSource, "Trail", 1, true) == nil or string.find(shotSource, "HitFlash", 1, true) == nil then
	fail("projectile is missing a trail or a hit flash")
end
if string.find(shotSource, "colorFor(attack.element)", 1, true) == nil then
	fail("projectile is not using the element color")
end
print(
	string.format(
		"projectile length=%.1f life 22=%.3fs 36=%.3fs",
		WaveRunner.projectileLength(),
		WaveRunner.projectileLife(22),
		WaveRunner.projectileLife(36)
	)
)

if constants.MAX_LEVEL ~= 10 then
	fail("max level is " .. tostring(constants.MAX_LEVEL))
end
if constants.LEVEL_COST_FACTOR < 1.25 or constants.LEVEL_COST_FACTOR > 1.35 then
	fail("LEVEL_COST_FACTOR left the 1.25-1.35 band: " .. tostring(constants.LEVEL_COST_FACTOR))
end
local profile = ProfileFactory.new(constants)
profile.coins = 100000
local leveled = ProfileFactory.addPet(profile, {
	pet_id = "pet_01",
	quality_mutation = "Normal",
	element_mutation = "grass",
	level = 1,
})
local spent = 0
for _ = 1, constants.MAX_LEVEL - 1 do
	local before = profile.coins
	local ok, reason = ProfileFactory.tryLevel(profile, leveled.instance_id, constants)
	if ok ~= true then
		fail("level failed: " .. tostring(reason))
	end
	spent += before - profile.coins
end
local capped, capReason = ProfileFactory.tryLevel(profile, leveled.instance_id, constants)
if capped ~= false or capReason ~= "max_level" then
	fail("level cap did not stick: " .. tostring(capReason))
end
if spent ~= constants.upgradeCumulative(constants.MAX_LEVEL) then
	fail("level spend " .. tostring(spent) .. " != " .. tostring(constants.upgradeCumulative(constants.MAX_LEVEL)))
end
print(
	string.format(
		"level cost factor %.2f, 1->%d costs %d coins",
		constants.LEVEL_COST_FACTOR,
		constants.MAX_LEVEL,
		spent
	)
)

local waveSource = fs.readFile("src/Server/WaveRunner.lua")
local scaleExpr = "(1 + (waveIndex - 1) * 0.08)"
if string.find(waveSource, scaleExpr, 1, true) == nil then
	fail("enemy hp scale expression changed")
end
if string.find(waveSource, "hp_mult", 1, true) == nil then
	fail("wave hp_mult is not stacked on the 0.08 scale")
end
local constantsSource = fs.readFile("src/ReplicatedStorage/Shared/Constants.lua")
if string.find(constantsSource, "LEVEL_COST_FACTOR = upgrade.level_cost_factor", 1, true) == nil then
	fail("LEVEL_COST_FACTOR is not loaded from the upgrade csv")
end
print("enemy hp scale is still 1+(wave-1)*0.08, with hp_mult stacked on top")

if DesignTables.WAIT_SECONDS ~= 5 then
	fail("design table wait is " .. tostring(DesignTables.WAIT_SECONDS))
end

local started = os.clock()
local waitedName = nil
local waitedTimeout = nil
local missing = {
	FindFirstChild = function(_self, _name)
		return nil
	end,
	WaitForChild = function(_self, name, timeout)
		waitedName = name
		waitedTimeout = timeout
		return nil
	end,
}
local missingOk, missingErr = pcall(function()
	DesignTables.readInstance(missing, "PetsCsv")
end)
local elapsed = os.clock() - started
if missingOk then
	fail("missing DesignTables child returned instead of erroring")
end
if waitedName ~= "PetsCsv" or waitedTimeout ~= DesignTables.WAIT_SECONDS then
	fail("WaitForChild was not called with a finite timeout: " .. tostring(waitedTimeout))
end
if elapsed > 1 then
	fail("missing table waited " .. tostring(elapsed) .. "s")
end
local missingText = tostring(missingErr)
if string.find(missingText, "PetsCsv", 1, true) == nil or string.find(missingText, "5", 1, true) == nil then
	fail("missing-table error is " .. missingText)
end
print("missing PetsCsv errors in " .. string.format("%.3fs", elapsed) .. " with a 5s timeout")

local waits = 0
local present = {
	FindFirstChild = function(_self, _name)
		return { Value = "pet_id\n" }
	end,
	WaitForChild = function(_self, _name, _timeout)
		waits += 1
		return nil
	end,
}
local text = DesignTables.readText(present, "GrowthCsv")
if text ~= "pet_id\n" or waits ~= 0 then
	fail("present StringValue should not wait")
end

local emptyOk, emptyErr = pcall(function()
	DesignTables.readText({
		FindFirstChild = function()
			return { Value = "" }
		end,
		WaitForChild = function()
			return nil
		end,
	}, "GrowthCsv")
end)
if emptyOk or string.find(tostring(emptyErr), "StringValue", 1, true) == nil then
	fail("empty csv value was accepted: " .. tostring(emptyErr))
end

local tableOk, tableErr = pcall(function()
	DesignTables.readText({
		FindFirstChild = function()
			return { Value = {} }
		end,
		WaitForChild = function()
			return nil
		end,
	}, "PetsCsv")
end)
if tableOk or string.find(tostring(tableErr), "StringValue", 1, true) == nil then
	fail("non-string csv value was accepted: " .. tostring(tableErr))
end

local project = fs.readFile("default.project.json")
local required = {
	'"pattern": "*.csv"',
	'"use": "text"',
	'"PetsCsv"',
	'"GrowthCsv"',
	"design/tables/MVP-pets.csv",
	"design/tables/MVP-成长公式-给工程.csv",
	'"UpgradeCsv"',
	"design/tables/MVP-upgrade-costs.csv",
}
for _, snippet in required do
	if string.find(project, snippet, 1, true) == nil then
		fail("default.project.json is missing " .. snippet)
	end
end
print("syncRules map *.csv to text; PetsCsv and GrowthCsv paths are present")

if constants.DEBUG_WAVE_TIMING ~= false or constants.DEBUG_MELEE_CONTACT ~= false then
	fail("match debug switches default on")
end
local waveLine = WaveRunner.formatWaveDebug({
	match = 1,
	wave = 2,
	ticks = 10,
	waits = 9,
	wall = 2,
	waitWall = 1.8,
	matchTick = 0.2,
	spawnInterval = 0.8,
	spawnAt = { 10, 10.8, 11.6 },
	waveStart = 9.95,
})
local expectWave =
	"[CutePetsVsBrainrot][debug.wave] match=1 wave=2 ticks=10 waits=9 wall_s=2.000 wait_wall_s=1.800 wait_mean_s=0.200 match_tick=0.200 spawn_interval=0.800 spawns=3 first_spawn_clock=10.000 first_spawn_offset_s=0.050 spawn_gaps_s=0.800,0.800"
if waveLine ~= expectWave then
	fail("wave debug line is " .. waveLine)
end
local tickLine = WaveRunner.formatWaveTicksDebug({
	match = 1,
	wave = 1,
	firstSpawn = 10,
	tickDt = { 0.201, 0.199, 0.200 },
})
local expectTicks =
	"[CutePetsVsBrainrot][debug.wave.ticks] match=1 wave=1 n=3 first_spawn_clock=10.000 tick_dt=0.201,0.199,0.200"
if tickLine ~= expectTicks then
	fail("wave tick line is " .. tickLine)
end
local meleeLine = WaveRunner.formatMeleeDebug({
	match = 1,
	wave = 2,
	swings = {
		{ label = "pet_01#inst_1", count = 2 },
		{ label = "pet_05#inst_2", count = 0 },
	},
	hits = {
		{ id = "br_sprout_lump", spawnIndex = 1, count = 1 },
		{ id = "br_sprout_lump", spawnIndex = 2, count = 0 },
	},
})
local expectMelee =
	"[CutePetsVsBrainrot][debug.melee] match=1 wave=2 swings pet_01#inst_1=2 pet_05#inst_2=0 hits br_sprout_lump#1=1 br_sprout_lump#2=0"
if meleeLine ~= expectMelee then
	fail("melee debug line is " .. meleeLine)
end
if
	string.find(waveSource, "if debugWave then", 1, true) == nil
	or string.find(waveSource, "if debugMelee then", 1, true) == nil
then
	fail("debug prints are not behind the switches")
end
print("match debug switches default off")

print("pr6 review ok")
