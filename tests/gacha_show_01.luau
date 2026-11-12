--!strict
-- E-GACHA-SHOW-01 (GST-01..09+15 + GST-06/07 size bar): odds display, Kids ban, size pity UI fields.
-- Run: lune run tests/gacha_show_01

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local EggOdds = require("../src/ReplicatedStorage/Shared/EggOdds") :: any
local HudSafe = require("../src/ReplicatedStorage/Shared/HudSafe") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local TraitFuse = require("../src/ReplicatedStorage/Shared/TraitFuse") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local Economy = require("../src/ReplicatedStorage/Shared/Economy") :: any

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

local bundle: any = {
	flags = cfg("FeatureFlags"),
	eggPools = cfg("EggPools"),
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	sizeTiers = cfg("SizeTiers"),
	fusions = cfg("Fusions"),
	materials = cfg("Materials"),
	gems = cfg("Gems"),
	products = cfg("Products"),
	constants = constants,
}

-- Weights must be untouched (GST hard boundary).
eq(bundle.sizeTiers.byId[1].weight, 60, "size w1")
eq(bundle.sizeTiers.byId[2].weight, 30, "size w2")
eq(bundle.sizeTiers.byId[3].weight, 10, "size w3")
eq(bundle.eggPools.byId.starter.entries[1].weight, 300, "pet weight")
eq(bundle.qualities.byId.Normal.egg_weight, 92, "quality weight")

