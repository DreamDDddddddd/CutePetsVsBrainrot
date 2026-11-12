--!strict
-- E-VALID-SHIELD (VH-11..13): shield validation break hook.
-- Run: lune run tests/valid_shield_01
local fs = require("@lune/fs")

local ValidationProgress = require("../src/ReplicatedStorage/Shared/ValidationProgress") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local BaseSkins = require("../src/ReplicatedStorage/Shared/BaseSkins") :: any
local ShieldHud = require("../src/ReplicatedStorage/Shared/ShieldHud") :: any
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

local flags = cfg("FeatureFlags")
local validationLevels = cfg("ValidationLevels")
local validationWaves = cfg("ValidationWaves")
local waves = cfg("Waves")

local function newProfile(): any
	return ProfileFactory.new(constants)
end

-- ---------------------------------------------------------------------------
-- Schema nail
-- ---------------------------------------------------------------------------
eq(ValidationProgress.isShieldLevel("h_shield"), true, "schema h_shield")
eq(ValidationProgress.isShieldLevel("h_boost"), false, "schema not boost")
eq(ValidationProgress.isShieldLevel("map_01"), false, "schema not formal")
eq(ValidationProgress.isSkinLevel("h_shield"), false, "shield not skin")
eq(ValidationProgress.isFuse41Level("h_shield"), false, "shield not fuse")
eq(ValidationProgress.isTraitLevel("h_shield"), false, "shield not trait")

-- ---------------------------------------------------------------------------
-- VH-11: h_shield ≥1 invuln open → done_shield; auto period follows INVULN
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	eq(p.validationLevelId, "h_shield", "VH-11 primed")
	eq(ValidationProgress.view(p).done_shield, false, "VH-11 starts false")
	eq(ValidationProgress.view(p).activeShield, true, "VH-11 activeShield")

	-- T0 session fields: auto window, cd from Constants
	local sess = BaseSkins.sessionFields(p, flags, constants)
	eq(sess.hasInvuln, true, "VH-11 T0 hasInvuln")
	eq(sess.invulnLeft, 0, "VH-11 starts invulnLeft 0")
	eq(sess.invulnCd, constants.INVULN_CD, "VH-11 cd = INVULN_CD")
	eq(sess.baseSkinId, BaseSkins.DEFAULT_ID, "VH-11 DEFAULT_ID")

	-- Simulate WaveRunner auto open after CD (same arithmetic as combat tick path)
	local tick = constants.MATCH_TICK
	local opened = false
	local firstAt = 0
	for k = 1, math.floor(25 / tick) do
		if sess.hasInvuln == true then
			if type(sess.invulnLeft) == "number" and sess.invulnLeft > 0 then
				sess.invulnLeft -= tick
			else
				sess.invulnCd = (if type(sess.invulnCd) == "number" then sess.invulnCd else constants.INVULN_CD) - tick
				if sess.invulnCd <= 0 then
					sess.invulnLeft = constants.INVULN_DURATION
					sess.invulnCd = constants.INVULN_CD
					opened = true
					firstAt = k * tick
					local marked = ValidationProgress.onShieldWindowOpen(p)
					eq(marked, true, "VH-11 mark true on open")
					break
				end
			end
		end
	end
	eq(opened, true, "VH-11 auto open happened")
	eq(math.abs(firstAt - 20) <= 2 * tick, true, "VH-11 first open ~20s got " .. tostring(firstAt))
	eq(sess.invulnLeft, constants.INVULN_DURATION, "VH-11 invulnLeft = DURATION after open")
	eq(p.validProgress.done_shield, true, "VH-11 done_shield")
	eq(p.validProgress.done_skin, false, "VH-11 done_skin untouched")
	eq(p.validProgress.done_fuse, false, "VH-11 done_fuse untouched")
	eq(p.validProgress.done_trait, false, "VH-11 done_trait untouched")
	local view = ValidationProgress.view(p)
	eq(view.done_shield, true, "VH-11 view.done_shield")
	eq(view.levelId, "h_shield", "VH-11 view.levelId")
end

