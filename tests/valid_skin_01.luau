--!strict
-- E-VALID-SKIN (VH-01..04): skin validation break hook.
-- Run: lune run tests/valid_skin_01
local fs = require("@lune/fs")

local ValidationProgress = require("../src/ReplicatedStorage/Shared/ValidationProgress") :: any
local ValidationLevel = require("../src/ReplicatedStorage/Shared/ValidationLevel") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local StealService = require("../src/Server/StealService") :: any
local PvpService = require("../src/Server/PvpService") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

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

local validationLevels = cfg("ValidationLevels")
local flags = cfg("FeatureFlags")
local waves = cfg("Waves")

local function newProfile(): any
	local p: any = ProfileFactory.new(constants)
	p.flags.unlock_steal_pve = true
	return p
end

local on = { MVP_STEAL_PVE = true, MVP_INCUBATOR = true, MVP_STEAL_PVP = true, KIDS_MODE = false }
local nearNest = { x = StealService.NEST_POS.x + 2, z = StealService.NEST_POS.z }
local inPen = { x = StealService.PEN_POS.x, z = StealService.PEN_POS.z }
local outside = { x = StealService.PEN_POS.x + 80, z = StealService.PEN_POS.z }

local function stealIncubate(profile: any): (boolean, string)
	local world = StealService.newWorld()
	local okS, whyS = StealService.steal(world, profile, {
		flags = on,
		now = 100,
		pos = nearNest,
		inCombat = false,
		userId = 1,
	})
	if not okS then
		return false, whyS
	end
	local okI, whyI = StealService.incubateCarried(profile, 1, {
		now = 1000,
		pos = inPen,
		inCombat = false,
	})
	return okI, whyI
end

-- ---------------------------------------------------------------------------
-- Schema nail
-- ---------------------------------------------------------------------------
eq(ValidationProgress.isSkinLevel("h_skin_pve"), true, "VH schema h_skin_pve")
eq(ValidationProgress.isSkinLevel("h_skin_pvp"), true, "VH schema h_skin_pvp")
eq(ValidationProgress.isSkinLevel("h_fuse41"), false, "VH schema not fuse")
eq(ValidationProgress.isSkinLevel("map_01"), false, "VH schema not formal")

-- ---------------------------------------------------------------------------
-- VH-01: h_skin_pve incubate → done_skin; StateView readable; fail does not write
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	eq(p.validationLevelId, "h_skin_pve", "VH-01 primed levelId")
	eq(ValidationProgress.view(p).done_skin, false, "VH-01 starts false")

	local okFail, whyFail = StealService.incubateCarried(p, 1, { now = 1, pos = inPen, inCombat = false })
	eq(okFail, false, "VH-01 no-carry incubate fails")
	eq(whyFail, "no_carry", "VH-01 fail reason")
	-- Net only calls onIncubateSuccess after ok; failure must leave flag false.
	eq(ValidationProgress.view(p).done_skin, false, "VH-01 fail path does not set")

	local ok, why = stealIncubate(p)
	eq(ok, true, "VH-01 steal→incubate ok: " .. tostring(why))
	local marked = ValidationProgress.onIncubateSuccess(p)
	eq(marked, true, "VH-01 mark returns true")
	eq(p.validProgress.done_skin, true, "VH-01 profile.validProgress.done_skin")
	local view = ValidationProgress.view(p)
	eq(view.done_skin, true, "VH-01 view.done_skin")
	eq(view.activeSkin, true, "VH-01 view.activeSkin")
	eq(view.levelId, "h_skin_pve", "VH-01 view.levelId")
end

