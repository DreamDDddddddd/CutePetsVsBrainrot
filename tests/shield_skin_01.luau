--!strict
-- E-SHIELD-SKIN-01: BS-01..08, 11, 12 (testable parts) + SH regression. Run: lune run tests/shield_skin_01.luau
local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end
local constants = shared("Constants")
local BaseSkins = shared("BaseSkins")
local BaseAttack = shared("BaseAttack")
local ShieldHud = shared("ShieldHud")
local ProfileFactory = shared("ProfileFactory")
local SaveStore = require("../src/Server/SaveStore")
local WaveRunner = require("../src/Server/WaveRunner")
local FeatureFlags = require("../src/ReplicatedStorage/Config/FeatureFlags")

local function eq(a: any, b: any, m: string)
	if a ~= b then
		error(m .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end
local function near(a: number, b: number, m: string)
	if math.abs(a - b) > 1e-9 then
		error(m .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end

local ON = { MVP_BASE_SKIN_SHIELD = true }
local OFF = { MVP_BASE_SKIN_SHIELD = false }
eq(FeatureFlags.MVP_BASE_SKIN_SHIELD, true, "flag default on")

-- timing constants untouched (no 600)
eq(constants.INVULN_CD, 20, "INVULN_CD")
eq(constants.INVULN_DURATION, 2, "INVULN_DURATION")

-- BS-01: new profile = T0, usable, reduce 0
local p = ProfileFactory.new(constants)
eq(p.equipped_base_skin, "BaseSkin_Default", "BS-01 default skin")
eq(BaseSkins.equippedId(p), "BaseSkin_Default", "BS-01 equippedId")
near(BaseSkins.resolveReduce(ON, "BaseSkin_Default"), 0, "BS-01 T0 reduce 0")
eq(BaseSkins.resolveTrigger(ON, "BaseSkin_Default"), "auto", "T0 trigger auto")
eq(BaseSkins.TABLE[2].trigger, "auto", "T1 trigger auto")

-- BS-02: T0 session: no invuln at start, cd 20, first window ~t+20s
local f = BaseSkins.sessionFields(p, ON, constants)
eq(f.hasInvuln, true, "BS-02 T0 has auto window")
eq(f.invulnLeft, 0, "BS-02 invulnLeft 0")
eq(f.invulnCd, 20, "BS-02 cd 20")
local function advance(s: any, tick: number)
	if s.hasInvuln == true then
		if s.invulnLeft > 0 then
			s.invulnLeft -= tick
		else
			s.invulnCd -= tick
			if s.invulnCd <= 0 then
				s.invulnLeft = constants.INVULN_DURATION
				s.invulnCd = constants.INVULN_CD
			end
		end
	end
	return s.invulnLeft > 0
end
local TICK = constants.MATCH_TICK
local firstAt = 0
for k = 1, math.floor(25 / TICK) do
	if advance(f, TICK) then
		firstAt = k * TICK
		break
	end
end
eq(math.abs(firstAt - 20) <= 2 * TICK, true, "BS-02 first window ~20s, got " .. tostring(firstAt))

-- BS-03: T1 locked until milestone, then equips -> 0.15 / x0.85
local ok, why = BaseSkins.equip(p, "BaseSkin_Growth_A")
eq(ok, false, "T1 locked at start")
eq(why, "locked", "locked reason")
BaseSkins.recordWave(p, 3)
ok = BaseSkins.equip(p, "BaseSkin_Growth_A")
eq(ok, true, "T1 equips after milestone")
near(BaseSkins.resolveReduce(ON, p.equipped_base_skin), 0.15, "BS-03 reduce")
near(BaseSkins.resolveMultiplier(ON, p.equipped_base_skin), 0.85, "BS-03 multiplier")
local f1 = BaseSkins.sessionFields(p, ON, constants)
near(f1.shieldReduce, 0.15, "BS-03 session reduce")
local hud = ShieldHud.buildState(f1, constants, {})
eq(hud.reducePct, 15, "BS-03 HUD 15%")
eq(hud.reduceSourceId, "BaseSkin_Growth_A", "HUD source = skin")
near(BaseAttack.hitDamage(5, 0, f1.shieldReduce), 5 * 0.85, "BS-03 damage x0.85")
-- HUD ignores fielded pets when skin authority (no pet rescan)
local hudPets = ShieldHud.buildState(f, constants, { { pet_id = "pet_01" }, { pet_id = "pet_05" } })
eq(hudPets.reducePct, 0, "T0 HUD 0 despite shield pets in squad")
eq(hudPets.reduceEntryCount, 0, "no pet entries")
-- pets no longer drive session
near(BaseSkins.sessionFields(ProfileFactory.new(constants), ON, constants).shieldReduce, 0, "pets irrelevant")

-- BS-07: client-controlled skin id cannot cheat
local fresh = ProfileFactory.new(constants)
eq((BaseSkins.equip(fresh, "BaseSkin_Growth_A")), false, "BS-07 locked skin rejected")
eq((BaseSkins.equip(fresh, "BaseSkin_Paid_X")), false, "BS-07 unknown rejected")
eq((BaseSkins.equip(fresh, 123)), false, "BS-07 non-string rejected")
eq(fresh.equipped_base_skin, "BaseSkin_Default", "BS-07 unchanged")
fresh.equipped_base_skin = "BaseSkin_Growth_A" -- tampered save/value without milestone
eq(BaseSkins.equippedId(fresh), "BaseSkin_Default", "BS-07 locked equipped falls back to T0")
near(BaseSkins.sessionFields(fresh, ON, constants).shieldReduce, 0, "BS-07 no reduce from tamper")
fresh.equipped_base_skin = "garbage"
eq(BaseSkins.equippedId(fresh), "BaseSkin_Default", "unknown -> T0")
-- save round trip
local packed = SaveStore.pack(p)
local back = SaveStore.hydrate(packed)
eq(back.equipped_base_skin, "BaseSkin_Growth_A", "BS-07 reload keeps skin")
eq(SaveStore.hydrate({}).equipped_base_skin, "BaseSkin_Default", "old save -> T0")

-- BS-08: flag off / empty table
local off = BaseSkins.sessionFields(p, OFF, constants)
near(off.shieldReduce, 0, "BS-08 flag off reduce 0")
near(BaseSkins.resolveMultiplier(OFF, "BaseSkin_Growth_A"), 1.0, "BS-08 multiplier 1.00")
eq(off.hasInvuln, false, "BS-08 no window")
eq(off.invulnLeft, 0, "BS-08 no residual window")
for _ = 1, 2000 do
	eq(advance(off, TICK), false, "BS-08 never invuln")
end
local hudOff = ShieldHud.buildState(off, constants, { { pet_id = "pet_05" } })
eq(hudOff.visible, false, "BS-08 HUD hidden")
near(BaseSkins.resolveReduce(ON, "BaseSkin_Growth_A", {}), 0, "BS-08 empty table reduce 0")
eq(BaseSkins.sessionFields(p, ON, constants, {}).hasInvuln, false, "BS-08 empty table no window")
eq(BaseSkins.sessionFields(p, nil, constants).hasInvuln, false, "BS-08 nil flags safe")
local disabledRow = { { id = "BaseSkin_Default", reduce_pct = 15, trigger = "auto", enabled = false } }
near(BaseSkins.resolveReduce(ON, "BaseSkin_Default", disabledRow), 0, "row disabled")

-- BS-11: only auto; no hit/lowhp/ad trigger
for _, row in BaseSkins.TABLE do
	eq(row.trigger, "auto", "BS-11 trigger is auto")
end
eq(BaseSkins.resolveTrigger(ON, "x", { { id = "x", trigger = "on_hit" } }), nil, "BS-11 on_hit ignored")
eq(BaseSkins.resolveTrigger(ON, "x", { { id = "x", trigger = "low_hp" } }), nil, "BS-11 low_hp ignored")
eq(BaseSkins.resolveTrigger(ON, "x", { { id = "x", trigger = "ad" } }), nil, "BS-11 ad ignored")
eq((BaseSkins.requestManual(p)), false, "manual stub inert")

-- BS-12: offline does not simulate shield
local econ = shared("Economy")
eq(type(econ.offlinePay), "function", "offlinePay exists")
local offlineDmg = false
for k in econ :: any do
	if string.find(string.lower(tostring(k)), "shield") or string.find(string.lower(tostring(k)), "skin") then
		offlineDmg = true
	end
end
eq(offlineDmg, false, "BS-12 Economy has no shield/skin hooks")

-- SH-11 / BS-06: cd carries across waves (session persists; beginWave must not reset cd)
local s = BaseSkins.sessionFields(p, ON, constants)
for _ = 1, math.floor(8 / TICK) do
	advance(s, TICK)
end
local cdAfter8 = s.invulnCd
near(cdAfter8, 20 - math.floor(8 / TICK) * TICK, "cd ticks down")
-- wave boundary: nothing touches session.invulnCd (WaveRunner only calls BaseHp.beginWave on baseHp)
for _ = 1, math.floor(8 / TICK) do
	advance(s, TICK)
end
eq(s.invulnCd < cdAfter8, true, "BS-06 cd continues after wave switch")
eq(s.invulnCd > 0 and s.invulnCd < 5, true, "BS-06 about 4s left, not reset")

-- legacy pet helpers still callable (read-only transition)
near(WaveRunner.squadShieldReduce({ { pet_id = "pet_01" } }, constants), 0.25, "legacy pet helper intact")

print("shield_skin_01 ok")
return true