-- GST-02/03: three columns from Config, no hardcoded % in module constants beyond labels.
local base = EggOdds.view(bundle, "starter", 0, 0)
eq(base.poolId, "starter", "starter pool")
check(#base.petRows >= 3, "pet rows")
check(#base.rarityRows >= 2, "rarity rows")
check(#base.sizeRows == 3, "size rows base")
check(base.sumNote == EggOdds.SUM_NOTE, "sum note")
check(string.find(base.detailsBody, "舍入", 1, true) ~= nil, "details has rounding")
check(string.find(base.detailsBody, "稀有保底", 1, true) ~= nil, "details mentions rare pity")
eq(base.forbiddenHits, 0, "base view kids clean")

-- weight=0 qualities (Galaxy) not shown as a live % for starter
for _, row in base.qualityRows do
	check(row.id ~= "Galaxy" and row.id ~= "Mirage", "reserved quality hidden")
	check(row.zero == false, "live quality not zero-labeled in hideZero mode")
end

-- Pool switch changes table (GST-01)
local rainbow = EggOdds.view(bundle, "event_rainbow", 0, 0)
check(#rainbow.petRows < #base.petRows, "event pool fewer pets")
check(rainbow.poolId == "event_rainbow", "event id")
local starterPetIds = {}
for _, row in base.petRows do
	starterPetIds[row.id] = true
end
local sawOnlyEvent = false
for _, row in rainbow.petRows do
	if starterPetIds[row.id] ~= true then
		sawOnlyEvent = true
	end
end
-- event pets are subset; at least tables differ by count / names joined
local baseJoin, rainJoin = "", ""
for _, row in base.petRows do
	baseJoin ..= row.line
end
for _, row in rainbow.petRows do
	rainJoin ..= row.line
end
check(baseJoin ~= rainJoin, "pool switch changes pet table")

-- GST-05 sum note always present
check(string.find(base.sumNote, "100%", 1, true) ~= nil, "sum note 100%")

-- GST-07 size force: at 14, Large is 100% and others marked 本蛋不出
local forced = EggOdds.view(bundle, "starter", 0, 14)
eq(forced.sizeForced, true, "size forced flag")
local largeLine = nil
local otherZero = 0
for _, row in forced.sizeRows do
	if row.id == "3" then
		largeLine = row
	elseif row.zero then
		otherZero += 1
	end
end
check(largeLine ~= nil and largeLine.zero == false, "large live under force")
check(string.find(largeLine.pctText, "100", 1, true) ~= nil, "large 100% under force")
eq(otherZero, 2, "two non-large marked out")
eq(forced.sizeBar, "大档进度 14/15", "size bar at force threshold")
check(forced.dynamicNote ~= nil, "dynamic note when forced")

-- After reset (0) back to base weights
local resetView = EggOdds.view(bundle, "starter", 0, 0)
eq(resetView.sizeForced, false, "not forced at 0")
eq(resetView.sizeBar, "大档进度 0/15", "bar reset")

-- GST-07 rare soft pity changes displayed pet/rarity %
local soft = EggOdds.view(bundle, "starter", 80, 0)
eq(soft.rareDynamic, true, "rare dynamic at ceiling")
check(soft.dynamicNote ~= nil, "dynamic note for rare")
local baseHasCommon, softHasCommon = false, false
for _, row in base.rarityRows do
	if row.id == "Common" then
		baseHasCommon = true
	end
end
for _, row in soft.rarityRows do
	if row.id == "Common" then
		softHasCommon = true
	end
end
check(baseHasCommon, "base shows Common")
check(not softHasCommon, "at rare ceiling Common weight hits 0 and is hidden")
check(#soft.rarityRows >= 1, "rare+ rows remain under soft pity")

-- GST-06 StateView exposes sizePity
local profile = Factory.new(constants)
profile.size_pity = 9
profile.pity.starter = 12
local view = StateView.build(profile, bundle, nil, false, { now = 0 })
eq(view.sizePity.pulls, 9, "state size pulls")
eq(view.sizePity.ceiling, 15, "state size ceiling")
eq(view.pity.pulls, 12, "rare pity isolated")
eq(view.pity.ceiling, bundle.eggPools.byId.starter.pity.rare_plus_ceiling, "rare ceiling")

-- GST-08 HudSafe rare label
local top = HudSafe.formatTopCurrency(1, 2, 3, 50, "")
check(string.find(top, "稀有保底", 1, true) ~= nil, "top bar says 稀有保底")
check(string.find(top, "稀有保底 3/50", 1, true) ~= nil, "rare pity numbers")
check(string.find(top, "金币", 1, true) ~= nil and string.find(top, "蛋币", 1, true) ~= nil, "currency labels")

-- GST-09 Kids blacklist hit count 0 on egg strings
eq(EggOdds.scanForbidden(base.lines), 0, "kids scan base")
eq(EggOdds.scanForbidden(forced.lines), 0, "kids scan forced")
eq(EggOdds.scanForbidden({ top, forced.sizeBar, EggOdds.DETAILS_BODY }), 0, "kids scan hud/details")
for _, bad in EggOdds.FORBIDDEN do
	check(EggOdds.containsForbidden(bad), "detector sees " .. bad)
end

-- GST-15 negative: trait fuse / combine confirm has no odds table; cancel path untouched here
local fuseSrc = fs.readFile("src/ReplicatedStorage/Shared/TraitFuse.lua")
check(string.find(fuseSrc, "EggOdds", 1, true) == nil, "TraitFuse no EggOdds")
check(string.find(fuseSrc, "本蛋各结果概率", 1, true) == nil, "TraitFuse no odds title")
local lobby = fs.readFile("src/Client/Lobby.client.lua")
local fuseA = string.find(lobby, "-- Fuse drawer", 1, true)
local fuseB = string.find(lobby, "-- More drawer", 1, true)
check(fuseA ~= nil and fuseB ~= nil, "fuse section")
local fuseSection = string.sub(lobby, fuseA :: number, (fuseB :: number) - 1)
check(string.find(fuseSection, "EggOdds", 1, true) == nil, "fuse drawer no EggOdds")
check(string.find(fuseSection, "本蛋各结果概率", 1, true) == nil, "fuse drawer no odds block")
check(string.find(fuseSection, "sizePity", 1, true) == nil, "fuse drawer no sizePity")
-- egg drawer wires EggOdds + size bar + details
check(string.find(lobby, "EggOdds.view", 1, true) ~= nil, "lobby calls EggOdds.view")
check(string.find(lobby, "refreshEggOdds", 1, true) ~= nil, "lobby refresh")
check(
	string.find(lobby, "DETAILS_TITLE", 1, true) ~= nil or string.find(lobby, "说明", 1, true) ~= nil,
	"details entry"
)
check(string.find(lobby, "selectedEggPool", 1, true) ~= nil, "pool switch state")
-- fuse still has confirm gate; no % table API
local tfView = TraitFuse.view({
	pets = {},
	materials = {},
	coins = 0,
	traitFuseQuote = Economy.traitFuseQuote(profile, constants),
}, nil, nil, false)
check(tfView.blocked ~= nil, "fuse view still works")

-- Server size_pity still only mutated in EggService (regression)
local egg = fs.readFile("src/Server/EggService.lua")
check(string.find(egg, "size_pity", 1, true) ~= nil, "EggService size_pity")
local net = fs.readFile("src/Server/Net.lua")
check(string.find(net, "profile.size_pity", 1, true) == nil, "Net no size_pity mutate")
local fuseSvc = fs.readFile("src/Server/FuseService.lua")
check(string.find(fuseSvc, "size_pity", 1, true) == nil, "FuseService no size_pity")
local combine = fs.readFile("src/Server/CombineService.lua")
check(string.find(combine, "size_pity", 1, true) == nil, "CombineService no size_pity")

-- Config weights still match file literals (no SHOW rewrite)
local poolsFile = fs.readFile("src/ReplicatedStorage/Config/EggPools.lua")
check(string.find(poolsFile, "weight = 300", 1, true) ~= nil, "pools weights intact")
local sizeFile = fs.readFile("src/ReplicatedStorage/Config/SizeTiers.lua")
check(string.find(sizeFile, "weight = 60", 1, true) ~= nil, "size weights intact")

print("gacha_show_01 ok")
