--!strict
-- E-PITY-SIZE-01 (ST-05..10 / PTI-01..12): account-wide size_pity, 14 -> 15th forced Large.
-- Run: lune run tests/pity_size_01

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local EggService = require("../src/Server/EggService") :: any
local SaveStore = require("../src/Server/SaveStore") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local BaseHp = require("../src/ReplicatedStorage/Shared/BaseHp") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local Roll = require("../src/ReplicatedStorage/Shared/Roll") :: any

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

local SizeTiers = cfg("SizeTiers")
local bundle: any = {
	flags = cfg("FeatureFlags"),
	eggPools = cfg("EggPools"),
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	sizeTiers = SizeTiers,
	rarityHpMult = cfg("RarityHpMult"),
	weightHp = cfg("WeightHp"),
	petSell = cfg("PetSell"),
	constants = constants,
}

local function makeRng(seed: number): () -> number
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
end

local function ctxWith(rng: () -> number): any
	return {
		flags = bundle.flags,
		spendSource = "gameplay",
		eggPools = bundle.eggPools,
		pets = bundle.pets,
		rarities = bundle.rarities,
		qualities = bundle.qualities,
		elements = bundle.elements,
		sizeTiers = SizeTiers,
		rng = rng,
	}
end

local function newProfile(): any
	local p = Factory.new(constants)
	p.egg_tokens = 1e9
	return p
end

-- rng that always rolls the smallest tier (and first pet/quality/element)
local function lowRng(): number
	return 0.001
end

-- PTI-03: table untouched
eq(SizeTiers.byId[1].battle_scale, 0.6, "s1")
eq(SizeTiers.byId[2].battle_scale, 1.0, "s2")
eq(SizeTiers.byId[3].battle_scale, 1.8, "s3")
eq(SizeTiers.byId[1].weight, 60, "w1")
eq(SizeTiers.byId[2].weight, 30, "w2")
eq(SizeTiers.byId[3].weight, 10, "w3")

-- ST-06 / PTI-06/07: field default + hydrate
eq(Factory.new(constants).size_pity, 0, "new profile size_pity 0")
eq(SaveStore.hydrate({ pets = {} }).size_pity, 0, "legacy save hydrates to 0")
eq(SaveStore.hydrate({ pets = {}, size_pity = 99 }).size_pity, 14, "clamped high")
eq(SaveStore.hydrate({ pets = {}, size_pity = -3 }).size_pity, 0, "clamped low")
eq(SaveStore.hydrate({ pets = {}, size_pity = "x" }).size_pity, 0, "bad type")
local packed = SaveStore.pack({ pets = {}, pity = { starter = 5 }, size_pity = 9 })
local reloaded = SaveStore.hydrate(table.clone(packed))
eq(reloaded.size_pity, 9, "size_pity survives pack/hydrate")
eq(reloaded.pity.starter, 5, "rarity pity isolated")

-- PTI-01/02/05: 14 misses then 15th forced
do
	local p = newProfile()
	local ctx = ctxWith(lowRng)
	for i = 1, 14 do
		local r = EggService.hatch(p, "starter", ctx)
		check(r.ok, "hatch ok " .. i)
		eq(r.size_tier, 1, "draw " .. i .. " not forced")
		eq(r.size_pity_forced, false, "draw " .. i .. " flag")
		eq(p.size_pity, i, "counter after " .. i)
	end
	local r15 = EggService.hatch(p, "starter", ctx)
	eq(r15.size_tier, 3, "15th forced Large")
	eq(r15.size_pity_forced, true, "forced flag")
	eq(p.size_pity, 0, "reset after forced")
	-- ST-07 / PTI-04: only size_tier differs; same rng stream gives same other fields
	local a, b = newProfile(), newProfile()
	b.size_pity = 14
	local ra = EggService.hatch(a, "starter", ctxWith(lowRng))
	local rb = EggService.hatch(b, "starter", ctxWith(lowRng))
	eq(ra.pet.pet_id, rb.pet.pet_id, "pet_id same")
	eq(ra.quality, rb.quality, "quality same")
	eq(ra.element, rb.element, "element same")
	eq(ra.pity, rb.pity, "rarity pity same")
	check(ra.size_tier ~= rb.size_tier and rb.size_tier == 3, "only size differs")
	local tpl = bundle.pets.byId[rb.pet.pet_id]
	eq(BaseHp.petHp(ra.pet, tpl, bundle), BaseHp.petHp(rb.pet, tpl, bundle), "PTI-12 HP unchanged")
	check(
		Economy.petSellValue(rb.pet, tpl, bundle) > Economy.petSellValue(ra.pet, tpl, bundle),
		"PTI-12 value follows Large"
	)
