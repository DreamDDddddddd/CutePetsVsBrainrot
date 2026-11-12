--!strict
-- E-TRAIT-FUSE-01 (TT-01..06, 08..12 / TF-01..13 / FS-15..20, 22). Run: lune run tests/trait_fuse_01
-- UI pieces are checked through the pure TraitFuse view model + Lobby source structure;
-- real Studio click-through is a post item (see land notes).

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local FuseService = require("../src/Server/FuseService") :: any
local RemoteGuard = require("../src/Server/RemoteGuard") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local TraitFuse = require("../src/ReplicatedStorage/Shared/TraitFuse") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local function check(ok: boolean, message: string)
	if not ok then
		error(message, 2)
	end
end
local function eq(a: any, b: any, message: string)
	if a ~= b then
		error(message .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end

local flags = cfg("FeatureFlags")
local fusions = cfg("Fusions")
local pets = cfg("Pets")
local ctx: any = { flags = flags, fusions = fusions, pets = pets, constants = constants }
check(flags.MVP_FUSE_SECOND ~= true, "MVP_FUSE_SECOND stays off (not promoted as shortcut)")

local function newCase(coins: number): (any, any)
	local profile = Factory.new(constants)
	profile.coins = coins
	local pet = Factory.addPet(
		profile,
		{ pet_id = "pet_02", quality_mutation = "Normal", element_mutation = "fire", level = 1 }
	)
	return profile, pet
end
local function addCap(profile: any, id: string, tag: string, count: number)
	Factory.addMaterial(profile, { id = id, count = count, kind = "capture", tag = tag, display_name = id })
end
local function snapshot(profile: any, pet: any): string
	local parts = { tostring(profile.coins), tostring(pet.fusion_id), tostring(pet.fusion_generation) }
	for _, m in profile.materials do
		table.insert(parts, m.id .. "=" .. m.count)
	end
	table.insert(parts, tostring(profile.flags.trait_first_discount_used))
	return table.concat(parts, "|")
end

-- TT-02 / TF-02: explicit material only, no auto-grab, no 4-slot gate
do
	local profile, pet = newCase(2000)
	addCap(profile, "cap_a", "Spicy", 1)
	local before = snapshot(profile, pet)
	eq(FuseService.fuse(profile, pet.instance_id, nil, ctx).reason, "material_required", "no material")
	eq(snapshot(profile, pet), before, "no material: nothing charged")
	eq(FuseService.fuse(profile, pet.instance_id, "mat_dust", ctx).reason, "missing_material", "non-capture material")
	eq(snapshot(profile, pet), before, "bad material: nothing charged")
end

-- first fuse (no old trait), real pay == quote
do
	local profile, pet = newCase(2000)
	addCap(profile, "cap_a", "Spicy", 2)
	local quote = Economy.traitFuseQuote(profile, constants)
	eq(quote.payPrice, 600, "tip list quote stays 600 (no silent 900)")
	local r = FuseService.fuse(profile, pet.instance_id, "cap_a", ctx)
	eq(r.ok, true, "first fuse ok")
	eq(r.paid, quote.payPrice, "TF-07 paid == quote")
	eq(2000 - profile.coins, quote.payPrice, "TF-07 deducted == quote")
	eq(Factory.countMaterial(profile, "cap_a"), 1, "one material used")
	eq(pet.fusion_id, "fuse_spicy_1", "trait written")
	eq(r.replaced, nil, "no old trait")

	-- TT-05 / TF-06: same trait refused, nothing charged (even with spare material + coins)
	local before = snapshot(profile, pet)
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).reason, "same_trait", "same trait")
	eq(snapshot(profile, pet), before, "same trait: no coin / material / state change")

	-- TT-04 / TF-05 / FS-16: rule D overwrite with a different trait
	addCap(profile, "cap_b", "Chill", 1)
	local coins = profile.coins
	local o = FuseService.fuse(profile, pet.instance_id, "cap_b", ctx)
	eq(o.ok, true, "overwrite ok")
	eq(pet.fusion_id, "fuse_chill_1", "fusion_id replaced")
	eq(pet.fusion_generation, 1, "overwrite stays generation 1 (not gen2)")
	eq(o.generation, 1, "result generation 1")
	eq(o.replaced, "灼烧", "result names the old trait")
	eq(coins - profile.coins, 600, "overwrite is charged at the tip quote")
	eq(Factory.countMaterial(profile, "mat_dust"), 0, "no unfuse refund on overwrite")
	eq(flags.MVP_FUSE_SECOND ~= true, true, "second-fuse flag untouched")
	eq(profile.stats.fuses, 2, "fuse counter")

	-- unfuse regression (TT-15 / TF-14): tip behaviour unchanged
	eq(FuseService.unfuse(profile, pet.instance_id).ok, true, "unfuse")
	eq(pet.fusion_id, nil, "unfuse clears")
	eq(Factory.countMaterial(profile, "mat_dust"), 1, "unfuse returns 1 dust")
