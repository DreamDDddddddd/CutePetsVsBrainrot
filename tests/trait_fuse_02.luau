--!strict
-- E-TRAIT-FUSE-02 (TF2-01..08). Reconciliation only: tip values are NOT changed.
-- Placeholders (first 2料+600, replace 2料+900) live in TraitFuseRecon and stay out of player text.
-- Run: lune run tests/trait_fuse_02

local fs = require("@lune/fs")
local process = require("@lune/process")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local FuseService = require("../src/Server/FuseService") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local TraitFuse = require("../src/ReplicatedStorage/Shared/TraitFuse") :: any
local Recon = require("../src/ReplicatedStorage/Shared/TraitFuseRecon") :: any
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

-- frozen tip values (we reconcile, we do not change)
eq(constants.TRAIT_FUSE_COINS, 600, "TRAIT_FUSE_COINS stays 600")
eq(constants.FIRST_DISCOUNT_COINS, 300, "FIRST_DISCOUNT_COINS stays 300")
eq(constants.FIRST_DISCOUNT_MATCHES, 14, "FIRST_DISCOUNT_MATCHES stays 14")
eq(constants.TRAIT_FUSE_MATERIALS, 1, "material cost stays 1")
check(flags.MVP_FUSE_SECOND ~= true, "second-fuse flag stays off")

-- Waves.lua untouched (weights / w1-5)
do
	local bytes = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	eq(#bytes, 2339, "Waves.lua 2339B")
	local res = process.exec("sha256sum", { "src/ReplicatedStorage/Config/Waves.lua" })
	check(string.sub(res.stdout, 1, 16) == "58c18e3a165f9be6", "Waves.lua sha prefix")
end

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

-- TF2-01: matrix. tip columns trace to the live quote; placeholders kept in dev data only.
do
	local byBranch: { [string]: any } = {}
	for _, row in Recon.rows do
		byBranch[row.branch] = row
	end
	eq(byBranch.first.placeholder.coins, 600, "placeholder first coins 600")
	eq(byBranch.first.placeholder.materials, 2, "placeholder first 2 materials")
	eq(byBranch.replace.placeholder.coins, 900, "placeholder replace coins 900")
	eq(byBranch.replace.placeholder.materials, 2, "placeholder replace 2 materials")
	eq(byBranch.first_discount.placeholder.coins, nil, "discount x 900 combo undecided")
	eq(byBranch.same_trait.tip.coins, 0, "same trait 0 coins")
	check(string.find(Recon.PLACEHOLDER_STATUS, "undecided", 1, true) ~= nil, "placeholders marked undecided")

	local profile, pet = newCase(5000)
	addCap(profile, "cap_a", "Spicy", 3)
	addCap(profile, "cap_b", "Chill", 3)
	local q = Economy.traitFuseQuote(profile, constants)
	eq(q.listPrice, 600, "first list 600")
	eq(q.payPrice, 600, "first pay 600")
	eq(q.materialCost, byBranch.first.tip.materials, "first tip materials == recon tip")
	local c0, m0 = profile.coins, Factory.countMaterial(profile, "cap_a")
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).ok, true, "first fuse")
	eq(c0 - profile.coins, q.payPrice, "first deducted == quote")
	eq(m0 - Factory.countMaterial(profile, "cap_a"), q.materialCost, "first materials deducted == quote")

	-- replace: same quote, no 900 branch
	local q2 = Economy.traitFuseQuote(profile, constants)
	eq(q2.listPrice, 600, "replace list stays 600 (no 900 branch)")
	eq(q2.payPrice, 600, "replace pay 600")
	eq(q2.materialCost, byBranch.replace.tip.materials, "replace tip materials == recon tip")
	local c1, m1 = profile.coins, Factory.countMaterial(profile, "cap_b")
	eq(FuseService.fuse(profile, pet.instance_id, "cap_b", ctx).ok, true, "replace fuse")
	eq(c1 - profile.coins, 600, "replace deducted 600")
	eq(m1 - Factory.countMaterial(profile, "cap_b"), 1, "replace deducted 1 material")

	-- same trait: 0 / 0
	addCap(profile, "cap_b2", "Chill", 1)
	local before = snapshot(profile, pet)
	eq(FuseService.fuse(profile, pet.instance_id, "cap_b2", ctx).reason, "same_trait", "same trait refused")
	eq(snapshot(profile, pet), before, "same trait 0 coins 0 materials")
