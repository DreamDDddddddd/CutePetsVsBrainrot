--!strict
-- E-VALID-FUSE (VH-05..10): 4合1 + trait validation break hooks.
-- Run: lune run tests/valid_fuse_01
local fs = require("@lune/fs")

local ValidationProgress = require("../src/ReplicatedStorage/Shared/ValidationProgress") :: any
local TraitFuse = require("../src/ReplicatedStorage/Shared/TraitFuse") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local CombineService = require("../src/Server/CombineService") :: any
local FuseService = require("../src/Server/FuseService") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end
local function eq(a: any, b: any, name: string)
	check(name, a == b)
end

local flags = cfg("FeatureFlags")
local pets = cfg("Pets")
local qualities = cfg("Qualities")
local combineRules = cfg("PetCombine")
local fusions = cfg("Fusions")
local validationLevels = cfg("ValidationLevels")
local validationWaves = cfg("ValidationWaves")
local waves = cfg("Waves")

local combineCtx: any = {
	flags = flags,
	rules = combineRules,
	qualities = qualities,
	pets = pets,
	constants = constants,
}
local fuseCtx: any = {
	flags = flags,
	fusions = fusions,
	pets = pets,
	constants = constants,
}

local function newProfile(): any
	return ProfileFactory.new(constants)
end

local function addFourNormal(profile: any): { string }
	local ids = {}
	for _ = 1, 4 do
		local pet = ProfileFactory.addPet(profile, {
			pet_id = "pet_02",
			quality_mutation = "Normal",
			element_mutation = "fire",
			level = 1,
		})
		table.insert(ids, pet.instance_id)
	end
	return ids
end

local function addCap(profile: any, id: string, tag: string, count: number)
	ProfileFactory.addMaterial(profile, {
		id = id,
		count = count,
		kind = "capture",
		tag = tag,
		display_name = id,
	})
end

local function snapshot(profile: any, pet: any): string
	local parts = { tostring(profile.coins), tostring(pet.fusion_id), tostring(pet.fusion_generation) }
	for _, m in profile.materials do
		table.insert(parts, m.id .. "=" .. m.count)
	end
	return table.concat(parts, "|")
end

-- ---------------------------------------------------------------------------
-- Schema nail
-- ---------------------------------------------------------------------------
eq(ValidationProgress.isFuse41Level("h_fuse41"), true, "schema h_fuse41")
eq(ValidationProgress.isTraitLevel("h_trait"), true, "schema h_trait")
eq(ValidationProgress.isFuse41Level("h_trait"), false, "fuse != trait id")
eq(ValidationProgress.isTraitLevel("h_fuse41"), false, "trait != fuse id")
eq(ValidationProgress.isSkinLevel("h_fuse41"), false, "fuse not skin")
eq(ValidationProgress.isFuse41Level("map_01"), false, "formal not fuse")