end

-- first-purchase discount: displayed pay == deducted, once
do
	local profile, pet = newCase(2000)
	profile.stats.matches = constants.FIRST_DISCOUNT_MATCHES
	addCap(profile, "cap_a", "Spicy", 1)
	addCap(profile, "cap_b", "Chill", 1)
	local quote = Economy.traitFuseQuote(profile, constants)
	eq(quote.payPrice, 300, "discount quote")
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).ok, true, "discounted fuse")
	eq(2000 - profile.coins, 300, "discount deducted == displayed")
	local after = Economy.traitFuseQuote(profile, constants)
	eq(after.payPrice, 600, "discount spent once")
	local c = profile.coins
	eq(FuseService.fuse(profile, pet.instance_id, "cap_b", ctx).ok, true, "overwrite after discount")
	eq(c - profile.coins, after.payPrice, "overwrite deducted == displayed")
end

-- TT-09 / TF-09 / FS-20: failures leave no half charge; retry works
do
	local profile, pet = newCase(100)
	addCap(profile, "cap_a", "Spicy", 1)
	addCap(profile, "cap_n", "Noisy", 1)
	local before = snapshot(profile, pet)
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).reason, "not_enough_coins", "short coins")
	eq(snapshot(profile, pet), before, "short coins: no half charge")
	eq(FuseService.fuse(profile, pet.instance_id, "cap_n", ctx).reason, "no_recipe", "disabled recipe")
	eq(snapshot(profile, pet), before, "no recipe: no half charge")
	eq(FuseService.fuse(profile, "nope", "cap_a", ctx).reason, "missing_pet", "missing pet")
	eq(snapshot(profile, pet), before, "missing pet: no charge")
	profile.coins = 700
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).ok, true, "retry after refusal succeeds")
	eq(profile.coins, 100, "retry charged once")
end

-- TT-10 / TF-10: Net keeps the 0.3s limiter on fuse + unfuse; rapid clicks admit one write
do
	local now = 0
	local g = RemoteGuard.newCooldowns(function()
		return now
	end)
	check(g.allow(1, "fuse", 0.3), "first click passes")
	now = 0.1
	check(not g.allow(1, "fuse", 0.3), "second click inside 0.3s dropped")
	now = 0.35
	check(g.allow(1, "fuse", 0.3), "later click passes")
	local net = fs.readFile("src/Server/Net.lua")
	check(string.find(net, 'allow(player, "fuse", 0.3)', 1, true) ~= nil, "Net fuse limiter 0.3")
	check(string.find(net, 'allow(player, "unfuse", 0.3)', 1, true) ~= nil, "Net unfuse limiter 0.3")
end

