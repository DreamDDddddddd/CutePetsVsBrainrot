--!strict
-- E-GEM-ATK-01: GT-01..04, 06, 08..13 (+ GT-05 warp). Run: lune run tests/gem_atk_01
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local GemTraits = require("../src/ReplicatedStorage/Shared/GemTraits") :: any
local BaseHp = require("../src/ReplicatedStorage/Shared/BaseHp") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local CombatPipeline = require("../src/Server/CombatPipeline") :: any
local GemService = require("../src/Server/GemService") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end
local function eq(a: any, b: any, name: string)
	check(name .. " (" .. tostring(a) .. ")", a == b)
end

local gems, morphs, pets = cfg("Gems"), cfg("GemMorphs"), cfg("Pets")
local flags = cfg("FeatureFlags")
local traits = gems.traits

local function compose(rows: { any }, tr: any?): any
	return CombatPipeline.compose({
		pet = pets.byId.pet_02,
		instance = { quality_mutation = "Normal", element_mutation = "fire", sockets = {}, equip_slots = {}, level = 1 },
		gems = rows,
		morphsById = morphs.byId,
		qualitiesById = cfg("Qualities").byId,
		elements = cfg("Elements"),
		cosmeticsById = cfg("Cosmetics").byId,
		fusionsById = cfg("Fusions").byId,
		gemSets = cfg("GemSets"),
		gemTraits = tr or traits,
		flags = flags,
		constants = constants,
		targetElement = "grass",
		rogue = {},
		codex_bonus = 0,
	})
end

-- GT-01 table: placeholder keys, no targetMode
for _, key in { "pierce_max_extra", "aoe_radius_studs", "warp_proc_chance", "warp_proc_cd_s", "warp_affects_elite" } do
	check("GT-01 key " .. key, traits[key] ~= nil)
end
eq(traits.pierce_max_extra, 2, "GT-01 pierce_max_extra")
eq(traits.cdr_min_cooldown_beats, 1, "GT-01 cdr_min")
eq(traits.heal_stack_mode, "max", "GT-01 heal_stack_mode")
eq(traits.form_slot_mutex, true, "GT-01 form_slot_mutex")
eq(traits.targeting_player_menu, false, "GT-01/10 no player menu")
eq(traits.wave_regen_default, 0, "GT-01 wave regen 0")
eq(traits.warp_affects_elite, false, "GT-06 elite flag")
for _, id in { "gem_pierce", "gem_aoe", "gem_warp", "gem_base_heal", "gem_haste_green" } do
	check("GT-01 row " .. id, gems.byId[id] ~= nil and gems.byId[id].enabled == true)
end
check("GT-01 reserved pierce stone stays off", gems.byId.gem_morph_pierce.enabled == false)

-- GT-03 pierce
local base = compose({})
local pierce = compose({ gems.byId.gem_pierce })
eq(base.hit.mode, pets.byId.pet_02.hit.mode, "GT-03 no stone keeps default mode")
eq(base.hit.pierce_count, pets.byId.pet_02.hit.pierce_count, "GT-03 no stone keeps count")
eq(pierce.hit.mode, "pierce", "GT-03 stone writes mode")
eq(pierce.hit.pierce_count, 1 + traits.pierce_max_extra, "GT-03 count = 1 + extra")
local capped = table.clone(traits)
capped.pierce_max_extra = 1
eq(compose({ gems.byId.gem_pierce }, capped).hit.pierce_count, 2, "GT-03 cap from table")

-- GT-04 aoe + volley
local aoe = compose({ gems.byId.gem_aoe })
eq(aoe.hit.mode, "aoe", "GT-04 aoe mode")
eq(aoe.hit.aoe_radius, traits.aoe_radius_studs, "GT-04 radius from table")
check("GT-04 aoe_factor < 1", aoe.hit.aoe_factor < 1)
local split = compose({ gems.byId.gem_morph_split })
eq(split.hit.pellets, 3, "GT-04 split pellets")
eq(base.hit.pellets, nil, "GT-04 no pellets by default")

-- GT-12 form mutex (morph exclusives both ways) and best-of numbers
for _, a in { "gem_pierce", "gem_aoe", "gem_morph_split", "gem_morph_bounce" } do
	for _, b in { "gem_pierce", "gem_aoe", "gem_morph_split", "gem_morph_bounce" } do
		if a ~= b then
			local ga, gb = gems.byId[a], gems.byId[b]
			check(
				"GT-12 mutex " .. a .. "/" .. b,
				table.find(ga.exclusive_with, gb.morph_id) ~= nil or table.find(gb.exclusive_with, ga.morph_id) ~= nil
			)
		end
	end