-- StateView exposes validProgress
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	stealIncubate(p)
	ValidationProgress.onIncubateSuccess(p)
	local bundle: any = {
		flags = flags,
		pets = cfg("Pets"),
		rarities = cfg("Rarities"),
		qualities = cfg("Qualities"),
		elements = cfg("Elements"),
		gems = cfg("Gems"),
		morphs = cfg("GemMorphs"),
		gemSets = cfg("GemSets"),
		cosmetics = cfg("Cosmetics"),
		materials = cfg("Materials"),
		enemies = cfg("Enemies"),
		drops = cfg("BrainrotDrops"),
		fusions = cfg("Fusions"),
		eggPools = cfg("EggPools"),
		products = cfg("Products"),
		constants = constants,
		waves = waves,
		validationLevels = validationLevels,
		validationWaves = cfg("ValidationWaves"),
	}
	-- minimal StateView may need more; wrap
	local okBuild, built = pcall(function()
		return StateView.build(p, bundle, nil, false, { now = 1000 })
	end)
	check("VH-01 StateView.build ok", okBuild)
	if okBuild then
		eq(built.validProgress ~= nil, true, "VH-01 StateView.validProgress present")
		eq(built.validProgress.done_skin, true, "VH-01 StateView.done_skin true")
	end
end

-- ---------------------------------------------------------------------------
-- VH-01 / negative: non-validation path must NOT write done_skin
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.clearActive(p) -- formal / no context
	stealIncubate(p)
	local marked = ValidationProgress.onIncubateSuccess(p)
	eq(marked, false, "non-valid incubate does not mark")
	eq(ValidationProgress.view(p).done_skin, false, "non-valid done_skin stays false")
end

do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41") -- other feature context
	stealIncubate(p)
	local marked = ValidationProgress.onIncubateSuccess(p)
	eq(marked, false, "fuse context does not mark skin")
	eq(ValidationProgress.view(p).done_skin, false, "fuse context done_skin false")
end

-- ---------------------------------------------------------------------------
-- VH-02: h_skin_pvp Kids / SafeZone; shared done_skin (no done_skin_pvp)
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_skin_pvp
	eq(row.pvp_variant, true, "VH-02 pvp_variant")
	eq(row.kids_gated, true, "VH-02 kids_gated")
	local adultFlags = { MVP_STEAL_PVP = true, KIDS_MODE = false }
	local kidsFlags = { MVP_STEAL_PVP = true, KIDS_MODE = true }
	eq(ValidationLevel.pvpKeyVisible(row, kidsFlags, { flags = {} }), false, "VH-02 Kids global hides key")
	eq(
		ValidationLevel.pvpKeyVisible(row, adultFlags, { flags = { kids_mode = true } }),
		false,
		"VH-02 Kids profile hides key"
	)
	eq(
		ValidationLevel.pvpKeyVisible(row, adultFlags, { flags = { kids_mode = false } }),
		true,
		"VH-02 adult key visible"
	)

	-- SafeZone: Pen is safe; outside is not
	check("VH-02 inSafeZone pen", PvpService.inSafeZone(inPen) == true)
	check("VH-02 outside not safe", PvpService.inSafeZone(outside) == false)

	-- Trip refused in SafeZone (existing M2 rule; assert still)
	local st = PvpService.newState()
	local atk = newProfile()
	local vic = newProfile()
	atk.flags.pvp_participate = true
	vic.flags.pvp_allow_be_stolen = true
	vic.carrying_egg = { egg_id = "egg_starter", stolen_at = 1 }
	local world = StealService.newWorld()
	local okTrip, whyTrip = PvpService.trip(st, world, atk, vic, {
		flags = adultFlags,
		now = 10,
		attackerId = 1,
		targetId = 2,
		attackerPos = inPen,
		targetPos = inPen, -- victim in SafeZone
		attackerCombat = false,
		targetCombat = false,
	})
	eq(okTrip, false, "VH-02 SafeZone trip refused")
	eq(whyTrip, "safe_zone", "VH-02 safe_zone reason")

	-- Shared done_skin for pvp level
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pvp")
	stealIncubate(p)
	ValidationProgress.onIncubateSuccess(p)
	eq(p.validProgress.done_skin, true, "VH-02 shared done_skin on pvp level")
	-- no sub-flag invented
	eq(p.validProgress.done_skin_pvp, nil, "VH-02 no done_skin_pvp subflag")