-- StateView feeds the view model (trait names, tags)
local function stateFor(profile: any): any
	local bundle: any = {
		constants = constants,
		pets = pets,
		qualities = cfg("Qualities"),
		elements = cfg("Elements"),
		flags = table.clone(flags),
		materials = cfg("Materials"),
		gems = cfg("Gems"),
		fusions = fusions,
		eggPools = cfg("EggPools"),
		sizeTiers = cfg("SizeTiers"),
		products = cfg("Products"),
		combine = cfg("PetCombine"),
	}
	return StateView.build(profile, bundle, nil, false, nil)
end

do
	local profile, pet = newCase(2000)
	addCap(profile, "cap_a", "Spicy", 1)
	addCap(profile, "cap_b", "Chill", 1)
	addCap(profile, "cap_n", "Noisy", 1)
	local state = stateFor(profile)
	local names = {}
	for _, m in state.materials do
		names[m.id] = m.traitName
	end
	eq(names.cap_a, "灼烧", "material trait name")
	eq(names.cap_n, nil, "disabled recipe has no trait option")

	-- TT-02 / TF-02: needs pet AND explicit material
	local v = TraitFuse.view(state, nil, nil, false)
	eq(v.canOpenConfirm, false, "no pet: cannot open")
	v = TraitFuse.view(state, pet.instance_id, nil, false)
	eq(v.canOpenConfirm, false, "no material: cannot open")
	eq(#v.options, 2, "two usable trait materials listed")

	-- TT-03 / TF-03: no old trait -> only the new one
	v = TraitFuse.view(state, pet.instance_id, "cap_b", false)
	eq(v.compare, "新特点：减速", "compare without old")
	eq(v.warning, nil, "no warning without old trait")
	eq(v.payPrice, state.traitFuseQuote.payPrice, "card pay == quote")
	eq(v.confirmOpen, false, "confirm closed until asked")
	check(TraitFuse.view(state, pet.instance_id, "cap_b", true).confirmOpen, "confirm opens on request")

	-- TT-08 / TF-08: cancel (confirming=false) leaves server state alone; view never mutates
	local before = snapshot(profile, pet)
	TraitFuse.view(state, pet.instance_id, "cap_b", true)
	TraitFuse.view(state, pet.instance_id, "cap_b", false)
	eq(snapshot(profile, pet), before, "cancel/preview charges nothing")

	-- with old trait: compare + warning
	FuseService.fuse(profile, pet.instance_id, "cap_a", ctx)
	state = stateFor(profile)
	v = TraitFuse.view(state, pet.instance_id, "cap_b", true)
	eq(v.compare, "现有：灼烧 → 新：减速", "compare with old")
	eq(v.warning, "会换掉原来的灼烧，不能撤销", "rule D warning")
	check(utf8.len(v.warning :: string) :: number <= 20, "warning <= 20 chars")
	check(v.confirmOpen, "overwrite confirm open")

	-- TT-05 / TF-06: same trait greyed with 已经是 X
	addCap(profile, "cap_a2", "Spicy", 1)
	state = stateFor(profile)
	v = TraitFuse.view(state, pet.instance_id, "cap_a2", true)
	eq(v.canOpenConfirm, false, "same trait: no confirm")
	eq(v.compare, "已经是灼烧", "same trait text")
	local greyed = false
	for _, o in v.options do
		if o.materialId == "cap_a2" and not o.enabled and o.same then
			greyed = true
		end
	end
	check(greyed, "same-trait option disabled")

	-- TF-16: short coins -> blocked with short reason
	profile.coins = 10
	v = TraitFuse.view(stateFor(profile), pet.instance_id, "cap_b", true)
	eq(v.canOpenConfirm, false, "short coins: no confirm")
	eq(v.blocked, "金币不够", "short reason")

	-- TT-11 / TF-11 / TF-13: no % table, no banned push lines in any view text
	profile.coins = 2000
	local texts = {}
	for _, vv in
		{
			TraitFuse.view(stateFor(profile), pet.instance_id, "cap_b", true),
			TraitFuse.view(stateFor(profile), pet.instance_id, "cap_a2", true),
			TraitFuse.view(stateFor(profile), nil, nil, false),
		}
	do
		for _, key in { "compare", "warning", "blocked", "payText", "petText" } do
			if vv[key] ~= nil then
				table.insert(texts, vv[key])
			end
		end
		for _, o in vv.options do
			table.insert(texts, o.text)
		end
	end
	for _, tab in TraitFuse.TABS do
		table.insert(texts, tab[2])
	end
	for _, text in texts do
		check(string.find(text, "%", 1, true) == nil, "no % in " .. text)
		for _, bad in TraitFuse.FORBIDDEN do
			check(string.find(text, bad, 1, true) == nil, "banned phrase in " .. text)
		end
	end
end

-- Source scans: TT-01 tabs, TT-08 fire only after confirm, TT-11 banned words, TT-12 isolation
do
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	local a = string.find(lobby, "-- Fuse drawer", 1, true)
	local b = string.find(lobby, "-- More drawer", 1, true)
	check(a ~= nil and b ~= nil, "fuse drawer section found")
	local section = string.sub(lobby, a :: number, (b :: number) - 1)
	local traitStart = string.find(section, "local traitSelected", 1, true) :: number
	local combineStart = string.find(section, "button(combineFrame", 1, true) :: number
	check(traitStart < combineStart, "trait block precedes combine block")
	local traitBlock = string.sub(section, traitStart, combineStart - 1)
	check(string.find(traitBlock, "fireCombine", 1, true) == nil, "TT-12 trait tab has no combine call")
	check(string.find(traitBlock, "CombinePets", 1, true) == nil, "TT-12 trait tab has no CombinePets")
	check(
		string.find(traitBlock, "egg", 1, true) == nil and string.find(traitBlock, "Egg", 1, true) == nil,
		"TT-12 no egg"
	)
	check(
		string.find(traitBlock, "四只", 1, true) == nil and string.find(traitBlock, "4合1", 1, true) == nil,
		"no 4合1 text on trait tab"
	)
	local combineBlock = string.sub(section, combineStart)
	check(string.find(combineBlock, "FusePet", 1, true) == nil, "combine tab has no FusePet")
	check(string.find(combineBlock, "特点", 1, true) == nil, "combine tab text has no trait wording")
	-- TT-02: FusePet is fired with materialId, only from the confirm callback
	local _, count = string.gsub(section, 'fire%("FusePet"', "")
	eq(count, 1, "single FusePet call site")
	check(
		string.find(section, 'fire("FusePet", { instanceId = id, materialId = fuseMaterial })', 1, true) ~= nil,
		"FusePet carries materialId"
	)
	check(string.find(section, "and fuseConfirming then", 1, true) ~= nil, "FusePet gated on confirm card")
	check(
		string.find(section, "setFuseTab(entry[1])", 1, true) ~= nil
			and string.find(section, "resetFuseFlow() -- crossing", 1, true) ~= nil,
		"tab switch resets flow"
	)
	for _, bad in TraitFuse.FORBIDDEN do
		check(string.find(section, bad, 1, true) == nil, "banned phrase in Lobby fuse section: " .. bad)
		local tf = fs.readFile("src/ReplicatedStorage/Shared/TraitFuse.lua")
		-- the FORBIDDEN list itself is the only place the words may appear
		local stripped = string.gsub(tf, "TraitFuse%.FORBIDDEN = {[^}]*}", "")
		check(string.find(stripped, bad, 1, true) == nil, "banned phrase in TraitFuse: " .. bad)
	end
	check(TraitFuse.TABS[1][2] == "特点融合" and TraitFuse.TABS[2][2] == "4合1", "TT-01 tab labels")
	-- server side never reintroduces auto-grab
	local svc = fs.readFile("src/Server/FuseService.lua")
	check(string.find(svc, "material_required", 1, true) ~= nil, "service demands material")
	check(string.find(svc, "MVP_FUSE_SECOND", 1, true) == nil, "service does not use second-fuse flag as shortcut")
end

print("trait_fuse_01 ok")
