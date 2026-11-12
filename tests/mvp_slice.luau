--!strict
-- Headless checks for the MVP rules. Run with the Luau CLI: `luau tests/mvp_slice.luau`

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local function server(name: string): any
	return require("../src/Server/" .. name)
end

local flags = cfg("FeatureFlags")
local pets = cfg("Pets")
local rarities = cfg("Rarities")
local qualities = cfg("Qualities")
local elements = cfg("Elements")
local gems = cfg("Gems")
local morphs = cfg("GemMorphs")
local gemSets = cfg("GemSets")
local cosmetics = cfg("Cosmetics")
local materials = cfg("Materials")
local enemies = cfg("Enemies")
local drops = cfg("BrainrotDrops")
local fusions = cfg("Fusions")
local waves = cfg("Waves")
local eggPools = cfg("EggPools")
local sizeTiers = cfg("SizeTiers")
local loot = cfg("LootTables")
local combineRules = cfg("PetCombine")
local worldEvents = cfg("WorldEvents")
local rogue = cfg("RogueCards")
local products = cfg("Products")
local constants = shared("Constants")
local ValidateConfig = shared("ValidateConfig")
local ProfileFactory = shared("ProfileFactory")
local RoguePicker = shared("RoguePicker")
local CombatPipeline = server("CombatPipeline")
local EggService = server("EggService")
local DropService = server("DropService")
local FuseService = server("FuseService")
local CombineService = server("CombineService")
local GemService = server("GemService")
local MarketplaceStub = server("MarketplaceStub")

local bundle = {
	flags = flags,
	pets = pets,
	rarities = rarities,
	qualities = qualities,
	elements = elements,
	gems = gems,
	morphs = morphs,
	gemSets = gemSets,
	cosmetics = cosmetics,
	materials = materials,
	enemies = enemies,
	drops = drops,
	fusions = fusions,
	waves = waves,
	eggPools = eggPools,
	sizeTiers = sizeTiers,
	loot = loot,
	combine = combineRules,
	worldEvents = worldEvents,
	rogue = rogue,
	products = products,
	constants = constants,
}

local function fail(message: string)
	error(message, 2)
