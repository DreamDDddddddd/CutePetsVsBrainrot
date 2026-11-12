--!strict
-- Runtime follows the design CSVs. Run from the repo root:
--   lune run tests/design_runtime.luau

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local function server(name: string): any
	return require("../src/Server/" .. name)
end

local pets = cfg("Pets")
local qualities = cfg("Qualities")
local elements = cfg("Elements")
local constants = shared("Constants")
local CombatPipeline = server("CombatPipeline")

local RANGED = { Ranged = true, RangedAoE = true, RangedLong = true }
local MELEE_MIN = 6
local MELEE_MAX = 10
local RANGED_MIN = 22

local function fail(message: string)
	error(message, 2)
end

local function compose(pet: any, level: number, qualityId: string): any
	return CombatPipeline.compose({
		pet = pet,
		instance = {
			quality_mutation = qualityId,
			element_mutation = pet.element_default,
			level = level,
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
		rogue = {},
	})
end

local melee = 0
local ranged = 0
for _, pet in pets.list do
	if pet.enabled == true then
		local className = pet.range_class
		local reach = pet.attack_range
		if className == "Melee" then
			melee += 1
			if type(reach) ~= "number" or reach < MELEE_MIN or reach > MELEE_MAX then
				fail(
					pet.id
						.. " Melee attack_range "
						.. tostring(reach)
						.. " is outside "
						.. tostring(MELEE_MIN)
						.. "-"
						.. tostring(MELEE_MAX)
				)
			end
		elseif RANGED[className] == true then
			ranged += 1
			if type(reach) ~= "number" or reach < RANGED_MIN then
				fail(
					pet.id
						.. " "
						.. tostring(className)
						.. " attack_range "
						.. tostring(reach)
						.. " is below "
						.. tostring(RANGED_MIN)
				)
			end
		else
			fail(pet.id .. " range_class " .. tostring(className) .. " is not Melee or ranged")
		end
		local preview = compose(pet, 1, "Normal")
		if preview.range ~= reach then
			fail(pet.id .. " combat range " .. tostring(preview.range) .. " is not attack_range " .. tostring(reach))
		end
		if preview.range == pet.base_range and pet.base_range ~= reach then
			fail(pet.id .. " combat range still follows base_range")
		end
		print(
			string.format(
				"%s %s attack_range=%s base_range=%s (base_range unused)",
				pet.id,
				className,
				tostring(reach),
				tostring(pet.base_range)
			)
		)
	end
end
if melee == 0 or ranged == 0 then
	fail(
		"enabled pets need both Melee and a ranged class, got melee="
			.. tostring(melee)
			.. " ranged="
			.. tostring(ranged)
	)
end

if constants.GOLD_MULT ~= qualities.byId.Gold.stat_multiplier then
	fail(
		"CSV gold_mult "
			.. tostring(constants.GOLD_MULT)
			.. " does not match Qualities.Gold "
			.. tostring(qualities.byId.Gold.stat_multiplier)
	)
end
if constants.GOLD_MULT < qualities.byId.Normal.stat_multiplier then
	fail("gold multiplier is below Normal")
end

local sample = pets.byId.pet_02
local previous = nil
local maxLevel = constants.MAX_LEVEL
if type(maxLevel) ~= "number" or maxLevel < 2 then
	fail("max_level from the growth csv is " .. tostring(maxLevel))
end
for level = 1, maxLevel do
	local damage = compose(sample, level, "Normal").damage
	local expected = sample.base_atk * (constants.LEVEL_GROWTH_MULT ^ (level - 1))
	local sameElement = elements.relations.same
	expected *= qualities.byId.Normal.stat_multiplier * sameElement
	if math.abs(damage - expected) > 1e-6 then
		fail(
			sample.id
				.. " level "
				.. tostring(level)
				.. " damage "
				.. tostring(damage)
				.. " expected "
				.. tostring(expected)
		)
	end
	if previous ~= nil and not (damage > previous) then
		fail(
			sample.id
				.. " level "
				.. tostring(level)
				.. " damage "
				.. tostring(damage)
				.. " is not above "
				.. tostring(previous)
		)
	end
	previous = damage
	print(string.format("%s level %d damage=%.4f", sample.id, level, damage))
end

local gold = compose(sample, 1, "Gold").damage
local normal = compose(sample, 1, "Normal").damage
if gold + 1e-6 < normal then
	fail("gold damage is below normal")
end

print(
	string.format(
		"growth x%.4f through level %d is %.4f times base",
		constants.LEVEL_GROWTH_MULT,
		maxLevel,
		constants.LEVEL_GROWTH_MULT ^ (maxLevel - 1)
	)
)
print("design runtime ok")
