--!strict
-- E-SHIELD-SKIN-02: T2 + stack_rule=max + HUD fields (BS-04, BS-16). Run: lune run tests/shield_skin_02.luau
local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end
local constants = shared("Constants")
local BaseSkins = shared("BaseSkins")
local ShieldHud = shared("ShieldHud")
local ProfileFactory = shared("ProfileFactory")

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
local A, B = "BaseSkin_Growth_A", "BaseSkin_Growth_B"

eq(constants.INVULN_CD, 20, "INVULN_CD")
eq(constants.INVULN_DURATION, 2, "INVULN_DURATION")

-- table + unlock
local rowB = BaseSkins.get(B)
eq(rowB.tier, 2, "T2 tier")
eq(rowB.reduce_pct, 25, "T2 pct")
eq(rowB.trigger, "auto", "T2 trigger")
eq(rowB.unlock.value, 6, "T2 unlock")
assert(rowB.unlock.value > BaseSkins.get(A).unlock.value, "T2 unlock above T1")

-- BS-04: T2 -> 0.25 reduce -> 0.75 multiplier
near(BaseSkins.resolveReduce(ON, B), 0.25, "BS-04 reduce")
near(BaseSkins.resolveMultiplier(ON, B), 0.75, "BS-04 multiplier")
near(BaseSkins.resolveReduce(OFF, B), 0, "flag off")

-- locked until best_wave>=6
local p = ProfileFactory.new(constants)
p.best_wave = 5
local ok, why = BaseSkins.equip(p, B)
eq(ok, false, "T2 locked at 5")
eq(why, "locked", "T2 locked reason")
p.best_wave = 6
eq((BaseSkins.equip(p, B)), true, "T2 equip at 6")
eq(BaseSkins.equippedId(p), B, "equipped T2")

-- max, not add / multiply
local top = BaseSkins.resolveMaxReduce(ON, { A, B })
near(top, 0.25, "max(15,25)")
assert(math.abs(top - 0.40) > 1e-6, "not additive")
assert(math.abs((1 - top) - 0.85 * 0.75) > 1e-6, "not multiplicative")
near(BaseSkins.resolveMaxReduce(ON, { A, "BaseSkin_Default" }), 0.15, "max T1/T0")
near(BaseSkins.resolveMaxReduce(ON, {}), 0, "max empty")

-- session fields + HUD (T2 equipped, T1 unlocked -> covered)
local f = BaseSkins.sessionFields(p, ON, constants)
near(f.shieldReduce, 0.25, "session reduce")
eq(f.hasInvuln, true, "T2 auto window")
eq(f.invulnCd, 20, "cd")
local hud = ShieldHud.buildState(f, constants, {})
eq(hud.reducePct, 25, "hud pct")
eq(hud.reduceSourceId, B, "hud source id")
eq(hud.reduceEntryCount, 2, "hud entries")
eq(hud.invulnCdRemain, 20, "hud cd")
eq(hud.hasInvuln, true, "hud hasInvuln")
local states: { [string]: string } = {}
for _, e in hud.entries do
	if e.kind == "reduce" then
		states[e.skinId] = e.coverState
	end
end
eq(states[B], "active", "T2 active")
eq(states[A], "covered", "T1 covered")
eq(states["BaseSkin_Default"], nil, "T0 not listed")
local parts = ShieldHud.formatParts(hud)
eq(parts.reduce, "减伤 25%", "text reduce")
assert(string.find(parts.cover, "15%% 被覆盖") ~= nil, "cover text")
assert(string.find(parts.cover, "25%% 生效") ~= nil, "active text")

-- invuln active shows remaining
f.invulnLeft = 1.5
eq(ShieldHud.buildState(f, constants, {}).invulnRemain, 1.5, "invuln remain")
eq(ShieldHud.buildState(f, constants, {}).invulnActive, true, "invuln active")

-- T1 equipped while T2 unlocked: equipped is authority, T2 not applied nor listed
BaseSkins.equip(p, A)
local f1 = BaseSkins.sessionFields(p, ON, constants)
near(f1.shieldReduce, 0.15, "T1 equipped keeps 0.15")
local h1 = ShieldHud.buildState(f1, constants, {})
eq(h1.reduceEntryCount, 1, "T1 single entry")
eq(h1.reduceSourceId, A, "T1 source")

-- flag off -> fallback
local off = BaseSkins.sessionFields(p, OFF, constants)
near(off.shieldReduce, 0, "off reduce")
eq(off.hasInvuln, false, "off window")
eq(ShieldHud.buildState(off, constants, {}).visible, false, "off hud hidden")

print("shield_skin_02 PASS")