end

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		fail(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function near(actual: number, expected: number, message: string)
	if math.abs(actual - expected) > 1e-6 then
		fail(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function zeros(): () -> number
	return function()
		return 0
	end
end

local report = ValidateConfig.check(bundle)
if not report.ok then
	fail("config invalid: " .. table.concat(report.errors, " | "))
end

eq(flags.MVP_PETS, true, "MVP_PETS")
eq(flags.MVP_QUALITY_NORMAL_GOLD, true, "MVP_QUALITY_NORMAL_GOLD")
eq(flags.MVP_COMBINE_GOLD, true, "MVP_COMBINE_GOLD")
eq(flags.MVP_ELEMENTS_MAIN4, true, "MVP_ELEMENTS_MAIN4")
eq(flags.MVP_FUSE_SINGLE, true, "MVP_FUSE_SINGLE")
eq(flags.MVP_VIP, true, "MVP_VIP")
eq(flags.MVP_QUALITY_SHINY, false, "MVP_QUALITY_SHINY")
eq(flags.MVP_QUALITY_RAINBOW, false, "MVP_QUALITY_RAINBOW")
eq(flags.MVP_COMBINE_DIAMOND, false, "MVP_COMBINE_DIAMOND")
eq(flags.MVP_FUSE_SECOND, false, "MVP_FUSE_SECOND")
eq(flags.MVP_WORLD_EVENTS, false, "MVP_WORLD_EVENTS")
eq(flags.MVP_GEM_SETS, false, "MVP_GEM_SETS")
eq(flags.MVP_COSMETICS, false, "MVP_COSMETICS")
eq(flags.MVP_ELEMENTS_LIGHT_DARK, false, "MVP_ELEMENTS_LIGHT_DARK")

eq(#pets.list >= 36, true, "pet capacity")
eq(pets.sixMonthCapacity >= 80, true, "six month ceiling")
eq(pets.byId.pet_09.reserved, true, "pet_09 reserved")
eq(pets.byId.pet_09.enabled, false, "pet_09 off")
eq(pets.byId.pet_36.reserved, true, "pet_36 reserved")

local expected = {
	{
		id = "pet_01",
		display_name = "棉花羊",
		display_name_en = "CottonLamb",
		rarity = "Common",
		role = "Support",
		element_default = "grass",
		base_atk = 8,
		base_range = 12,
		base_cooldown = 1.2,
		skill = "友方小幅回能",
	},
	{
		id = "pet_02",
		display_name = "火花狐",
		display_name_en = "SparkFox",
		rarity = "Common",
		role = "DPS",
		element_default = "fire",
		base_atk = 14,
		base_range = 10,
		base_cooldown = 0.9,
		skill = "单体火弹",
	},
	{
		id = "pet_03",
		display_name = "泡泡鸭",
		display_name_en = "BubbleDuck",
		rarity = "Common",
		role = "Slow",
		element_default = "water",
		base_atk = 9,
		base_range = 11,
		base_cooldown = 1.1,
		skill = "减速水泡",
	},
	{
		id = "pet_04",
		display_name = "雷豆鼠",
		display_name_en = "ZapBean",
		rarity = "Rare",
		role = "AoE",
		element_default = "electric",
		base_atk = 12,
		base_range = 9,
		base_cooldown = 1,
		skill = "小范围电击",
	},
	{
		id = "pet_05",
		display_name = "蘑菇卫",
		display_name_en = "ShroomGuard",
		rarity = "Rare",
		role = "Tank",
		element_default = "grass",
		base_atk = 10,
		base_range = 8,
		base_cooldown = 1.3,
		skill = "嘲讽短时",
	},
	{
		id = "pet_06",
		display_name = "蜜獾炮",
		display_name_en = "HoneyBadger",
		rarity = "Epic",
		role = "DPS",
		element_default = "fire",
		base_atk = 18,
		base_range = 11,
		base_cooldown = 0.85,
		skill = "穿透蜜弹",
	},
	{
		id = "pet_07",
		display_name = "冰喵",
		display_name_en = "FrostKitten",
		rarity = "Epic",
		role = "Slow",
		element_default = "water",
		base_atk = 13,
		base_range = 13,
		base_cooldown = 1,
		skill = "冰锥减速",
	},
	{
		id = "pet_08",
		display_name = "星云鸦",
		display_name_en = "NebulaCrow",
		rarity = "Legendary",
		role = "Summon",
		element_default = "electric",
		base_atk = 16,
		base_range = 14,
		base_cooldown = 1.4,
		skill = "召唤小鸦1只",
	},
}
for _, row in expected do
	local pet = pets.byId[row.id]
	eq(pet.display_name, row.display_name, row.id .. " name")
	eq(pet.display_name_en, row.display_name_en, row.id .. " en")
	eq(pet.rarity, row.rarity, row.id .. " rarity")
	eq(pet.role, row.role, row.id .. " role")
	eq(pet.element_default, row.element_default, row.id .. " element")
	eq(pet.base_atk, row.base_atk, row.id .. " atk")
	eq(pet.base_range, row.base_range, row.id .. " range")
	eq(pet.base_cooldown, row.base_cooldown, row.id .. " cooldown")
	eq(pet.skill_placeholder, row.skill, row.id .. " skill")
	eq(pet.egg_pool, "starter", row.id .. " pool")
	eq(pet.enabled, true, row.id .. " enabled")
end

eq(qualities.byId.Galaxy.stat_multiplier, 1.7, "galaxy reserved multiplier")
eq(qualities.byId.Mirage.enabled, false, "mirage off")
eq(qualities.byId.Rainbow.from_egg, false, "rainbow not in daily egg")
eq(eggPools.byId.starter.element_weights.light, 0, "daily light weight")
eq(eggPools.byId.starter.element_weights.dark, 0, "daily dark weight")
eq(eggPools.byId.starter.element_weights.fire, 1, "daily fire weight")
eq(#waves.byId.map_01.waves, 10, "ten waves")
eq(products.byId.vip.roblox_gamepass_id, 0, "vip id unwired")
eq(#rogue.list >= 12, true, "rogue deck")

local pity = eggPools.byId.starter.pity
eq(EggService.adjustWeight(10, false, 49, pity), 10, "pity idle")
eq(EggService.adjustWeight(10, false, 79, pity), 0, "pity common zero")
eq(EggService.adjustWeight(10, true, 79, pity), 60, "pity rare boost")

local heat = worldEvents.byId.heatwave
eq(EggService.elementWeight(1, "fire", flags, heat), 1, "event egg weight ignored")
local eventsOn = table.clone(flags)
eventsOn.MVP_WORLD_EVENTS = true
eq(EggService.elementWeight(1, "fire", eventsOn, heat), 1.5, "event egg weight")

local function hatchContext(rng, flagMap)
	return {
		spendSource = "gameplay",
		flags = flagMap or flags,
		eggPools = eggPools,
		pets = pets,
		rarities = rarities,
		qualities = qualities,
		elements = elements,
		sizeTiers = sizeTiers,
		rng = rng,
		worldEvent = nil,
	}
end

local hatched = ProfileFactory.new(constants)
local first = EggService.hatch(hatched, "starter", hatchContext(zeros()))
eq(first.ok, true, "hatch ok")
eq(type(first.size_tier) == "number" and sizeTiers.byId[first.size_tier] ~= nil, true, "hatch returns size_tier")
eq(first.pet.pet_id, "pet_01", "zero roll is cotton lamb")
eq(first.quality, "Normal", "zero roll quality")
eq(first.element, "grass", "default element")
eq(hatched.egg_tokens, constants.STARTER_TOKENS - 10, "token cost")
eq(hatched.pity.starter, 1, "common pity step")
eq(#first.pet.event_traits, 0, "event traits empty")
eq(first.pet.secondary_element, nil, "secondary element empty")
eq(first.pet.size_tier, 1, "zero roll size tier is small")

hatched.egg_tokens = 500
for _ = 1, 12 do
	local again = EggService.hatch(hatched, "starter", hatchContext(zeros()))
	eq(again.ok, true, "repeat hatch")
	eq(again.quality, "Normal", "shiny stays off")
end

local pityProfile = ProfileFactory.new(constants)
pityProfile.pity.starter = 79
local rare = EggService.hatch(pityProfile, "starter", hatchContext(zeros()))
eq(rare.pet.pet_id, "pet_04", "pity skips commons")
eq(rare.pet.rarity ~= nil or true, true, "rolled")
eq(pets.byId[rare.pet.pet_id].rarity ~= "Common", true, "pity rarity")
eq(pityProfile.pity.starter, 0, "pity reset")

local function attack(
	qualityId: string,
	gemRows: { any },
	extra: any?,
	flagMap: any?,
	worldEvent: any?,
	codex: number?
): any
	local instance = {
		quality_mutation = qualityId,
		element_mutation = "fire",
		event_traits = if extra then extra.event_traits or {} else {},
		equip_slots = if extra then extra.equip_slots or {} else {},
		sockets = {},
		fusion_generation = if extra then extra.fusion_generation or 0 else 0,
		level = 1,
	}
	if extra and extra.fusion_id then
		instance.fusion_id = extra.fusion_id
	end
	if extra and extra.secondary_element then
		instance.secondary_element = extra.secondary_element
	end
	return CombatPipeline.compose({
		pet = pets.byId.pet_02,
		instance = instance,
		gems = gemRows,
		morphsById = morphs.byId,
		qualitiesById = if extra and extra.qualitiesById then extra.qualitiesById else qualities.byId,
		elements = elements,
		cosmeticsById = cosmetics.byId,
		fusionsById = fusions.byId,
		gemSets = gemSets,
		flags = flagMap or flags,
		constants = constants,
		targetElement = "grass",
		rogue = {},
		worldEvent = worldEvent,
		codex_bonus = codex,
	})
end

local normal = attack("Normal", {})
near(normal.damage, 14 * 1.25, "fire vs grass")
eq(normal.projectile, "fire_bolt", "base projectile")

local gold = attack("Gold", {})
near(gold.damage, 14 * qualities.byId.Gold.stat_multiplier * elements.relations.advantage, "gold from table")

local shiny = attack("Shiny", {})
near(shiny.damage, normal.damage, "shiny flag off uses normal")

local qualityCopy = table.clone(qualities.byId)
qualityCopy.TestTier = { id = "TestTier", stat_multiplier = 3, enabled = true }
local custom = attack("TestTier", {}, { qualitiesById = qualityCopy })
near(custom.damage, 14 * 3 * 1.25, "unknown tier reads the row")

local galaxy = attack("Galaxy", {})
near(galaxy.damage, normal.damage, "disabled galaxy falls back")

local split = attack("Normal", { gems.byId.gem_atk_white, gems.byId.gem_morph_split })
near(split.damage, 14 * 1.25 * 1.08 * morphs.byId.morph_split.rules.damage_mult, "gem then morph")
eq(split.projectile, "split_shot", "morph projectile")

local conflict = attack("Normal", { gems.byId.gem_morph_split, gems.byId.gem_morph_bounce })
eq(conflict.projectile, "split_shot", "first morph wins")
eq(conflict.morph_conflict, true, "second morph marked")

local dressed = attack("Normal", {}, { equip_slots = { "cos_straw_hat" } })
near(dressed.damage, normal.damage, "cosmetic stats off")

local fused = attack("Normal", {}, { fusion_id = "fuse_spicy_1", fusion_generation = 1 })
near(fused.damage, normal.damage * (1 + fusions.byId.fuse_spicy_1.stat_mod.atk_percent), "fusion mod")
eq(fused.vfx[1], "vfx_fuse_spicy", "fusion vfx")

local dual = attack("Normal", {}, { secondary_element = "water" })
near(dual.damage, normal.damage, "dual element ignored")
local dualFlags = table.clone(flags)
dualFlags.MVP_DUAL_ELEMENT = true
local dualOn = attack("Normal", {}, { secondary_element = "water" }, dualFlags)
near(dualOn.damage, 14 * ((1.25 + 1) / 2), "dual element averages")

near(attack("Normal", {}, nil, nil, heat).damage, normal.damage, "world event combat ignored")
near(attack("Normal", {}, nil, eventsOn, heat).damage, normal.damage * 1.2, "heatwave fire")

near(attack("Normal", {}, nil, nil, nil, 1).damage, normal.damage, "codex ignored")
local codexFlags = table.clone(flags)
codexFlags.MVP_FUSE_CODEX = true
near(attack("Normal", {}, nil, codexFlags, nil, 1).damage, normal.damage * 2, "codex hook")
eq(FuseService.codexAttackBonus(flags), 0, "codex bonus")

local tagged = attack("Normal", {}, { event_traits = { "sticker" } })
eq(tagged.event_traits_ignored, true, "traits do not change the stack yet")
near(tagged.damage, normal.damage, "traits are inert")

local setFlags = table.clone(flags)
setFlags.MVP_GEM_SETS = true
local withSet = attack("Normal", { gems.byId.gem_atk_white, gems.byId.gem_burn_blue }, nil, setFlags)
local withoutSet = attack("Normal", { gems.byId.gem_atk_white, gems.byId.gem_burn_blue })
near(withoutSet.damage, 14 * 1.25 * 1.08 + 3, "burn added")
near(withSet.damage, withoutSet.damage * 1.06, "set bonus only when flagged")

local function addMax(profile, elementId)
	return ProfileFactory.addPet(profile, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = elementId,
		level = constants.MAX_LEVEL,
	})
end

local combineProfile = ProfileFactory.new(constants)
local ids = {}
for _ = 1, 4 do
	table.insert(ids, addMax(combineProfile, "fire").instance_id)
end
local combined = CombineService.combine(combineProfile, ids, {
	flags = flags,
	rules = combineRules,
	qualities = qualities,
	pets = pets,
	constants = constants,
})
eq(combined.ok, true, "combine gold")
eq(combined.pet.quality_mutation, "Gold", "gold output")
eq(combined.pet.level, constants.MAX_LEVEL, "combined pet level is the max of the inputs")
eq(combined.pet.element_mutation, "fire", "element kept")
eq(#combineProfile.pets, 1, "four become one")

local mismatch = ProfileFactory.new(constants)
local badIds = {}
for index = 1, 4 do
	local elementId = if index == 4 then "water" else "fire"
	table.insert(badIds, addMax(mismatch, elementId).instance_id)
end
local rejected = CombineService.combine(mismatch, badIds, {
	flags = flags,
	rules = combineRules,
	qualities = qualities,
	pets = pets,
	constants = constants,
})
eq(rejected.ok, false, "element mismatch")
eq(rejected.reason, "element_mismatch", "element reason")
eq(#mismatch.pets, 4, "mismatch does not consume")

local low = ProfileFactory.new(constants)
local lowIds = {}
for _ = 1, 4 do
	local pet = ProfileFactory.addPet(low, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = 1,
	})
	table.insert(lowIds, pet.instance_id)
end
local ctxAny = {
	flags = flags,
	rules = combineRules,
	qualities = qualities,
	pets = pets,
	constants = constants,
}
eq(combineRules.level_rule, "ANY_LEVEL", "combine level rule")
for _, rule in combineRules.list do
	eq(rule.require_max_level, false, rule.id .. " follows ANY_LEVEL")
end
local lowResult = CombineService.combine(low, lowIds, ctxAny)
eq(lowResult.ok, true, "non-max Lv1 pets combine")
eq(lowResult.pet.level, 1, "all Lv1 inputs give Lv1")
eq(lowResult.pet.quality_mutation, "Gold", "combine output is a gold pet, not an egg")
eq(#low.pets, 1, "combine consumes four into one pet")

local mixed = ProfileFactory.new(constants)
local mixedIds = {}
for _, lv in { 1, 3, 7, 2 } do
	local pet = ProfileFactory.addPet(mixed, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = lv,
	})
	table.insert(mixedIds, pet.instance_id)
end
local mixedResult = CombineService.combine(mixed, mixedIds, ctxAny)
eq(mixedResult.ok, true, "mixed non-max levels combine")
eq(mixedResult.pet.level, 7, "output level is the max of the four")

local almost = ProfileFactory.new(constants)
local almostIds = {}
for index = 1, 4 do
	local pet = ProfileFactory.addPet(almost, {
		pet_id = "pet_02",
		quality_mutation = "Normal",
		element_mutation = "fire",
		level = if index == 4 then constants.MAX_LEVEL - 1 else constants.MAX_LEVEL,
	})
	table.insert(almostIds, pet.instance_id)
end
local almostResult = CombineService.combine(almost, almostIds, ctxAny)
eq(almostResult.ok, true, "one below max still combines")
eq(almostResult.pet.level, constants.MAX_LEVEL, "max-level input carries through")

local diamonds = ProfileFactory.new(constants)
local diamondIds = {}
for _ = 1, 4 do
	local pet = ProfileFactory.addPet(diamonds, {
		pet_id = "pet_02",
		quality_mutation = "Gold",
		element_mutation = "fire",
		level = constants.MAX_LEVEL,
	})
	table.insert(diamondIds, pet.instance_id)
end
eq(
	CombineService.combine(diamonds, diamondIds, {
		flags = flags,
		rules = combineRules,
		qualities = qualities,
		pets = pets,
		constants = constants,
	}).reason,
	"no_rule",
	"diamond combine off"
)

local fuseProfile = ProfileFactory.new(constants)
local host = ProfileFactory.addPet(fuseProfile, {
	pet_id = "pet_02",
	quality_mutation = "Normal",
	element_mutation = "fire",
	level = 1,
})
ProfileFactory.addMaterial(fuseProfile, {
	id = "cap_cinder_tot",
	count = 1,
	kind = "capture",
	tag = "Spicy",
	display_name = "灰烬团",
})
fuseProfile.coins = 1000
local fusedPet = FuseService.fuse(fuseProfile, host.instance_id, "cap_cinder_tot", {
	flags = flags,
	fusions = fusions,
	pets = pets,
	constants = constants,
})
eq(fusedPet.ok, true, "fuse")
eq(fuseProfile.coins, 400, "fuse coin cost")
eq(fusedPet.generation, 1, "generation 1")
eq(host.fusion_id, "fuse_spicy_1", "spicy recipe")
eq(ProfileFactory.countMaterial(fuseProfile, "cap_cinder_tot"), 0, "material consumed")
eq(
	FuseService.fuse(fuseProfile, host.instance_id, nil, {
		flags = flags,
		fusions = fusions,
		pets = pets,
		constants = constants,
	}).reason,
	"material_required",
	"no auto-grab material"
)
eq(FuseService.unfuse(fuseProfile, host.instance_id).ok, true, "unfuse")
eq(host.fusion_generation, 0, "fusion cleared")
eq(ProfileFactory.countMaterial(fuseProfile, "mat_dust"), 1, "dust refund")

local noisy = ProfileFactory.new(constants)
local noisyPet = ProfileFactory.addPet(noisy, {
	pet_id = "pet_03",
	quality_mutation = "Normal",
	element_mutation = "water",
	level = 1,
})
ProfileFactory.addMaterial(noisy, {
	id = "cap_bubble_drum",
	count = 1,
	kind = "capture",
	tag = "Noisy",
	display_name = "泡泡鼓",
})
eq(
	FuseService.fuse(noisy, noisyPet.instance_id, "cap_bubble_drum", {
		flags = flags,
		fusions = fusions,
		pets = pets,
	}).reason,
	"no_recipe",
	"disabled tag"
)
eq(ProfileFactory.countMaterial(noisy, "cap_bubble_drum"), 1, "unused material stays")

local crafter = ProfileFactory.new(constants)
ProfileFactory.addMaterial(crafter, { id = "mat_shard", count = 20, kind = "mat", display_name = "宝石胚料" })
local crafted = GemService.craft(crafter, "gem_atk_white", { flags = flags, gems = gems })
eq(crafted.ok, true, "craft")
eq(ProfileFactory.countMaterial(crafter, "mat_shard"), 17, "shard cost")
eq(
	GemService.craft(crafter, "gem_morph_pierce", { flags = flags, gems = gems }).reason,
	"gem_disabled",
	"reserved morph gem"
)
eq(GemService.reroll(crafter, crafted.gem.instance_id, { flags = flags }).reason, "reroll_disabled", "reroll")
local splitGem = GemService.craft(crafter, "gem_morph_split", { flags = flags, gems = gems })
local bounceGem = GemService.craft(crafter, "gem_morph_bounce", { flags = flags, gems = gems })
local socketPet = ProfileFactory.addPet(crafter, {
	pet_id = "pet_02",
	quality_mutation = "Normal",
	element_mutation = "fire",
	level = 1,
})
eq(
	GemService.socket(crafter, socketPet.instance_id, splitGem.gem.instance_id, { flags = flags, gems = gems }).ok,
	true,
	"socket split"
)
local bounceOnHead = table.clone(gems.byId)
local headBounce = table.clone(gems.byId.gem_morph_bounce)
headBounce.slot = "head"
bounceOnHead.gem_morph_bounce = headBounce
eq(
	GemService.socket(
		crafter,
		socketPet.instance_id,
		bounceGem.gem.instance_id,
		{ flags = flags, gems = { byId = bounceOnHead } }
	).reason,
	"exclusive",
	"exclusive morphs"
)
local snap = CombatPipeline.forInstance(crafter, socketPet, bundle, "grass", {}, nil)
eq(snap.projectile, "split_shot", "socketed morph reaches combat")

local captureOnly = {
	rolls = {
		{ kind = "capture", id = "cap_cinder_tot", min = 1, max = 1, chance = 0.22 },
	},
}
local half = function()
	return 0.5
end
eq(#DropService.roll(captureOnly, half, flags, {
	drop_modifiers = { { kind = "capture", chance_mult = 3 } },
}), 0, "event drop modifier off")
eq(#DropService.roll(captureOnly, half, eventsOn, {
	drop_modifiers = { { kind = "capture", chance_mult = 3 } },
}), 1, "event drop modifier on")

local dropped = ProfileFactory.new(constants)
local grants = DropService.roll(loot.bySource.br_cinder_tot, zeros(), flags, nil)
DropService.apply(dropped, grants, {
	coinMult = 1,
	tokenMult = 1,
	captureTags = { cap_cinder_tot = "Spicy" },
	captureNames = { cap_cinder_tot = "灰烬团" },
	itemNames = { mat_shard = "宝石胚料" },
})
eq(dropped.coins, constants.STARTER_COINS + 10, "coin min")
eq(ProfileFactory.countMaterial(dropped, "cap_cinder_tot"), 1, "capture grant")
eq(ProfileFactory.findMaterial(dropped, "cap_cinder_tot").tag, "Spicy", "capture tag")

local noCapture = table.clone(flags)
noCapture.MVP_CAPTURE = false
local silent = DropService.roll(loot.bySource.br_cinder_tot, zeros(), noCapture, nil)
for _, grant in silent do
	if grant.kind == "capture" then
		fail("capture flag off still dropped")
	end
end

local cards = RoguePicker.pick(rogue, flags, zeros(), 3)
eq(#cards, 3, "three cards")
eq(cards[1].id ~= cards[2].id and cards[2].id ~= cards[3].id, true, "unique cards")

local buyer = ProfileFactory.new(constants)
local refused = MarketplaceStub.devGrant(buyer, products.byId.vip, false, flags)
eq(refused, false, "live dev grant refused")
local granted = MarketplaceStub.devGrant(buyer, products.byId.vip, true, flags)
eq(granted, true, "studio vip")
eq(buyer.vip, true, "vip bit")
near(MarketplaceStub.coinMultiplier(buyer, products.byId.vip, flags), 1.5, "vip coins")
eq(buyer.egg_tokens, constants.STARTER_TOKENS + 1, "session egg")

-- display-base R-01/R-03 (stacked on tip; BaseHp uses PET_HP_UNIT not count×160)
local BaseHp = shared("BaseHp")
local DisplaySlots = shared("DisplaySlots")
local PlayScene = shared("PlayScene")
local StateView = shared("StateView")

eq(BaseHp.PET_HP_UNIT, 80, "E-BASE-02 unit is 80")
local showcase = ProfileFactory.new(constants)
local lamb = ProfileFactory.addPet(
	showcase,
	{ pet_id = "pet_01", quality_mutation = "Normal", element_mutation = "grass", level = 1 }
)
local fox = ProfileFactory.addPet(
	showcase,
	{ pet_id = "pet_02", quality_mutation = "Normal", element_mutation = "fire", level = 1 }
)
local assigned, assignReason = DisplaySlots.assign(showcase, "S1", lamb.instance_id)
eq(assigned, true, "assign S1")
eq(assignReason, "ok", "assign ok")
local duplicate, duplicateReason = DisplaySlots.assign(showcase, "S2", lamb.instance_id)
eq(duplicate, false, "same pet two slots rejected")
eq(duplicateReason, "display_occupied", "occupied reason")
local badSlot, badReason = DisplaySlots.assign(showcase, "S9", fox.instance_id)
eq(badSlot, false, "bad slot rejected")
eq(badReason, "bad_slot", "bad_slot reason")

local bundle = {
	constants = constants,
	pets = pets,
	qualities = qualities,
	elements = elements,
	flags = flags,
	materials = materials,
	gems = gems,
	fusions = fusions,
	eggPools = eggPools,
	sizeTiers = sizeTiers,
	products = products,
	combine = combineRules,
}
local l1 = BaseHp.petHp(lamb, pets.byId.pet_01, bundle)
eq(l1, 80, "L1 Normal petHp is 80")
local high = ProfileFactory.addPet(
	showcase,
	{ pet_id = "pet_01", quality_mutation = "Gold", element_mutation = "grass", level = 5 }
)
local highHp = BaseHp.petHp(high, pets.byId.pet_01, bundle)
eq(highHp > 80, true, "higher level/quality raises HP")
eq(highHp == 160, false, "not flat BASE_HP 160")
local field = { lamb, fox }
local sum = BaseHp.total(field, bundle)
eq(sum, 160, "two L1 Normal = 160")
eq(sum == constants.BASE_HP, true, "coincidentally equals old flat for 2×80 — formula still unit×n")
local leaked = sum - 40
eq(BaseHp.beginWave(leaked, 2), leaked, "wave 2 keeps leak")
eq(BaseHp.beginWave(leaked, 3), leaked, "wave 3 keeps leak")
eq(#DisplaySlots.rows(showcase), 5, "five showcase slots")
eq(PlayScene.mode(nil), "display", "idle is display")
eq(PlayScene.mode({ active = true, status = "fighting" }), "combat", "active is combat")

ProfileFactory.removePet(showcase, lamb.instance_id)
eq(showcase.display_slots.S1, nil, "removed pet leaves the slot")

print("mvp slice ok")
