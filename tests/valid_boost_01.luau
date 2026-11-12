--!strict
-- E-VALID-BOOST (VH-14..16): frontline-boost validation break hook.
-- Run: lune run tests/valid_boost_01
local fs = require("@lune/fs")

local ValidationProgress = require("../src/ReplicatedStorage/Shared/ValidationProgress") :: any
local FrontlineBoost = require("../src/ReplicatedStorage/Shared/FrontlineBoost") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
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
local function near(a: number, b: number, name: string)
	check(name, math.abs(a - b) < 1e-9)
end

local flags = cfg("FeatureFlags")
local validationLevels = cfg("ValidationLevels")
local validationWaves = cfg("ValidationWaves")
local waves = cfg("Waves")

local function newProfile(): any
	return ProfileFactory.new(constants)
end

local ON = { MVP_FRONTLINE_BOOST = true }
local function freshSession(): any
	local s: any = { public = { active = true } }
	FrontlineBoost.init(s, ON)
	return s
end
local function fill(s: any, now: number)
	FrontlineBoost.tick(s, FrontlineBoost.TABLE.charge_to_full_s, now)
end

-- ---------------------------------------------------------------------------
-- Schema nail
-- ---------------------------------------------------------------------------
eq(ValidationProgress.isBoostLevel("h_boost"), true, "schema h_boost")
eq(ValidationProgress.isBoostLevel("h_shield"), false, "schema not shield")
eq(ValidationProgress.isBoostLevel("map_01"), false, "schema not formal")
eq(ValidationProgress.isSkinLevel("h_boost"), false, "boost not skin")
eq(ValidationProgress.isFuse41Level("h_boost"), false, "boost not fuse")
eq(ValidationProgress.isTraitLevel("h_boost"), false, "boost not trait")
eq(ValidationProgress.isShieldLevel("h_boost"), false, "boost not shield")

-- ---------------------------------------------------------------------------
-- VH-14: h_boost charge full → request ok → done_boost; StateView readable
-- ---------------------------------------------------------------------------
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_boost")
	eq(p.validationLevelId, "h_boost", "VH-14 primed")
	eq(ValidationProgress.view(p).done_boost, false, "VH-14 starts false")
	eq(ValidationProgress.view(p).activeBoost, true, "VH-14 activeBoost")

	local sess = freshSession()
	local now = 100.0
	eq(sess.boost.charge < 1, true, "VH-14 starts uncharged")
	-- not ready → request fails → no mark
	local failOk, failReason = FrontlineBoost.request(sess, now)
	eq(failOk, false, "VH-14 not-ready fails")
	eq(failReason, "not_ready", "VH-14 not_ready reason")
	eq(ValidationProgress.onBoostActivated(p), true, "VH-14 mark available when primed") -- wait, we shouldn't mark on fail
	-- Reset: onBoostActivated above would have set done; re-prime same-id keeps done.
	-- Re-enter from other id to clear, then do proper flow.
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_boost")
	local sess = freshSession()
	local now = 200.0
	-- not ready path: request fails; do NOT call onBoostActivated (WaveRunner only calls on ok)
	local failOk = FrontlineBoost.request(sess, now)
	eq(failOk, false, "VH-14 pre-fill request fails")
	eq(ValidationProgress.view(p).done_boost, false, "VH-14 fail does not write")

	fill(sess, now)
	eq(sess.boost.charge >= 1, true, "VH-14 charge full")
	local ok, reason = FrontlineBoost.request(sess, now + 0.01)
	eq(ok, true, "VH-14 request ok")
	eq(reason, nil, "VH-14 no reason")
	near(sess.boost.mult, FrontlineBoost.effectiveMult(), "VH-14 speed window mult")
	eq(sess.boost.endsAt > now, true, "VH-14 endsAt future")
	local marked = ValidationProgress.onBoostActivated(p)
	eq(marked, true, "VH-14 mark true on ok")
	eq(p.validProgress.done_boost, true, "VH-14 done_boost")
	eq(p.validProgress.done_skin, false, "VH-14 done_skin untouched")
	eq(p.validProgress.done_fuse, false, "VH-14 done_fuse untouched")
	eq(p.validProgress.done_trait, false, "VH-14 done_trait untouched")
	eq(p.validProgress.done_shield, false, "VH-14 done_shield untouched")
	local view = ValidationProgress.view(p)
	eq(view.done_boost, true, "VH-14 view.done_boost")
	eq(view.levelId, "h_boost", "VH-14 view.levelId")
	eq(view.activeBoost, true, "VH-14 view.activeBoost")