end

-- TF2-02/03/04: branch label, quote-driven coins, material cost; no placeholder in player text
do
	local profile, pet = newCase(5000)
	addCap(profile, "cap_a", "Spicy", 1)
	addCap(profile, "cap_b", "Chill", 1)
	local state = stateFor(profile)
	local v = TraitFuse.view(state, pet.instance_id, "cap_b", true)
	eq(v.branch, "add", "no old = add")
	eq(v.branchText, "添加特点", "add label")
	eq(v.compare, "新特点：减速", "no old shows only the new trait")
	eq(v.warning, nil, "no warning on add")
	eq(v.costText, "消耗 1 料", "cost shown")
	eq(v.payPrice, state.traitFuseQuote.payPrice, "display == quote")

	FuseService.fuse(profile, pet.instance_id, "cap_a", ctx)
	addCap(profile, "cap_b3", "Chill", 1)
	state = stateFor(profile)
	v = TraitFuse.view(state, pet.instance_id, "cap_b3", true)
	eq(v.branch, "replace", "old trait = replace")
	eq(v.branchText, "更换特点", "replace label")
	eq(v.compare, "现有：灼烧 → 新：减速", "old -> new")
	check(string.find(v.warning, "灼烧", 1, true) ~= nil, "warning names the old trait")
	check(utf8.len(v.warning) <= 20, "warning <= 20 chars")
	eq(v.warning, TraitFuse.warningText("灼烧"), "warning sentence untouched")
	eq(v.payPrice, 600, "replace shows tip quote, not 900")

	-- player-visible text carries no placeholder as actual cost
	local texts = { v.branchText, v.compare, v.warning, v.payText, v.costText, v.blocked }
	for _, o in v.options do
		table.insert(texts, o.text)
	end
	for _, text in texts do
		check(string.find(text, "900", 1, true) == nil, "no 900 in player text: " .. text)
		check(
			string.find(text, "2 料", 1, true) == nil and string.find(text, "2料", 1, true) == nil,
			"no 2料: " .. text
		)
		check(string.find(text, "%", 1, true) == nil, "no % in " .. text)
		for _, bad in TraitFuse.FORBIDDEN do
			check(string.find(text, bad, 1, true) == nil, "forbidden phrase: " .. bad)
		end
	end
	local tf = fs.readFile("src/ReplicatedStorage/Shared/TraitFuse.lua")
	check(string.find(tf, "900", 1, true) == nil, "TraitFuse view source has no 900")
	check(string.find(tf, "TraitFuseRecon", 1, true) == nil, "view does not read dev recon table")
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	check(string.find(lobby, "TraitFuseRecon", 1, true) == nil, "Lobby does not read dev recon table")
end

-- TF2-03: ordinary / discount available / discount spent: display == deduct
do
	-- ordinary
	local p1, pet1 = newCase(2000)
	addCap(p1, "cap_a", "Spicy", 1)
	local v = TraitFuse.view(stateFor(p1), pet1.instance_id, "cap_a", true)
	eq(v.payPrice, 600, "ordinary shows 600")
	FuseService.fuse(p1, pet1.instance_id, "cap_a", ctx)
	eq(2000 - p1.coins, v.payPrice, "ordinary display == deduct")

	-- discount available (first fuse), then spent (replace)
	local p2, pet2 = newCase(2000)
	p2.stats.matches = constants.FIRST_DISCOUNT_MATCHES
	addCap(p2, "cap_a", "Spicy", 1)
	addCap(p2, "cap_b", "Chill", 1)
	v = TraitFuse.view(stateFor(p2), pet2.instance_id, "cap_a", true)
	eq(v.payPrice, 300, "discount shows 300")
	check(string.find(v.payText, "首次优惠", 1, true) ~= nil, "discount tag")
	FuseService.fuse(p2, pet2.instance_id, "cap_a", ctx)
	eq(2000 - p2.coins, 300, "discount display == deduct")
	v = TraitFuse.view(stateFor(p2), pet2.instance_id, "cap_b", true)
	eq(v.branch, "replace", "replace branch")
	eq(v.payPrice, 600, "discount used: restores list")
	local c = p2.coins
	FuseService.fuse(p2, pet2.instance_id, "cap_b", ctx)
	eq(c - p2.coins, v.payPrice, "after-discount display == deduct")

	-- discount eligibility reads the quote, not the branch: replace-first (legacy fused pet) still gets it once
	local p3, pet3 = newCase(2000)
	p3.stats.matches = constants.FIRST_DISCOUNT_MATCHES
	addCap(p3, "cap_a", "Spicy", 1)
	addCap(p3, "cap_b", "Chill", 1)
	pet3.fusion_id = "fuse_spicy_1"
	pet3.fusion_generation = 1
	v = TraitFuse.view(stateFor(p3), pet3.instance_id, "cap_b", true)
	eq(v.branch, "replace", "legacy-fused is replace")
	eq(v.payPrice, 300, "discount follows the quote, not the branch name")
	FuseService.fuse(p3, pet3.instance_id, "cap_b", ctx)
	eq(2000 - p3.coins, 300, "display == deduct")