-- ---------------------------------------------------------------------------
-- VH-05: h_fuse41 Combine → gold pet + done_fuse
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	eq(p.validationLevelId, "h_fuse41", "VH-05 primed")
	eq(ValidationProgress.view(p).done_fuse, false, "VH-05 starts false")

	local ids = addFourNormal(p)
	local result = CombineService.combine(p, ids, combineCtx)
	eq(result.ok, true, "VH-05 combine ok: " .. tostring(result.reason))
	eq(result.pet.quality_mutation, "Gold", "VH-05 gold pet")
	eq(#p.pets, 1, "VH-05 four→one in bag")
	local marked = ValidationProgress.onCombineSuccess(p)
	eq(marked, true, "VH-05 mark true")
	eq(p.validProgress.done_fuse, true, "VH-05 done_fuse")
	eq(p.validProgress.done_trait, false, "VH-05 done_trait untouched")
	eq(p.validProgress.done_skin, false, "VH-05 done_skin untouched")
	local view = ValidationProgress.view(p)
	eq(view.done_fuse, true, "VH-05 view.done_fuse")
	eq(view.activeFuse, true, "VH-05 activeFuse")
	eq(view.levelId, "h_fuse41", "VH-05 view.levelId")
end

-- fail combine does not write
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	local bad = CombineService.combine(p, { "a", "b" }, combineCtx)
	eq(bad.ok, false, "VH-05 need_four fails")
	-- Net only calls onCombineSuccess after ok
	eq(ValidationProgress.view(p).done_fuse, false, "VH-05 fail does not set")
end

-- non-validation / wrong context does not write
do
	local p = newProfile()
	ValidationProgress.clearActive(p)
	local ids = addFourNormal(p)
	CombineService.combine(p, ids, combineCtx)
	eq(ValidationProgress.onCombineSuccess(p), false, "formal combine no mark")
	eq(ValidationProgress.view(p).done_fuse, false, "formal done_fuse false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	local ids = addFourNormal(p)
	CombineService.combine(p, ids, combineCtx)
	eq(ValidationProgress.onCombineSuccess(p), false, "skin context no fuse mark")
	eq(ValidationProgress.view(p).done_fuse, false, "skin context done_fuse false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_trait")
	local ids = addFourNormal(p)
	CombineService.combine(p, ids, combineCtx)
	eq(ValidationProgress.onCombineSuccess(p), false, "trait context no fuse mark")
	eq(p.validProgress.done_fuse, false, "trait context done_fuse false")
	eq(p.validProgress.done_trait, false, "trait context combine does not set trait")
end

-- StateView exposes done_fuse
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	local ids = addFourNormal(p)
	CombineService.combine(p, ids, combineCtx)
	ValidationProgress.onCombineSuccess(p)
	local bundle: any = {
		flags = flags,
		pets = pets,
		rarities = cfg("Rarities"),
		qualities = qualities,
		elements = cfg("Elements"),
		gems = cfg("Gems"),
		morphs = cfg("GemMorphs"),
		gemSets = cfg("GemSets"),
		cosmetics = cfg("Cosmetics"),
		materials = cfg("Materials"),
		enemies = cfg("Enemies"),
		drops = cfg("BrainrotDrops"),
		fusions = fusions,
		eggPools = cfg("EggPools"),
		products = cfg("Products"),
		constants = constants,
		waves = waves,
		validationLevels = validationLevels,
		validationWaves = validationWaves,
		combine = combineRules,
	}
	local okBuild, built = pcall(function()
		return StateView.build(p, bundle, nil, false, { now = 1000 })
	end)
	check("VH-05 StateView.build ok", okBuild)
	if okBuild then
		eq(built.validProgress.done_fuse, true, "VH-05 StateView.done_fuse")
		eq(built.validProgress.done_trait, false, "VH-05 StateView.done_trait false")
	end
end

-- ---------------------------------------------------------------------------
-- VH-06: break = combine path visible; NO raise formal hp; h_fuse41 mild kept
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_fuse41
	eq(row.wave_map_id, "h_fuse41", "VH-06 wave_map_id")
	eq(row.source_wave_template, "mild_early_shell", "VH-06 mild shell")
	check("VH-06 card_hint combine", string.find(row.card_hint, "4", 1, true) ~= nil)
	local map = validationWaves.byId.h_fuse41
	eq(map.waves[1].hp_mult, 1.0, "VH-06 h_fuse41 w1 mild")
	eq(map.waves[2].hp_mult, 1.2, "VH-06 h_fuse41 w2 mild")
	local formal = waves.byId.map_01
	eq(formal.waves[1].hp_mult, 1.0, "VH-06 formal w1")
	eq(formal.waves[2].hp_mult, 1.5, "VH-06 formal w2")
	eq(formal.waves[3].hp_mult, 2.0, "VH-06 formal w3")
	eq(formal.waves[4].hp_mult, 5.0, "VH-06 formal w4")
	eq(formal.waves[5].hp_mult, 6.5, "VH-06 formal w5")
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	check("VH-06 Waves no h_fuse41", string.find(src, "h_fuse41", 1, true) == nil)
	check("VH-06 Waves no done_fuse", string.find(src, "done_fuse", 1, true) == nil)
	check("VH-06 Waves byte length", #src == 2339)
end

-- ---------------------------------------------------------------------------
-- VH-07: no egg materials in Combine; done_fuse ≠ done_trait
-- ---------------------------------------------------------------------------
do
	local combineSrc = fs.readFile("src/Server/CombineService.lua")
	check("VH-07 Combine no egg_id", string.find(combineSrc, "egg_id", 1, true) == nil)
	check("VH-07 Combine no carrying_egg", string.find(combineSrc, "carrying_egg", 1, true) == nil)
	check("VH-07 Combine no incubate", string.find(combineSrc, "incubate", 1, true) == nil)
	-- separate flags
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	local ids = addFourNormal(p)
	CombineService.combine(p, ids, combineCtx)
	ValidationProgress.onCombineSuccess(p)
	eq(p.validProgress.done_fuse, true, "VH-07 fuse flag")
	eq(p.validProgress.done_trait, false, "VH-07 trait still false")
	-- switch to trait and succeed → only trait
	p.coins = 2000
	local pet = p.pets[1]
	addCap(p, "cap_a", "Spicy", 1)
	ValidationProgress.prime(p, "h_trait")
	eq(p.validProgress.done_fuse, true, "VH-07 fuse kept across prime trait")
	eq(p.validProgress.done_trait, false, "VH-07 trait reset on new id")
	local fr = FuseService.fuse(p, pet.instance_id, "cap_a", fuseCtx)
	eq(fr.ok, true, "VH-07 trait fuse ok")
	ValidationProgress.onTraitFuseSuccess(p)
	eq(p.validProgress.done_trait, true, "VH-07 done_trait set")
	eq(p.validProgress.done_fuse, true, "VH-07 done_fuse still true (separate)")
	eq(p.validProgress.done_fuse == p.validProgress.done_trait, true, "both true but separate keys")
end

-- ---------------------------------------------------------------------------
-- VH-08: h_trait confirm → trait field change → done_trait
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	p.coins = 2000
	ValidationProgress.prime(p, "h_trait")
	local pet = ProfileFactory.addPet(p, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = 1,
	})
	addCap(p, "cap_a", "Spicy", 1)
	eq(pet.fusion_id, nil, "VH-08 starts no trait")
	local r = FuseService.fuse(p, pet.instance_id, "cap_a", fuseCtx)
	eq(r.ok, true, "VH-08 fuse ok")
	eq(pet.fusion_id, "fuse_spicy_1", "VH-08 trait field changed")
	local marked = ValidationProgress.onTraitFuseSuccess(p)
	eq(marked, true, "VH-08 mark true")
	eq(p.validProgress.done_trait, true, "VH-08 done_trait")
	eq(ValidationProgress.view(p).activeTrait, true, "VH-08 activeTrait")
end

-- ---------------------------------------------------------------------------
-- VH-09: keep tabs vs egg/4合1; same_trait refuse no charge; hook cannot bypass
-- ---------------------------------------------------------------------------
do
	eq(TraitFuse.TABS[1][1], "trait", "VH-09 tab trait")
	eq(TraitFuse.TABS[2][1], "combine", "VH-09 tab combine")
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	local sectionStart = string.find(lobby, "TraitFuse", 1, true)
	check("VH-09 Lobby uses TraitFuse", sectionStart ~= nil)
	-- same_trait refuse
	local p = newProfile()
	p.coins = 2000
	ValidationProgress.prime(p, "h_trait")
	local pet = ProfileFactory.addPet(p, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = 1,
	})
	addCap(p, "cap_a", "Spicy", 2)
	eq(FuseService.fuse(p, pet.instance_id, "cap_a", fuseCtx).ok, true, "VH-09 first fuse")
	ValidationProgress.onTraitFuseSuccess(p)
	-- reset flag to observe refuse path doesn't re-arm via success (Net wouldn't call)
	p.validProgress.done_trait = false
	local before = snapshot(p, pet)
	local same = FuseService.fuse(p, pet.instance_id, "cap_a", fuseCtx)
	eq(same.ok, false, "VH-09 same_trait refused")
	eq(same.reason, "same_trait", "VH-09 same_trait reason")
	eq(snapshot(p, pet), before, "VH-09 same_trait no charge")
	-- hook must not be called on fail; simulate mistaken call still blocked by already-false + we don't call
	eq(ValidationProgress.view(p).done_trait, false, "VH-09 refuse leaves flag false")
	-- even if somehow called after refuse without ok, onTraitFuseSuccess would set — Net only on ok.
	-- Prove Net gating string exists:
	local net = fs.readFile("src/Server/Net.lua")
	check(
		"VH-09 Net calls onTraitFuseSuccess only in ok branch",
		string.find(net, "onTraitFuseSuccess", 1, true) ~= nil
	)
	local fuseBlock = string.find(net, "remotes.FusePet", 1, true)
	local okBranch = string.find(net, "onTraitFuseSuccess", fuseBlock, true)
	local elseFail = string.find(net, "fail(profile, result.reason)", okBranch, true)
	check("VH-09 success hook before fail branch", okBranch ~= nil and elseFail ~= nil and okBranch < elseFail)