-- non h_shield / formal / fail-to-open never write
do
	local p = newProfile()
	ValidationProgress.clearActive(p)
	eq(ValidationProgress.onShieldWindowOpen(p), false, "formal open no mark")
	eq(ValidationProgress.view(p).done_shield, false, "formal done_shield false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	eq(ValidationProgress.onShieldWindowOpen(p), false, "skin context no shield mark")
	eq(ValidationProgress.view(p).done_shield, false, "skin context done_shield false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	eq(ValidationProgress.onShieldWindowOpen(p), false, "fuse context no shield mark")
end
do
	-- CD not elapsed → no open call (Net/WaveRunner only call on open)
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	local sess = BaseSkins.sessionFields(p, flags, constants)
	eq(sess.invulnLeft > 0, false, "VH-11 pre-open no window")
	eq(ValidationProgress.view(p).done_shield, false, "VH-11 no open → no write")
end

-- StateView exposes done_shield
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	ValidationProgress.onShieldWindowOpen(p)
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
		validationWaves = validationWaves,
		combine = cfg("PetCombine"),
	}
	local okBuild, built = pcall(function()
		return StateView.build(p, bundle, nil, false, { now = 1000 })
	end)
	check("VH-11 StateView.build ok", okBuild)
	if okBuild then
		eq(built.validProgress.done_shield, true, "VH-11 StateView.done_shield")
		eq(built.validProgress.activeShield, true, "VH-11 StateView.activeShield")
	end
end

-- ---------------------------------------------------------------------------
-- VH-12: T0/DEFAULT_ID passable; INVULN_CD=20 / DURATION=2 byte-locked; no paid skin gate
-- ---------------------------------------------------------------------------
do
	eq(BaseSkins.DEFAULT_ID, "BaseSkin_Default", "VH-12 DEFAULT_ID")
	eq(constants.INVULN_CD, 20, "VH-12 INVULN_CD=20")
	eq(constants.INVULN_DURATION, 2, "VH-12 INVULN_DURATION=2")
	local constSrc = fs.readFile("src/ReplicatedStorage/Shared/Constants.lua")
	check("VH-12 INVULN_CD literal", string.find(constSrc, "INVULN_CD = 20", 1, true) ~= nil)
	check("VH-12 INVULN_DURATION literal", string.find(constSrc, "INVULN_DURATION = 2", 1, true) ~= nil)
	-- no 600 / other timing rewrite
	check("VH-12 no INVULN_CD=600", string.find(constSrc, "INVULN_CD = 600", 1, true) == nil)

	local p = newProfile()
	eq(p.equipped_base_skin, BaseSkins.DEFAULT_ID, "VH-12 profile T0")
	ValidationProgress.prime(p, "h_shield")
	local sess = BaseSkins.sessionFields(p, flags, constants)
	eq(sess.baseSkinId, BaseSkins.DEFAULT_ID, "VH-12 session T0")
	eq(sess.hasInvuln, true, "VH-12 T0 auto window")
	eq(ValidationProgress.onShieldWindowOpen(p), true, "VH-12 T0 can complete")
	eq(p.validProgress.done_shield, true, "VH-12 done_shield on T0")

	-- hook source must not gate on paid / growth / tier
	local vp = fs.readFile("src/ReplicatedStorage/Shared/ValidationProgress.lua")
	check("VH-12 hook no Growth_A", string.find(vp, "Growth_A", 1, true) == nil)
	check("VH-12 hook no Paid", string.find(vp, "Paid", 1, true) == nil)
	check("VH-12 hook no reduce_pct", string.find(vp, "reduce_pct", 1, true) == nil)
	check("VH-12 hook no equipped_base_skin", string.find(vp, "equipped_base_skin", 1, true) == nil)
	check("VH-12 onShieldWindowOpen present", string.find(vp, "onShieldWindowOpen", 1, true) ~= nil)
end

-- ---------------------------------------------------------------------------
-- VH-13 (P1 gray-box): window fields readable (invulnLeft / ShieldHud / StateView)
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	local sess = BaseSkins.sessionFields(p, flags, constants)
	-- force open like WaveRunner
	sess.invulnLeft = constants.INVULN_DURATION
	sess.invulnCd = constants.INVULN_CD
	ValidationProgress.onShieldWindowOpen(p)
	eq(type(sess.invulnLeft) == "number" and sess.invulnLeft > 0, true, "VH-13 invulnLeft readable")
	local hud = ShieldHud.buildState(sess, constants, {})
	check("VH-13 ShieldHud builds", type(hud) == "table")
	-- public-shaped bundle for gray-box
	local public = {
		invulnLeft = sess.invulnLeft,
		invulnCd = sess.invulnCd,
		hasInvuln = sess.hasInvuln,
		baseSkinId = sess.baseSkinId,
		shield = hud,
		validProgress = ValidationProgress.view(p),
	}
	eq(public.validProgress.done_shield, true, "VH-13 public.validProgress.done_shield")
	eq(public.invulnLeft, 2, "VH-13 public.invulnLeft=2")
	eq(public.baseSkinId, BaseSkins.DEFAULT_ID, "VH-13 public baseSkinId T0")
end

-- ---------------------------------------------------------------------------
-- Shell / Waves freeze / wiring / no boost
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_shield
	eq(row.wave_map_id, "h_shield", "shell h_shield wave_map_id")
	local map = validationWaves.byId.h_shield
	check("shell h_shield map", map ~= nil)
	local formal = waves.byId.map_01
	eq(formal.waves[1].hp_mult, 1.0, "w1 freeze")
	eq(formal.waves[2].hp_mult, 1.5, "w2 freeze")
	eq(formal.waves[3].hp_mult, 2.0, "w3 freeze")
	eq(formal.waves[4].hp_mult, 5.0, "w4 freeze")
	eq(formal.waves[5].hp_mult, 6.5, "w5 freeze")
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	check("Waves no h_shield", string.find(src, "h_shield", 1, true) == nil)
	check("Waves no done_shield", string.find(src, "done_shield", 1, true) == nil)
	check("Waves byte length", #src == 2339)

	local wr = fs.readFile("src/Server/WaveRunner.lua")
	check("WR onShieldWindowOpen", string.find(wr, "ValidationProgress.onShieldWindowOpen", 1, true) ~= nil)
	check(
		"WR open near shieldWindow open",
		string.find(wr, 'shieldWindow(folder, origin + Vector3.new(0, 0, BASE_LINE_Z), "open", session)', 1, true)
			~= nil
	)
	check("WR primes ValidationProgress", string.find(wr, "ValidationProgress.prime", 1, true) ~= nil)
	-- E-VALID-BOOST: hook lives in WaveRunner request-ok branch, not Net.
	check("WR onBoostActivated", string.find(wr, "onBoostActivated", 1, true) ~= nil)
	local net = fs.readFile("src/Server/Net.lua")
	check("no done_boost in Net", string.find(net, "done_boost", 1, true) == nil)
	eq(#validationLevels.REQUIRED_IDS, 6, "shell registry still 6")

	-- CD/DURATION not rewritten in WaveRunner
	check("WR uses constants.INVULN_DURATION", string.find(wr, "constants.INVULN_DURATION", 1, true) ~= nil)
	check("WR uses constants.INVULN_CD", string.find(wr, "constants.INVULN_CD", 1, true) ~= nil)
	check("WR no hardcode duration=2 assign rewrite", string.find(wr, "invulnLeft = 2", 1, true) == nil)
end

-- same-id retry keeps done_shield; switch id resets
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	ValidationProgress.onShieldWindowOpen(p)
	eq(p.validProgress.done_shield, true, "retry seed true")
	ValidationProgress.prime(p, "h_shield")
	eq(p.validProgress.done_shield, true, "same-id retry keeps done_shield")
	ValidationProgress.prime(p, "h_boost")
	eq(p.validationLevelId, "h_boost", "switch to boost context")
	-- boost has no hook yet; done_shield not auto-cleared on unrelated id (ensure keeps true)
	-- switching to a different shield id would reset; only one shield id exists.
	ValidationProgress.prime(p, "h_shield")
	eq(p.validProgress.done_shield, false, "re-enter h_shield from other id resets")
end

if failed > 0 then
	print("valid_shield_01 FAIL count=" .. tostring(failed))
	error("valid_shield_01 failed: " .. tostring(failed))
end
print("valid_shield_01 ok")
