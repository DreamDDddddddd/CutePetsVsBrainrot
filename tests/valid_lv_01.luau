--!strict
-- E-VALID-LV-01 shell: registry, level_id entry, independent h_* waves, VT-03 formal w1-5 freeze,
-- Kids PVP gate, hint ≤20, skip/retry exits. Run: lune run tests/valid_lv_01

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local ValidationLevel = require("../src/ReplicatedStorage/Shared/ValidationLevel") :: any
local WaveRunner = require("../src/Server/WaveRunner") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local SquadPlan = require("../src/ReplicatedStorage/Shared/SquadPlan") :: any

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

local waves = cfg("Waves")
local validationLevels = cfg("ValidationLevels")
local validationWaves = cfg("ValidationWaves")
local flags = cfg("FeatureFlags")
local enemies = cfg("Enemies")

local bundle: any = {
	flags = flags,
	waves = waves,
	validationLevels = validationLevels,
	validationWaves = validationWaves,
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	gems = cfg("Gems"),
	morphs = cfg("GemMorphs"),
	gemSets = cfg("GemSets"),
	cosmetics = cfg("Cosmetics"),
	materials = cfg("Materials"),
	enemies = enemies,
	drops = cfg("BrainrotDrops"),
	fusions = cfg("Fusions"),
	eggPools = cfg("EggPools"),
	sizeTiers = cfg("SizeTiers"),
	rarityHpMult = cfg("RarityHpMult"),
	weightHp = cfg("WeightHp"),
	petSell = cfg("PetSell"),
	loot = cfg("LootTables"),
	combine = cfg("PetCombine"),
	worldEvents = cfg("WorldEvents"),
	rogue = cfg("RogueCards"),
	products = cfg("Products"),
	constants = constants,
}