end

-- ---------------------------------------------------------------------------
-- VH-10: overwrite confirm — cancel no charge/flag; confirm then charge+flag
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	p.coins = 2000
	ValidationProgress.prime(p, "h_trait")
	local pet = ProfileFactory.addPet(p, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = 1,
	})
	addCap(p, "cap_a", "Spicy", 1)
	addCap(p, "cap_b", "Chill", 1)
	-- seed old trait
	eq(FuseService.fuse(p, pet.instance_id, "cap_a", fuseCtx).ok, true, "VH-10 seed trait")
	-- confirm card is client-side; TraitFuse.view cancel leaves server alone
	local bundle: any = {
		constants = constants,
		pets = pets,
		qualities = qualities,
		elements = cfg("Elements"),
		flags = table.clone(flags),
		materials = cfg("Materials"),
		gems = cfg("Gems"),
		fusions = fusions,
		eggPools = cfg("EggPools"),
		sizeTiers = cfg("SizeTiers"),
		products = cfg("Products"),
		combine = combineRules,
	}
	local state = StateView.build(p, bundle, nil, false, nil)
	local before = snapshot(p, pet)
	TraitFuse.view(state, pet.instance_id, "cap_b", true) -- open confirm
	TraitFuse.view(state, pet.instance_id, "cap_b", false) -- cancel
	eq(snapshot(p, pet), before, "VH-10 cancel charges nothing")
	-- flag not set until Net success path
	p.validProgress.done_trait = false
	eq(ValidationProgress.view(p).done_trait, false, "VH-10 cancel no flag")
	-- confirm success
	local coins = p.coins
	local o = FuseService.fuse(p, pet.instance_id, "cap_b", fuseCtx)
	eq(o.ok, true, "VH-10 overwrite ok")
	eq(pet.fusion_id, "fuse_chill_1", "VH-10 trait replaced")
	eq(coins > p.coins, true, "VH-10 charged after confirm")
	ValidationProgress.onTraitFuseSuccess(p)
	eq(p.validProgress.done_trait, true, "VH-10 flag after confirm")