end

-- TF2-04: material short cannot confirm / deduct; count unchanged
do
	local profile, pet = newCase(2000)
	local before = snapshot(profile, pet)
	eq(FuseService.fuse(profile, pet.instance_id, "cap_none", ctx).reason, "missing_material", "no material")
	eq(snapshot(profile, pet), before, "missing material: 0 deduct")
	local v = TraitFuse.view(stateFor(profile), pet.instance_id, nil, true)
	eq(v.canOpenConfirm, false, "no material: confirm closed")
	eq(#v.options, 0, "no usable material listed")
	-- stack of 0 is not a pick
	addCap(profile, "cap_z", "Spicy", 1)
	Factory.consumeMaterial(profile, "cap_z", 1)
	v = TraitFuse.view(stateFor(profile), pet.instance_id, "cap_z", true)
	eq(v.canOpenConfirm, false, "empty stack: confirm closed")
	-- service threshold follows the constant: a cost above stock refuses without deduct
	addCap(profile, "cap_y", "Spicy", 1)
	local snap = snapshot(profile, pet)
	local hi: any = table.clone(constants)
	hi.TRAIT_FUSE_MATERIALS = 2
	local r = FuseService.fuse(
		profile,
		pet.instance_id,
		"cap_y",
		{ flags = flags, fusions = fusions, pets = pets, constants = hi }
	)
	eq(r.reason, "missing_material", "cost 2 with 1 in stock refuses (constant-driven, not hard-coded)")
	eq(snapshot(profile, pet), snap, "refusal deducts nothing")
	eq(constants.TRAIT_FUSE_MATERIALS, 1, "shipped constant untouched")
end

-- TF2-06 / TF2-07: regression locks (cancel / failures / rapid clicks)
do
	local profile, pet = newCase(100)
	addCap(profile, "cap_a", "Spicy", 1)
	local before = snapshot(profile, pet)
	local state = stateFor(profile)
	TraitFuse.view(state, pet.instance_id, "cap_a", true)
	TraitFuse.view(state, pet.instance_id, "cap_a", false) -- cancel
	eq(snapshot(profile, pet), before, "cancel/preview charges nothing")
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).reason, "not_enough_coins", "short coins")
	eq(snapshot(profile, pet), before, "short coins deduct nothing")
	profile.coins = 700
	eq(FuseService.fuse(profile, pet.instance_id, "cap_a", ctx).ok, true, "retry ok")
	eq(profile.coins, 100, "charged once")
	local svc = fs.readFile("src/Server/FuseService.lua")
	check(string.find(svc, "MVP_FUSE_SECOND", 1, true) == nil, "no second-fuse flag read")
	local net = fs.readFile("src/Server/Net.lua")
	check(string.find(net, 'allow(player, "fuse", 0.3)', 1, true) ~= nil, "0.3s limiter kept")
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	local _, count = string.gsub(lobby, 'fire%("FusePet"', "")
	eq(count, 1, "single FusePet call site")
end

print("trait_fuse_02 ok")