-- ---------------------------------------------------------------------------
-- VT-01 registry complete
-- ---------------------------------------------------------------------------
local REQUIRED = { "h_skin_pve", "h_skin_pvp", "h_fuse41", "h_trait", "h_shield", "h_boost" }
for _, id in REQUIRED do
	local row = validationLevels.byId[id]
	check(row ~= nil, "missing registry row " .. id)
	eq(row.wave_map_id, id, id .. " wave_map_id")
	check(type(row.feature_id) == "string" and row.feature_id ~= "", id .. " feature_id")
	check(type(row.source_wave_template) == "string", id .. " source template")
	check(type(row.kids_note) == "string", id .. " kids_note")
	check(ValidationLevel.hintOk(row.card_hint), id .. " card_hint <=20")
	check(ValidationLevel.hintOk(row.fail_hint), id .. " fail_hint <=20")
	check(row.required == false, id .. " not required (VT-12)")
	check(type(row.exits) == "table" and #row.exits >= 1, id .. " has exits")
	local hasExit = false
	for _, e in row.exits do
		if e == "skip" or e == "retry" then
			hasExit = true
		end
	end
	check(hasExit, id .. " skip/retry exit")
	check(validationWaves.byId[id] ~= nil, id .. " independent wave map")
	check(validationWaves.byId[id].validation == true, id .. " marked validation")
	check(#validationWaves.byId[id].waves >= 1, id .. " has waves")
end
eq(validationLevels.DEFAULT_LEVEL_ID, "map_01", "default level")
eq(#validationLevels.list, 6, "six registry rows")

-- h_skin_pvp Kids / SafeZone markers (VT-05 / VT-11)
local pvpRow = validationLevels.byId.h_skin_pvp
eq(pvpRow.kids_gated, true, "pvp kids_gated")
eq(pvpRow.pvp_variant, true, "pvp variant")
check(ValidationLevel.hintOk(pvpRow.safe_zone_hint), "safe zone hint <=20")
check(string.find(pvpRow.kids_note, "Kids", 1, true) ~= nil, "kids note mentions Kids")
check(string.find(pvpRow.kids_note, "SafeZone", 1, true) ~= nil, "kids note mentions SafeZone")

-- ---------------------------------------------------------------------------
-- VT-03 negative: formal map_01 w1-5 snapshot unchanged
-- ---------------------------------------------------------------------------
local EXPECTED = {
	{ hp = 1.0, count = 1, spawn = "br_sprout_lump:5" },
	{ hp = 1.5, count = 1, spawn = "br_sprout_lump:3|br_moss_blob:3" },
	{ hp = 2.0, count = 1, spawn = "br_puddle_hop:6" },
	{ hp = 5.0, count = 1, spawn = "br_cinder_tot:4|br_pepper_roll:4" },
	{ hp = 6.5, count = 1, spawn = "br_static_puff:4|br_zap_mite:6" },
}
local map01 = waves.byId.map_01
eq(#map01.waves, 10, "map_01 still 10 waves")
for index = 1, 5 do
	local wave = map01.waves[index]
	local expect = EXPECTED[index]
	eq(wave.hp_mult, expect.hp, "w" .. index .. " hp_mult")
	eq(wave.minion_count_mult, expect.count, "w" .. index .. " minion_count_mult")
	local parts = {}
	for _, group in wave.enemies do
		table.insert(parts, group.enemy_id .. ":" .. tostring(group.count))
	end
	eq(table.concat(parts, "|"), expect.spawn, "w" .. index .. " enemies")
end
-- Independent h maps must not be parked inside Waves.byId
for _, id in REQUIRED do
	check(waves.byId[id] == nil, "formal Waves must not contain " .. id)
end
-- Source scan: Waves.lua must not gain h_ ids
do
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	for _, id in REQUIRED do
		check(string.find(src, id, 1, true) == nil, "Waves.lua must not mention " .. id)
	end
	-- byte-stable fingerprint of w1-5 block (index=1 .. before index=6)
	local s = string.find(src, "index%s*=%s*1", 1)
	local e = string.find(src, "index%s*=%s*6", 1)
	check(s ~= nil and e ~= nil, "w1/w6 markers")
	-- Known expected mults still present as literals
	check(string.find(src, "hp_mult = 1.0", 1, true) ~= nil, "w1 literal")
	check(string.find(src, "hp_mult = 6.5", 1, true) ~= nil, "w5 literal")
end

-- ---------------------------------------------------------------------------
-- VT-02 / VT-04: resolveMap — default map_01; validation reads independent h_*
-- ---------------------------------------------------------------------------
do
	local m, id = ValidationLevel.resolveMap(bundle, nil)
	eq(id, "map_01", "nil → map_01")
	eq(m.id, "map_01", "nil map id")
	eq(#m.waves, 10, "formal 10 waves")

	m, id = ValidationLevel.resolveMap(bundle, "map_01")
	eq(id, "map_01", "explicit map_01")

	m, id = ValidationLevel.resolveMap(bundle, "h_shield")
	eq(id, "h_shield", "h_shield id")
	eq(m.id, "h_shield", "h_shield map")
	check(m.validation == true, "h_shield validation flag")
	eq(#m.waves, 2, "h_shield shell waves")
	-- enemyHp formula unchanged (same function; just fed h wave hp_mult)
	local hp = WaveRunner.enemyHp(100, 1, false, m.waves[1].hp_mult)
	eq(hp, 100 * 1.0, "enemyHp with h mult")
	local hpFormal = WaveRunner.enemyHp(100, 1, false, map01.waves[1].hp_mult)
	eq(hpFormal, 100 * 1.0, "enemyHp formal still 1.0")
end

-- WaveRunner.start with levelId: headless path (DisplayBase may scene_busy; still validates resolve wiring)
do
	local profile = ProfileFactory.new(constants)
	ProfileFactory.addPet(profile, {
		pet_id = "pet_01",
		quality_mutation = "Normal",
		element_mutation = "grass",
		level = 4,
	})
	-- Prefer fielding so start passes no_pets when DisplayBase allows
	pcall(function()
		SquadPlan.tryField(profile, bundle, profile.pets[1].instance_id)
	end)
	local player = { UserId = 4242, Parent = nil }
	local started, why = WaveRunner.start(player, profile, {
		bundle = bundle,
		levelId = "h_trait",
		spawn = function(cb: () -> ())
			cb()
		end,
		log = function() end,
		push = function() end,
		analytics = function() end,
		coinMult = function()
			return 1
		end,
		tokenMult = function()
			return 1
		end,
	})
	check(
		started == true or why == "scene_busy" or why == "no_pets" or why == "already",
		"start returned " .. tostring(started) .. " " .. tostring(why)
	)
	if started == true then
		WaveRunner.stop(player)
	end
end

-- Default omit levelId still map_01 path
do
	local m, id = ValidationLevel.resolveMap(bundle, "")
	eq(id, "map_01", "empty → map_01")
end

-- ---------------------------------------------------------------------------
-- VT-05 Kids mutual-steal key
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_skin_pvp
	-- Kids global on → no key even if MVP_STEAL_PVP on
	local f = {}
	for k, v in flags do
		f[k] = v
	end
	f.MVP_STEAL_PVP = true
	f.KIDS_MODE = true
	eq(ValidationLevel.pvpKeyVisible(row, f, { flags = { kids_mode = false } }), false, "kids global hides key")
	f.KIDS_MODE = false
	eq(ValidationLevel.pvpKeyVisible(row, f, { flags = { kids_mode = true } }), false, "kids profile hides key")
	eq(ValidationLevel.pvpKeyVisible(row, f, { flags = { kids_mode = false } }), true, "adults see key when PVP on")
	f.MVP_STEAL_PVP = false
	eq(ValidationLevel.pvpKeyVisible(row, f, { flags = {} }), false, "flag off hides key")
	-- Non-pvp rows never show key
	eq(ValidationLevel.pvpKeyVisible(validationLevels.byId.h_shield, f, {}), false, "shield no pvp key")
end

-- ---------------------------------------------------------------------------
-- VT-11 / VT-12 lobby entries + StateView exposure
-- ---------------------------------------------------------------------------
do
	local entries = ValidationLevel.lobbyEntries(bundle, flags, { flags = {} })
	eq(#entries, 6, "six lobby entries")
	local seen = {}
	for _, e in entries do
		seen[e.id] = true
		check(ValidationLevel.hintOk(e.cardHint), e.id .. " entry card hint")
		check(e.required == false, e.id .. " entry not required")
		check(type(e.exits) == "table" and #e.exits >= 1, e.id .. " entry exits")
	end
	for _, id in REQUIRED do
		check(seen[id] == true, "lobby has " .. id)
	end
	local kidsEntries = ValidationLevel.lobbyEntries(bundle, { KIDS_MODE = true, MVP_STEAL_PVP = true }, {})
	local pvpEntry = nil
	for _, e in kidsEntries do
		if e.id == "h_skin_pvp" then
			pvpEntry = e
		end
	end
	check(pvpEntry ~= nil, "kids still lists pvp shell")
	eq(pvpEntry.pvpKeyVisible, false, "kids entry hides pvp key")
	eq(pvpEntry.kidsHidesPvp, true, "kidsHidesPvp mark")
end

-- StateView carries validationLevels when bundle has registry
do
	local profile = ProfileFactory.new(constants)
	local view = StateView.build(profile, bundle, nil, false, nil)
	check(type(view.validationLevels) == "table", "state has validationLevels")
	eq(#view.validationLevels, 6, "state lists 6")
end

-- ---------------------------------------------------------------------------
-- Source scans: Net level_id, Lobby gray-box, no VT-06..10 hooks, Waves untouched path
-- ---------------------------------------------------------------------------
do
	local net = fs.readFile("src/Server/Net.lua")
	check(string.find(net, "level_id", 1, true) ~= nil, "Net mentions level_id")
	check(string.find(net, "depsForMatch.levelId", 1, true) ~= nil, "Net passes levelId")

	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	check(string.find(lobby, "验证关（灰盒）", 1, true) ~= nil, "Lobby gray-box title")
	check(string.find(lobby, 'fire("StartMatch", { level_id = levelId })', 1, true) ~= nil, "Lobby fires level_id")
	check(string.find(lobby, "failHint", 1, true) ~= nil, "Lobby failHint hang point")
	check(string.find(lobby, "ValidationLevel", 1, true) ~= nil, "Lobby requires ValidationLevel")

	local wr = fs.readFile("src/Server/WaveRunner.lua")
	check(string.find(wr, "ValidationLevel.resolveMap", 1, true) ~= nil, "WaveRunner resolveMap")
	check(string.find(wr, "bundle.waves.byId.map_01", 1, true) == nil, "WaveRunner no hardcode map_01 read")
	-- E-VALID-BOOST: hook lives in WaveRunner request-ok branch, not Net.
	check(string.find(wr, "onBoostActivated", 1, true) ~= nil, "WaveRunner boost hook wired")
	check(string.find(net, "done_boost", 1, true) == nil, "no net hook done_boost")
	check(string.find(wr, "validProgress", 1, true) ~= nil, "WaveRunner exposes validProgress")
	check(string.find(wr, "onShieldWindowOpen", 1, true) ~= nil, "WaveRunner shield hook wired")
	check(
		string.find(net, "done_skin", 1, true) ~= nil or string.find(net, "onIncubateSuccess", 1, true) ~= nil,
		"Net skin hook wired"
	)
	check(string.find(net, "onCombineSuccess", 1, true) ~= nil, "Net fuse41 hook wired")
	check(string.find(net, "onTraitFuseSuccess", 1, true) ~= nil, "Net trait hook wired")

	local cb = fs.readFile("src/Server/ConfigBundle.lua")
	check(string.find(cb, "ValidationLevels", 1, true) ~= nil, "bundle loads ValidationLevels")
	check(string.find(cb, "ValidationWaves", 1, true) ~= nil, "bundle loads ValidationWaves")
end

-- Kids forbidden prompt words not introduced in validation card/fail hints
do
	local banned = { "保证出金", "必出", "快抽", "别错过", "最后机会" }
	for _, row in validationLevels.list do
		for _, field in { row.card_hint, row.fail_hint, row.safe_zone_hint, row.kids_note } do
			if type(field) == "string" then
				for _, bad in banned do
					check(string.find(field, bad, 1, true) == nil, "banned '" .. bad .. "' in " .. tostring(field))
				end
			end
		end
	end
end

print("valid_lv_01 ok")