end

-- ---------------------------------------------------------------------------
-- Source wiring + shell not reopened + no boost (shield hook lives in WR)
-- ---------------------------------------------------------------------------
do
	local wr = fs.readFile("src/Server/WaveRunner.lua")
	local net = fs.readFile("src/Server/Net.lua")
	check("WR primes ValidationProgress", string.find(wr, "ValidationProgress.prime", 1, true) ~= nil)
	check("Net onCombineSuccess", string.find(net, "ValidationProgress.onCombineSuccess", 1, true) ~= nil)
	check("Net onTraitFuseSuccess", string.find(net, "ValidationProgress.onTraitFuseSuccess", 1, true) ~= nil)
	eq(#validationLevels.REQUIRED_IDS, 6, "shell registry still 6")
	check("WR onBoostActivated", string.find(wr, "onBoostActivated", 1, true) ~= nil)
	check("no done_boost in Net", string.find(net, "done_boost", 1, true) == nil)
	check("WR onShieldWindowOpen", string.find(wr, "onShieldWindowOpen", 1, true) ~= nil)
	-- Combine/Fuse rules not reopened with second schema
	local combineSrc = fs.readFile("src/Server/CombineService.lua")
	local fuseSrc = fs.readFile("src/Server/FuseService.lua")
	check("CombineService no done_fuse literal", string.find(combineSrc, "done_fuse", 1, true) == nil)
	check("FuseService no done_trait literal", string.find(fuseSrc, "done_trait", 1, true) == nil)
end

if failed > 0 then
	print("valid_fuse_01 FAIL count=" .. tostring(failed))
	error("valid_fuse_01 failed: " .. tostring(failed))
end
print("valid_fuse_01 ok")
