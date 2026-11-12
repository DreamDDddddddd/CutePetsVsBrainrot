--!strict
-- Melee cap at match open. Run from the repo root:
--   lune run tests/squad_field.luau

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
local constants = shared("Constants")
local ProfileFactory = shared("ProfileFactory")
local SquadPlan = shared("SquadPlan")
local WaveRunner = server("WaveRunner")
local LevelPresentation = shared("LevelPresentation")

local function fail(message: string)
	error(message, 2)
end

local bundle = {
	pets = pets,
	constants = constants,
	flags = cfg("FeatureFlags"),
	waves = cfg("Waves"),
}

local function add(profile: any, petId: string, level: number)
	return ProfileFactory.addPet(profile, {
		pet_id = petId,
		quality_mutation = "Normal",
		element_mutation = "grass",
		level = level,
	})
end

local function meleeCount(plan: any): number
	local count = 0
	for _, instance in plan.squad do
		if pets.byId[instance.pet_id].range_class ~= "Melee" then
			fail("squad fielded a non-melee while counting melee")
		end
		count += 1
	end
	return count
end

local function classesOf(plan: any): { string }
	local classes = {}
	for index, instance in plan.squad do
		classes[index] = pets.byId[instance.pet_id].range_class
	end
	return classes
end

-- First four owned pets are all melee, and nothing ranged exists.
local four = ProfileFactory.new(constants)
add(four, "pet_01", 4)
add(four, "pet_05", 4)
add(four, "pet_01", 3)
add(four, "pet_05", 2)
local opened = SquadPlan.resolve(four, bundle)
if #opened.squad ~= 2 then
	fail("four melee opened with " .. tostring(#opened.squad))
end
if meleeCount(opened) ~= 2 then
	fail("four melee did not stay at 2 melee")
end
if
	opened.squad[1].instance_id ~= four.pets[1].instance_id
	or opened.squad[2].instance_id ~= four.pets[2].instance_id
then
	fail("the two melee who sort first were not the ones fielded")
end
if opened.notice ~= "近战位只有2个" then
	fail("drop notice is " .. tostring(opened.notice))
end
WaveRunner.assignSlotXs(classesOf(opened))

local logs = {}
local player = { UserId = 7, Parent = nil }
local started, why = WaveRunner.start(player, four, {
	bundle = bundle,
	spawn = function(callback: () -> ())
		callback()
	end,
	log = function(line: string)
		table.insert(logs, line)
	end,
	push = function() end,
})
if started ~= true or why ~= "ok" then
	fail("four melee start returned " .. tostring(started) .. " " .. tostring(why))
end
local joined = table.concat(logs, "\n")
if string.find(joined, "melee pet has no inner slot", 1, true) ~= nil then
	fail("opening errored on a third melee")
end
if
	string.find(joined, "战斗中断了", 1, true) ~= nil
	and string.find(joined, "近战位只有2个", 1, true) == nil
then
	fail("match interrupted before the melee notice")
end
print("four melee open as 2 and start returns ok")

local third = four.pets[3]
local fielded, fieldNotice = SquadPlan.tryField(four, bundle, third.instance_id)
if fielded ~= false or fieldNotice ~= "近战位只有2个" then
	fail("third melee field result " .. tostring(fielded) .. " " .. tostring(fieldNotice))
end
local afterReject = SquadPlan.resolve(four, bundle)
if #afterReject.squad ~= 2 or meleeCount(afterReject) ~= 2 then
	fail("rejected third melee changed the squad")
end
print("manual third melee is refused")

-- Extras swap for the earliest owned ranged, then the match still opens.
local swap = ProfileFactory.new(constants)
add(swap, "pet_01", 6)
add(swap, "pet_05", 5)
add(swap, "pet_01", 4)
add(swap, "pet_05", 3)
local keepA = add(swap, "pet_02", 2)
local keepB = add(swap, "pet_04", 2)
local fox = add(swap, "pet_02", 1)
local bean = add(swap, "pet_04", 1)
local swapped = SquadPlan.resolve(swap, bundle)
if #swapped.squad ~= 6 then
	fail("replacement squad size " .. tostring(#swapped.squad))
end
local meleeLeft = 0
local names = {}
for _, instance in swapped.squad do
	local template = pets.byId[instance.pet_id]
	if template.range_class == "Melee" then
		meleeLeft += 1
	else
		table.insert(names, template.display_name)
	end
end
local keepAName = pets.byId[keepA.pet_id].display_name
local keepBName = pets.byId[keepB.pet_id].display_name
local foxName = pets.byId[fox.pet_id].display_name
local beanName = pets.byId[bean.pet_id].display_name
if
	meleeLeft ~= 2
	or table.concat(names, "、") ~= keepAName .. "、" .. keepBName .. "、" .. foxName .. "、" .. beanName
then
	fail("replacement left " .. tostring(meleeLeft) .. " melee: " .. table.concat(names, "、"))
end
local expected = "近战位只有2个，已替换为" .. foxName .. "、" .. beanName
if swapped.notice ~= expected then
	fail("replacement notice is " .. tostring(swapped.notice))
end
WaveRunner.assignSlotXs(classesOf(swapped))
print("extra melee replaced by " .. foxName .. "、" .. beanName)

local lobby = fs.readFile("src/Client/Lobby.client.lua")
if lobby:find("四只合成金宠", 1, true) == nil then
	fail("the gold combine button was removed")
end
local combineAt = lobby:find("需要4只同种", 1, true)
local fireAt = lobby:find('fire("CombinePets"', 1, true)
if combineAt == nil or fireAt == nil or combineAt > fireAt then
	fail("combine fires before the four-pet check")
end
local short = LevelPresentation.upgradeControl({
	level = constants.MAX_LEVEL,
	maxLevel = constants.MAX_LEVEL,
	nextLevelCost = nil,
}, 0, 1)
if short.text ~= "需要4只同种" or short.enabled ~= false then
	fail("remaining combine button stayed active")
end

print("squad field ok")