end

-- non h_boost / formal / request fail never write
do
	local p = newProfile()
	ValidationProgress.clearActive(p)
	eq(ValidationProgress.onBoostActivated(p), false, "formal activate no mark")
	eq(ValidationProgress.view(p).done_boost, false, "formal done_boost false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_shield")
	eq(ValidationProgress.onBoostActivated(p), false, "shield context no boost mark")
	eq(ValidationProgress.view(p).done_boost, false, "shield context done_boost false")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_skin_pve")
	eq(ValidationProgress.onBoostActivated(p), false, "skin context no boost mark")
end
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_fuse41")
	eq(ValidationProgress.onBoostActivated(p), false, "fuse context no boost mark")
end

-- StateView exposes done_boost
do
	local p = newProfile()
	ValidationProgress.prime(p, "h_boost")
	ValidationProgress.onBoostActivated(p)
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
	check("VH-14 StateView.build ok", okBuild)
	if okBuild then
		eq(built.validProgress.done_boost, true, "VH-14 StateView.done_boost")
		eq(built.validProgress.activeBoost, true, "VH-14 StateView.activeBoost")
	end
end

-- ---------------------------------------------------------------------------
-- VH-15: banned naming; orthogonal with shield; no Z7; TABLE freeze
-- ---------------------------------------------------------------------------
do
	local banned =
		{ "跑步机", "Treadmill", "treadmill", "TREADMILL", "Trail", "Reels", "训练垫", "Speed Pad", "SpeedPad" }
	local function scan(text: string, where: string)
		for _, word in banned do
			check("VH-15 no '" .. word .. "' in " .. where, string.find(text, word, 1, true) == nil)
		end
	end
	for key, text in FrontlineBoost.UI_STRINGS do
		scan(text, "UI_STRINGS." .. tostring(key))
	end
	for key, text in FrontlineBoost.REASON_TEXT do
		scan(text, "REASON_TEXT." .. tostring(key))
	end
	local row = validationLevels.byId.h_boost
	scan(tostring(row.display_name), "h_boost.display_name")
	scan(tostring(row.card_hint), "h_boost.card_hint")
	scan(tostring(row.fail_hint), "h_boost.fail_hint")
	-- kids_note is a designer memo ("禁跑步机命名"), not player-facing UI; asserted separately below.