end

-- ---------------------------------------------------------------------------
-- VH-03: no deadlock — drop/pickup retry; required=false; exits; fail doesn't lock
-- ---------------------------------------------------------------------------
do
	local pve = validationLevels.byId.h_skin_pve
	local pvp = validationLevels.byId.h_skin_pvp
	eq(pve.required, false, "VH-03 pve not required")
	eq(pvp.required, false, "VH-03 pvp not required")
	local function hasExit(row: any, name: string): boolean
		for _, e in row.exits do
			if e == name then
				return true
			end
		end
		return false
	end
	check("VH-03 pve retry", hasExit(pve, "retry"))
	check("VH-03 pve skip", hasExit(pve, "skip"))
	check("VH-03 pve pure_pve", hasExit(pve, "pure_pve"))
	check("VH-03 pvp retry", hasExit(pvp, "retry"))
	check("VH-03 pvp skip", hasExit(pvp, "skip"))
	check("VH-03 pvp pure_pve", hasExit(pvp, "pure_pve"))

	-- drop → pickup → incubate still works (retry path)
	local world = StealService.newWorld()
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	StealService.steal(world, p, { flags = on, now = 1, pos = nearNest, inCombat = false, userId = 1 })
	local dropPos = { x = nearNest.x + 1, z = nearNest.z }
	check("VH-03 drop ok", StealService.dropEgg(world, 1, p, dropPos, 2) == true)
	eq(p.carrying_egg, nil, "VH-03 after drop no carry")
	eq(ValidationProgress.view(p).done_skin, false, "VH-03 drop does not complete")
	local okP, whyP = StealService.pickup(world, p, {
		flags = on,
		now = 3,
		pos = dropPos,
		inCombat = false,
		userId = 1,
		canGrabForeign = false,
	})
	eq(okP, true, "VH-03 pickup retry: " .. tostring(whyP))
	local okI = StealService.incubateCarried(p, 1, { now = 4, pos = inPen, inCombat = false })
	eq(okI, true, "VH-03 incubate after pickup")
	ValidationProgress.onIncubateSuccess(p)
	eq(p.validProgress.done_skin, true, "VH-03 done after retry")

	-- failed incubate (not in pen) does not lock / does not set
	local p2 = newProfile()
	ValidationProgress.prime(p2, "h_skin_pve")
	local w2 = StealService.newWorld()
	StealService.steal(w2, p2, { flags = on, now = 1, pos = nearNest, inCombat = false, userId = 1 })
	local okBad, whyBad = StealService.incubateCarried(p2, 1, {
		now = 2,
		pos = nearNest, -- not in pen
		inCombat = false,
	})
	eq(okBad, false, "VH-03 not_in_pen fails")
	eq(whyBad, "not_in_pen", "VH-03 not_in_pen reason")
	-- do NOT call onIncubateSuccess on failure
	eq(ValidationProgress.view(p2).done_skin, false, "VH-03 fail does not set flag")
	eq(p2.carrying_egg ~= nil, true, "VH-03 egg kept on fail (no swallow)")
end