end

-- PTI-05: natural Large resets (rng high end picks id3)
do
	local p = newProfile()
	p.size_pity = 7
	local r = EggService.hatch(
		p,
		"starter",
		ctxWith(function()
			return 0.999
		end)
	)
	eq(r.size_tier, 3, "natural large")
	eq(r.size_pity_forced, false, "natural not flagged")
	eq(p.size_pity, 0, "natural resets")
end

-- rarity pity isolation (does not touch profile.pity; PTI)
do
	local p = newProfile()
	p.size_pity = 14
	EggService.hatch(p, "starter", ctxWith(lowRng))
	eq(p.pity.starter, 1, "rarity pity independent of size forcing")
end

-- PTI-10 / ST-09: shared across pools
do
	local pools = {}
	for _, pool in bundle.eggPools.list or {} do
		table.insert(pools, pool.id)
	end
	local p = newProfile()
	local ctx = ctxWith(lowRng)
	local ok = 0
	for i = 1, 14 do
		local id = pools[(i % #pools) + 1] or "starter"
		local r = EggService.hatch(p, id, ctx)
		if r.ok then
			ok += 1
		else
			EggService.hatch(p, "starter", ctx)
		end
	end
	eq(p.size_pity, 14, "mixed pools accumulate on one counter")
	eq(EggService.hatch(p, "starter", ctx).size_tier, 3, "forced regardless of pool")
end

-- PTI-11: any 15 consecutive hatches contain Large; 1000x20 window sees >=3 tiers >=95%
do
	local rng = makeRng(20261101)
	local p = newProfile()
	local ctx = ctxWith(rng)
	local seq = {}
	for i = 1, 30000 do
		seq[i] = EggService.hatch(p, "starter", ctx).size_tier
	end
	for i = 1, #seq - 14 do
		local has = false
		for j = i, i + 14 do
			if seq[j] == 3 then
				has = true
				break
			end
		end
		check(has, "window " .. i .. " has no Large")
	end
	local hit, trials = 0, 1000
	for _, seed in { 1, 7, 42 } do
		local pr = newProfile()
		local c = ctxWith(makeRng(seed))
		for _ = 1, trials do
			local seen, n = {}, 0
			for _ = 1, 20 do
				local t = EggService.hatch(pr, "starter", c).size_tier
				if not seen[t] then
					seen[t] = true
					n += 1
				end
			end
			if n >= 3 then
				hit += 1
			end
		end
	end
	local ratio = hit / (trials * 3)
	print(string.format("20-draw >=3 tiers with pity: %.2f%%", ratio * 100))
	check(ratio >= 0.95, "MC >=95%")
end

-- PTI-08/09 + ST-08: per-draw, sole roll site, no batch/offline bypass
local egg = fs.readFile("src/Server/EggService.lua")
check(string.find(egg, "size_pity", 1, true) ~= nil, "EggService uses size_pity")
local net = fs.readFile("src/Server/Net.lua")
local _, hatchCalls = string.gsub(net, "EggService%.hatch%(", "")
eq(hatchCalls, 1, "single hatch call site (Net HatchEgg), one draw per call")
check(string.find(net, "profile.size_pity", 1, true) == nil, "Net does not mutate size_pity")
for _, f in { "src/ReplicatedStorage/Shared/Incubator.lua", "src/Server/CombineService.lua" } do
	check(string.find(fs.readFile(f), "size_pity", 1, true) == nil, f .. " must not touch size_pity")
end
-- size_pity never in HP / DPS / shield / offline
for _, f in
	{
		"src/ReplicatedStorage/Shared/BaseHp.lua",
		"src/ReplicatedStorage/Shared/CombatPipeline.lua",
		"src/ReplicatedStorage/Shared/Shield.lua",
		"src/ReplicatedStorage/Shared/OfflinePay.lua",
	}
do
	local ok, src = pcall(fs.readFile, f)
	if ok then
		check(string.find(src, "size_pity", 1, true) == nil, f .. " must not read size_pity")
	end
end
-- Roll sanity import used
check(Roll ~= nil, "Roll")

print("pity_size_01 ok")
return true