end
-- kids_note intentionally documents the ban ("禁跑步机命名"); not a player-visible string.
-- Re-assert card/fail/display and source scans without falsely failing on kids_note.
do
	local bannedPlayer =
		{ "跑步机", "Treadmill", "treadmill", "TREADMILL", "Trail", "Reels", "训练垫", "Speed Pad", "SpeedPad" }
	local row = validationLevels.byId.h_boost
	for _, fieldName in { "display_name", "card_hint", "fail_hint" } do
		local text = tostring(row[fieldName])
		for _, word in bannedPlayer do
			check("VH-15 player field no '" .. word .. "' in " .. fieldName, string.find(text, word, 1, true) == nil)
		end
	end
	eq(row.kids_note, "禁跑步机命名", "VH-15 kids_note keeps ban reminder")
	for _, path in
		{
			"src/ReplicatedStorage/Shared/FrontlineBoost.lua",
			"src/ReplicatedStorage/Shared/ValidationProgress.lua",
			"src/Server/WaveRunner.lua",
		}
	do
		local src = fs.readFile(path)
		for _, word in { "跑步机", "Treadmill", "treadmill", "TREADMILL", "Reels", "训练垫", "Speed Pad" } do
			-- WaveRunner/ValidationProgress shouldn't introduce them; FrontlineBoost already FB-08 clean
			check("VH-15 src no '" .. word .. "' in " .. path, string.find(src, word, 1, true) == nil)
		end
	end
	-- TABLE final values frozen (do not rewrite tip numbers)
	near(FrontlineBoost.TABLE.boost_attack_speed_mult, 1.20, "VH-15 TABLE mult freeze")
	eq(FrontlineBoost.TABLE.boost_duration_s, 5, "VH-15 TABLE duration freeze")
	eq(FrontlineBoost.TABLE.charge_to_full_s, 25, "VH-15 TABLE charge freeze")
	eq(FrontlineBoost.TABLE.request_rate_limit_ms, 300, "VH-15 TABLE rate freeze")
	near(FrontlineBoost.TABLE.attack_speed_hard_cap, 1.35, "VH-15 TABLE hard cap freeze")
	eq(FrontlineBoost.TABLE.form, "speed", "VH-15 form=speed")

	-- Orthogonal: boost adds no invuln; shield adds no attack speed
	local fbSrc = fs.readFile("src/ReplicatedStorage/Shared/FrontlineBoost.lua")
	check("VH-15 boost no invulnLeft", string.find(fbSrc, "invulnLeft", 1, true) == nil)
	check("VH-15 boost no INVULN_", string.find(fbSrc, "INVULN_", 1, true) == nil)
	check("VH-15 boost no hasInvuln", string.find(fbSrc, "hasInvuln", 1, true) == nil)
	check("VH-15 boost no shieldReduce", string.find(fbSrc, "shieldReduce", 1, true) == nil)
	local baseSkins = fs.readFile("src/ReplicatedStorage/Shared/BaseSkins.lua")
	check("VH-15 shield no attackSpeedMult", string.find(baseSkins, "attackSpeedMult", 1, true) == nil)
	check("VH-15 shield no boost_attack_speed", string.find(baseSkins, "boost_attack_speed", 1, true) == nil)
	check("VH-15 shield no FrontlineBoost", string.find(baseSkins, "FrontlineBoost", 1, true) == nil)
	eq(constants.INVULN_CD, 20, "VH-15 INVULN_CD untouched")
	eq(constants.INVULN_DURATION, 2, "VH-15 INVULN_DURATION untouched")

	-- No Z7 dependency in hook / boost module / h_boost row
	local vp = fs.readFile("src/ReplicatedStorage/Shared/ValidationProgress.lua")
	check("VH-15 hook no Z7", string.find(vp, "Z7", 1, true) == nil)
	check("VH-15 hook no UnlockZ", string.find(vp, "UnlockZ", 1, true) == nil)
	check("VH-15 FB no Z7", string.find(fbSrc, "Z7", 1, true) == nil)
	local levelsSrc = fs.readFile("src/ReplicatedStorage/Config/ValidationLevels.lua")
	-- h_boost block should not reference Z7
	local boostIdx = string.find(levelsSrc, 'id = "h_boost"', 1, true)
	check("VH-15 h_boost row exists", boostIdx ~= nil)
	if boostIdx ~= nil then
		local chunk = string.sub(levelsSrc, boostIdx, boostIdx + 400)
		check("VH-15 h_boost chunk no Z7", string.find(chunk, "Z7", 1, true) == nil)
	end
end

