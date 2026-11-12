--!strict
-- E-PITY-SIZE-02: size-pity UI lock (ST-12/13 pity part, GST-06/07 size force). SHOW-01 wiring is reconciled, not redone.
-- Run: lune run tests/pity_size_02

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local EggOdds = require("../src/ReplicatedStorage/Shared/EggOdds") :: any
local HudSafe = require("../src/ReplicatedStorage/Shared/HudSafe") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local HatchVfx = require("../src/ReplicatedStorage/Shared/HatchVfx") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local EggService = require("../src/Server/EggService") :: any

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
	fusions = cfg("Fusions"),
	materials = cfg("Materials"),
	gems = cfg("Gems"),
	products = cfg("Products"),
	constants = constants,
}
local function ctx(): any
	return {
		flags = bundle.flags,
		spendSource = "gameplay",
		eggPools = bundle.eggPools,
		pets = bundle.pets,
		rarities = bundle.rarities,
		qualities = bundle.qualities,
		elements = bundle.elements,
		sizeTiers = SizeTiers,
		rng = function()
			return 0.001
		end,
	}
end

-- Hard boundaries: 14/15, weights, w1-5 SHA.
eq(EggOdds.SIZE_PITY_FORCE_AT, 14, "force at 14")
eq(EggOdds.SIZE_PITY_CEILING, 15, "ceiling 15")
eq(EggService.SIZE_PITY_FORCE_AT, 14, "server force 14")
eq(SizeTiers.byId[1].weight, 60, "w1")
eq(SizeTiers.byId[2].weight, 30, "w2")
eq(SizeTiers.byId[3].weight, 10, "w3")
local waves = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
eq(#waves, 2339, "Waves.lua size")

-- ST-12 / GST-06: bar X/15 follows profile.size_pity through StateView.
for _, n in { 0, 1, 7, 13, 14 } do
	local p = Factory.new(constants)
	p.size_pity = n
	local sv = StateView.build(p, bundle, nil, false, { now = 0 })
	eq(sv.sizePity.pulls, n, "stateview pulls " .. n)
	eq(sv.sizePity.ceiling, 15, "stateview ceiling")
	local v = EggOdds.view(bundle, "starter", sv.pity.pulls, sv.sizePity.pulls)
	eq(v.sizeBar, string.format("大档进度 %d/15", n), "bar text " .. n)
end

-- Real hatch loop: 14 -> forced draw -> 0/15, odds follow the server counter.
do
	local p = Factory.new(constants)
	p.egg_tokens = 1e9
	local c = ctx()
	for _ = 1, 14 do
		EggService.hatch(p, "starter", c)
	end
	local sv = StateView.build(p, bundle, nil, false, { now = 0 })
	local v = EggOdds.view(bundle, "starter", sv.pity.pulls, sv.sizePity.pulls)
	eq(v.sizeBar, "大档进度 14/15", "bar before forced draw")
	eq(v.sizeForced, true, "forced flag at 14")
	local forcedSum = 0
	for _, row in v.sizeRows do
		if row.id == "3" then
			eq(row.pctText, "100%", "large 100% when forced")
		else
			eq(row.zero, true, "other tier zero when forced")
			eq(row.pctText, EggOdds.ZERO_LABEL, "other tier neutral label")
		end
		forcedSum += 1
	end
	eq(forcedSum, 3, "all three tiers shown when forced")
	check(v.sizeNote == EggOdds.SIZE_FULL_NOTE, "forced neutral note")
	local r = EggService.hatch(p, "starter", c)
	eq(r.size_pity_forced, true, "forced draw")
	local sv2 = StateView.build(p, bundle, nil, false, { now = 0 })
	local v2 = EggOdds.view(bundle, "starter", sv2.pity.pulls, sv2.sizePity.pulls)
	eq(v2.sizeBar, "大档进度 0/15", "bar back to 0/15")
	eq(v2.sizeForced, false, "forced cleared")
	eq(v2.sizeNote, nil, "note cleared")
	eq(v2.sizeRows[1].pctText, "60%", "% back to base w1")
	eq(v2.sizeRows[2].pctText, "30%", "% back to base w2")
	eq(v2.sizeRows[3].pctText, "10%", "% back to base w3")
end

-- No fake base table at 13 (not forced yet).
do
	local v = EggOdds.view(bundle, "starter", 0, 13)
	eq(v.sizeForced, false, "13 not forced")
	eq(v.sizeRows[3].pctText, "10%", "13 shows base")
end

-- ST-13 / Kids: every text surface clean, copy is neutral.
for _, n in { 0, 5, 13, 14 } do
	for _, pulls in { 0, 49, 60, 80 } do
		local v = EggOdds.view(bundle, "starter", pulls, n)
		eq(v.forbiddenHits, 0, "view forbidden hits")
		eq(EggOdds.scanForbidden(v.lines), 0, "lines clean")
	end
end
local extra = {
	EggOdds.DETAILS_BODY,
	EggOdds.DYNAMIC_NOTE,
	EggOdds.SIZE_FULL_NOTE,
	EggOdds.sizeProgress(14),
	HatchVfx.VALUE_HINT,
	HudSafe.formatTopCurrency(1, 2, 3, 80, ""),
}
eq(EggOdds.scanForbidden(extra), 0, "static copy clean")
for _, word in
	{
		"保证出金",
		"必出稀有",
		"再抽必中",
		"保证",
		"必出",
		"必中",
		"大=肉",
		"更高伤",
		"快抽",
		"别错过",
	}
do
	check(EggOdds.containsForbidden("x" .. word), "blacklist has " .. word)
end
check(EggOdds.containsForbidden("大档必出"), "必出 caught")
check(not EggOdds.containsForbidden(EggOdds.sizeProgress(14)), "bar not flagged")

-- Isolation: top bar says 稀有保底, never the size-bar wording.
local top = HudSafe.formatTopCurrency(10, 5, 12, 80, "")
check(string.find(top, "稀有保底 12/80", 1, true) ~= nil, "top bar rare pity")
check(string.find(top, "大档", 1, true) == nil, "top bar has no size wording")
check(string.find(EggOdds.sizeProgress(3), "稀有", 1, true) == nil, "size bar has no rare wording")

-- ST-16 guard: no rare pity numbers written by this slice; pity cap config untouched.
local eggOdds = fs.readFile("src/ReplicatedStorage/Shared/EggOdds.lua")
check(string.find(eggOdds, "rare_plus_ceiling =", 1, true) == nil, "EggOdds writes no rare ceiling")
eq(bundle.eggPools.byId.starter.pity.rare_plus_ceiling, 80, "starter rare cap untouched")
local lobby = fs.readFile("src/Client/Lobby.client.lua")
check(string.find(lobby, "size_pity", 1, true) == nil, "client never touches profile.size_pity")
check(string.find(lobby, "state.sizePity", 1, true) ~= nil, "lobby reads StateView.sizePity")

print("pity_size_02 PASS")