end
local sockProfile = ProfileFactory.new(constants)
ProfileFactory.addMaterial(sockProfile, { id = "mat_shard", count = 99, kind = "mat", display_name = "x" })
local pet = ProfileFactory.addPet(
	sockProfile,
	{ pet_id = "pet_02", quality_mutation = "Normal", element_mutation = "fire", level = 1 }
)
local ctx = { flags = flags, gems = gems }
local pg = GemService.craft(sockProfile, "gem_pierce", ctx)
local ag = GemService.craft(sockProfile, "gem_aoe", ctx)
local wg = GemService.craft(sockProfile, "gem_warp", ctx)
local hg = GemService.craft(sockProfile, "gem_base_heal", ctx)
eq(GemService.socket(sockProfile, pet.instance_id, pg.gem.instance_id, ctx).ok, true, "GT-02 socket pierce")
eq(pet.sockets.claw, pg.gem.instance_id, "GT-02 same sockets table")
eq(GemService.socket(sockProfile, pet.instance_id, ag.gem.instance_id, ctx).ok, true, "GT-12 same claw slot replaces")
eq(pet.sockets.claw, ag.gem.instance_id, "GT-12 aoe replaced pierce")
eq(GemService.socket(sockProfile, pet.instance_id, wg.gem.instance_id, ctx).ok, true, "GT-02 socket warp")
eq(GemService.socket(sockProfile, pet.instance_id, hg.gem.instance_id, ctx).ok, true, "GT-02 socket heal")
local bundle: any = {
	gems = gems,
	morphs = morphs,
	pets = pets,
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	cosmetics = cfg("Cosmetics"),
	fusions = cfg("Fusions"),
	gemSets = cfg("GemSets"),
	flags = flags,
	constants = constants,
}
local snap = CombatPipeline.forInstance(sockProfile, pet, bundle, "grass", {}, nil)
eq(snap.hit.mode, "aoe", "GT-02 sockets reach combat hit")
check("GT-02 warp reaches hit", snap.hit.warp ~= nil)
eq(snap.hit.support_heal, 1, "GT-02 heal reaches hit")
check("GT-08 haste gem lowers cooldown", compose({ gems.byId.gem_haste_green }).cooldown < base.cooldown)
check("GT-02 deployed 6 unchanged", constants.SQUAD_SIZE == nil or constants.SQUAD_SIZE == 6)

-- GT-08 cooldown: best-of, floor, base never raised
local fast = { stats = { cooldown_mult = 0.5 } }
local slow = { stats = { cooldown_mult = 0.9 } }
local both = compose({ fast, slow })
local onlyFast = compose({ fast })
check("GT-08/12 two haste gems take best", math.abs(both.cooldown - onlyFast.cooldown) < 1e-9)
local floored = table.clone(traits)
floored.cdr_min_cooldown_beats = 100
eq(compose({ fast }, floored).cooldown, pets.byId.pet_02.base_cooldown, "GT-08 floor never raises above base")
local tinyFloor = GemTraits.floorCooldown(1.2, 0.01, traits, constants.MATCH_TICK)
check("GT-08 floor = beats*tick", math.abs(tinyFloor - traits.cdr_min_cooldown_beats * constants.MATCH_TICK) < 1e-9)
eq(GemTraits.floorCooldown(1.2, 0.9, traits, constants.MATCH_TICK), 0.9, "GT-08 above floor untouched")

-- GT-09 heal: only when socketed, max of sources, beginWave no refill
eq(base.hit.support_heal, 0, "GT-09 no gem no heal")
local h2 = { stats = { base_heal_per_attack = 3 } }
eq(compose({ gems.byId.gem_base_heal, h2 }).hit.support_heal, 3, "GT-09 best of two heals")
eq(BaseHp.beginWave(100, 3), 100, "GT-09 beginWave keeps hp")
eq(BaseHp.beginWave(1, 7), 1, "GT-09 beginWave no refill")

-- GT-05 / GT-06 warp
local warp = GemTraits.warpOf({ gems.byId.gem_warp }, traits)
check("GT-05 warp built", warp ~= nil)
local always = function()
	return 0
end
local never = function()
	return 0.999