-- ---------------------------------------------------------------------------
-- VH-04 negative: Waves.lua untouched; StealService CD/drop formulas unchanged markers
-- ---------------------------------------------------------------------------
do
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	check("VH-04 Waves no h_skin_pve", string.find(src, "h_skin_pve", 1, true) == nil)
	check("VH-04 Waves no h_skin_pvp", string.find(src, "h_skin_pvp", 1, true) == nil)
	check("VH-04 Waves no done_skin", string.find(src, "done_skin", 1, true) == nil)

	-- formal w1-5 snapshot (same as shell)
	local map = waves.byId.map_01
	eq(map.waves[1].hp_mult, 1.0, "VH-04 w1 hp")
	eq(map.waves[2].hp_mult, 1.5, "VH-04 w2 hp")
	eq(map.waves[3].hp_mult, 2.0, "VH-04 w3 hp")
	eq(map.waves[4].hp_mult, 5.0, "VH-04 w4 hp")
	eq(map.waves[5].hp_mult, 6.5, "VH-04 w5 hp")

	local stealSrc = fs.readFile("src/Server/StealService.lua")
	check("VH-04 StealService GROUND_TTL 30", string.find(stealSrc, "GROUND_TTL = 30", 1, true) ~= nil)
	check("VH-04 StealService NEST_RESPAWN 15", string.find(stealSrc, "NEST_RESPAWN = 15", 1, true) ~= nil)
	check("VH-04 StealService CARRY_SPEED 0.9", string.find(stealSrc, "CARRY_SPEED_MULT = 0.9", 1, true) ~= nil)
	-- no second skin rule module invented in StealService
	check("VH-04 no done_skin inside StealService", string.find(stealSrc, "done_skin", 1, true) == nil)

	local pvpSrc = fs.readFile("src/Server/PvpService.lua")
	check("VH-04 PROTECT_SECS 45 kept", string.find(pvpSrc, "PROTECT_SECS = 45", 1, true) ~= nil)
	check("VH-04 ATTACK_CD 5 kept", string.find(pvpSrc, "ATTACK_CD = 5", 1, true) ~= nil)
	check("VH-04 IMMUNE_SECS 4 kept", string.find(pvpSrc, "IMMUNE_SECS = 4", 1, true) ~= nil)
end

-- ---------------------------------------------------------------------------
-- Source wiring: WaveRunner primes; Net calls onIncubateSuccess; shell not reopened
-- ---------------------------------------------------------------------------
do
	local wr = fs.readFile("src/Server/WaveRunner.lua")
	check("WR primes ValidationProgress", string.find(wr, "ValidationProgress.prime", 1, true) ~= nil)
	check("WR exposes validProgress", string.find(wr, "validProgress", 1, true) ~= nil)
	local net = fs.readFile("src/Server/Net.lua")
	check("Net onIncubateSuccess", string.find(net, "ValidationProgress.onIncubateSuccess", 1, true) ~= nil)
	-- shell registry still 6 ids
	eq(#validationLevels.REQUIRED_IDS, 6, "shell registry still 6")
	-- boost hook lives in WaveRunner request-ok branch; Net stays hook-free
	check("WR onBoostActivated", string.find(wr, "onBoostActivated", 1, true) ~= nil)
	check("no done_boost in Net", string.find(net, "done_boost", 1, true) == nil)
	check("WR onShieldWindowOpen", string.find(wr, "onShieldWindowOpen", 1, true) ~= nil)
	check("Net onCombineSuccess", string.find(net, "onCombineSuccess", 1, true) ~= nil)
	check("Net onTraitFuseSuccess", string.find(net, "onTraitFuseSuccess", 1, true) ~= nil)
end

-- Waves.lua freeze fingerprint (VH-04 evidence; full sha recorded in land notes)
do
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	check("VH-04 w1 literal", string.find(src, "hp_mult = 1.0", 1, true) ~= nil)
	check("VH-04 w5 literal", string.find(src, "hp_mult = 6.5", 1, true) ~= nil)
	local s = string.find(src, "index%s*=%s*1", 1)
	local e = string.find(src, "index%s*=%s*6", 1)
	check("VH-04 w1/w6 markers", s ~= nil and e ~= nil)
	-- byte length lock (shell tip SHA prefix 58c18e3a165f9be6 of full file)
	check("VH-04 Waves.lua byte length", #src == 2339)
end

if failed > 0 then
	print("valid_skin_01 FAIL count=" .. tostring(failed))
	error("valid_skin_01 failed: " .. tostring(failed))
end
print("valid_skin_01 ok")