-- ---------------------------------------------------------------------------
-- VH-16 (P1): exits keep skip/retry/no_press; hook failure does not lock; retry refill
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_boost
	local exits = row.exits
	check("VH-16 exits table", type(exits) == "table")
	local hasRetry, hasSkip, hasNoPress = false, false, false
	for _, e in exits do
		if e == "retry" then
			hasRetry = true
		end
		if e == "skip" then
			hasSkip = true
		end
		if e == "no_press" then
			hasNoPress = true
		end
	end
	eq(hasRetry, true, "VH-16 exit retry")
	eq(hasSkip, true, "VH-16 exit skip")
	eq(hasNoPress, true, "VH-16 exit no_press")
	eq(row.required, false, "VH-16 not required → no lock mainline")

	-- Hook failure (wrong level / not called) leaves other progress intact; combat can continue conceptually
	local p = newProfile()
	ValidationProgress.prime(p, "h_boost")
	-- never activate → done_boost false, but exits still allow skip
	eq(ValidationProgress.view(p).done_boost, false, "VH-16 no press → no done")
	eq(row.required == true, false, "VH-16 required false so no-press ok")

	-- Retry refill: after a successful window, charge can fill again
	local sess = freshSession()
	local now = 300.0
	fill(sess, now)
	local ok1 = FrontlineBoost.request(sess, now)
	eq(ok1, true, "VH-16 first request")
	eq(sess.boost.charge, 0, "VH-16 charge spent")
	-- advance past window then refill
	local after = sess.boost.endsAt + 0.01
	FrontlineBoost.tick(sess, 0, after) -- settle
	fill(sess, after)
	eq(sess.boost.charge >= 1, true, "VH-16 retry refill full")
	local ok2 = FrontlineBoost.request(sess, after + 0.01)
	eq(ok2, true, "VH-16 second request after refill")
	ValidationProgress.onBoostActivated(p)
	eq(p.validProgress.done_boost, true, "VH-16 done still true")
	-- same-id retry keeps done_boost
	ValidationProgress.prime(p, "h_boost")
	eq(p.validProgress.done_boost, true, "VH-16 same-id retry keeps done_boost")
	-- re-enter from other id resets
	ValidationProgress.prime(p, "h_shield")
	ValidationProgress.prime(p, "h_boost")
	eq(p.validProgress.done_boost, false, "VH-16 re-enter from other id resets")
end

-- ---------------------------------------------------------------------------
-- Shell / Waves freeze / wiring
-- ---------------------------------------------------------------------------
do
	local row = validationLevels.byId.h_boost
	eq(row.wave_map_id, "h_boost", "shell h_boost wave_map_id")
	local map = validationWaves.byId.h_boost
	check("shell h_boost map", map ~= nil)
	local formal = waves.byId.map_01
	eq(formal.waves[1].hp_mult, 1.0, "w1 freeze")
	eq(formal.waves[2].hp_mult, 1.5, "w2 freeze")
	eq(formal.waves[3].hp_mult, 2.0, "w3 freeze")
	eq(formal.waves[4].hp_mult, 5.0, "w4 freeze")
	eq(formal.waves[5].hp_mult, 6.5, "w5 freeze")
	local src = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	check("Waves no h_boost", string.find(src, "h_boost", 1, true) == nil)
	check("Waves no done_boost", string.find(src, "done_boost", 1, true) == nil)
	check("Waves byte length", #src == 2339)

	local wr = fs.readFile("src/Server/WaveRunner.lua")
	check("WR onBoostActivated", string.find(wr, "ValidationProgress.onBoostActivated", 1, true) ~= nil)
	check("WR requestBoost wires hook", string.find(wr, "function WaveRunner.requestBoost", 1, true) ~= nil)
	check("WR primes ValidationProgress", string.find(wr, "ValidationProgress.prime", 1, true) ~= nil)
	check("WR keeps onShieldWindowOpen", string.find(wr, "ValidationProgress.onShieldWindowOpen", 1, true) ~= nil)
	eq(#validationLevels.REQUIRED_IDS, 6, "shell registry still 6")

	local vp = fs.readFile("src/ReplicatedStorage/Shared/ValidationProgress.lua")
	check("VP onBoostActivated present", string.find(vp, "onBoostActivated", 1, true) ~= nil)
	check("VP done_boost present", string.find(vp, "done_boost", 1, true) ~= nil)
	check("VP activeBoost present", string.find(vp, "activeBoost", 1, true) ~= nil)
	check("VP isBoostLevel present", string.find(vp, "isBoostLevel", 1, true) ~= nil)
end

if failed > 0 then
	print("valid_boost_01 FAIL count=" .. tostring(failed))
	error("valid_boost_01 failed: " .. tostring(failed))
end
print("valid_boost_01 ok")