end
local grunt = { alive = true, z = -20, spawnZ = -30 }
eq(GemTraits.warpRoll(warp, grunt, 10, never), 0, "GT-05 roll miss")
eq(GemTraits.warpRoll(warp, grunt, 10, always), traits.warp_push_studs, "GT-05 minion pushed")
eq(grunt.z, -26, "GT-05 z moved back")
eq(GemTraits.warpRoll(warp, grunt, 10.1, always), 0, "GT-05 proc cd limits")
eq(GemTraits.warpRoll(warp, grunt, 10.6, always), 4, "GT-05 clamped at spawn z")
eq(grunt.z, -30, "GT-05 not behind spawn")
local elite = { alive = true, isElite = true, z = -20, spawnZ = -30 }
local boss = { alive = true, isBoss = true, z = -20, spawnZ = -30 }
eq(GemTraits.warpRoll(warp, elite, 99, always), 0, "GT-06 elite immune")
eq(GemTraits.warpRoll(warp, boss, 99, always), 0, "GT-06 boss immune")
eq(elite.z, -20, "GT-06 elite not moved")
eq(GemTraits.warpRoll(warp, { alive = true, holding = true, z = 46 }, 99, always), 0, "GT-05 holder stays")
check("GT-06 explained on card", string.find(GemTraits.cardText(gems.byId.gem_warp), "精英", 1, true) ~= nil)
check("GT-05 selectable untouched", grunt.unselectable == nil and grunt.alive == true)

-- GT-10/11/13 static scans
local function read(path: string): string
	return fs.readFile(path)
end
local wr = read("src/Server/WaveRunner.lua")
check("GT-11 First sort key unchanged", string.find(wr, "return a.enemy.z > b.enemy.z", 1, true) ~= nil)
local files = {
	"src/Server/WaveRunner.lua",
	"src/Server/CombatPipeline.lua",
	"src/Server/GemService.lua",
	"src/ReplicatedStorage/Shared/GemTraits.lua",
	"src/ReplicatedStorage/Config/Gems.lua",
	"src/ReplicatedStorage/Config/GemMorphs.lua",
	"src/ReplicatedStorage/Shared/StateView.lua",
}
for _, path in files do
	local src = read(path)
	for _, bad in { "pickTarget", "targetMode", "unselectable = true", "unselectable=true" } do
		check("neg " .. path .. " no " .. bad, string.find(src, bad, 1, true) == nil)
	end
end
check(
	"GT-09 beginWave not called with heal",
	string.find(read("src/ReplicatedStorage/Shared/BaseHp.lua"), "return currentHp", 1, true) ~= nil
)
local clientText = ""
for _, name in fs.readDir("src/Client") do
	clientText ..= read("src/Client/" .. name)
end
for _, bad in
	{ "targetMode", "pickTarget", "切换索敌", "索敌模式", '"Strong"', '"Last"', "Strong", "优先打" }
do
	check("GT-10 client lacks " .. bad, string.find(clientText, bad, 1, true) == nil)
end

-- GT-13 gem text
for _, gem in gems.list do
	local text = GemTraits.cardText(gem)
	check("GT-13 " .. gem.id .. " has text", text ~= "")
	for _, bad in { "First", "Last", "Strong", "索敌", "切换", "优先打" } do
		check("GT-13 " .. gem.id .. " no " .. bad, string.find(text, bad, 1, true) == nil)
	end
end
for _, id in { "gem_pierce", "gem_aoe", "gem_morph_split", "gem_haste_green" } do
	check("GT-13 " .. id .. " says attack", string.find(gems.byId[id].desc, "攻击", 1, true) ~= nil)
end
check("GT-13 warp says control", string.find(gems.byId.gem_warp.desc, "控场", 1, true) ~= nil)
check("GT-13 short kids text", #gems.byId.gem_pierce.desc < 120)
check(
	"GT-13 craft list carries elite note",
	string.find(GemTraits.cardText(gems.byId.gem_warp), "无效", 1, true) ~= nil
)

-- w1-5 freeze
local waves = read("src/ReplicatedStorage/Config/Waves.lua")
eq(#waves, 2339, "Waves.lua bytes")
local digest = serde.hash("sha256", waves)
eq(string.sub(digest, 1, 16), "58c18e3a165f9be6", "Waves.lua sha prefix")

if failed > 0 then
	print("gem_atk_01 FAIL count=" .. tostring(failed))
	error("gem_atk_01 failed: " .. tostring(failed))
end
print("gem_atk_01 ok")
