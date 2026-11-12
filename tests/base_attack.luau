--!strict
-- E-ATK-01 / E-ATK-02. Pure step, no Roblox.
-- This branch has no tests/wave_v2_accept.luau (that sim lives on the tip).
-- The old leak bands are printed below and do not fail.

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local constants = shared("Constants")
local BaseAttack = shared("BaseAttack")

local function fail(message: string)
	error(message, 2)
end

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		fail(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function lane(lineZ: number, approach: number): any
	return {
		interval = constants.ENEMY_ATK_INTERVAL,
		lineZ = lineZ,
		approach = approach,
		thorns = 0,
		holding = 0,
		nextSlot = 0,
		waiters = 0,
	}
end

local function body(z: number, speed: number, damage: number): any
	local part = {
		destroyed = false,
		Destroy = function(self: any)
			self.destroyed = true
		end,
	}
	return {
		alive = true,
		z = z,
		x = 0,
		speed = speed,
		damage = damage,
		slowMul = 1,
		part = part,
	}
end

eq(
	constants.ENEMY_ATK_INTERVAL >= 1 and constants.ENEMY_ATK_INTERVAL <= 1.5,
	true,
	"ENEMY_ATK_INTERVAL is inside 1.0–1.5s"
)
eq(constants.ENEMY_ATK_INTERVAL, 1.2, "ENEMY_ATK_INTERVAL placeholder")
eq(BaseAttack.HOLDER_CAP, 12, "soft holder cap")
eq(BaseAttack.hitDamage(5, 0), 5, "atk with no thorns")
eq(BaseAttack.hitDamage(5, 3), 2, "thorns subtract")
eq(BaseAttack.hitDamage(5, 100), 1, "thorns cannot reduce a swing below 1")

-- This lane: walk toward -46. Contact clamps, stays alive, deals nothing yet.
local enemy = body(-40, 80, 5)
local here = lane(-46, -1)
local contact = BaseAttack.step(enemy, constants.MATCH_TICK, here)
eq(contact, 0, "arrival is not a one-shot leak")
eq(enemy.alive, true, "alive after the line")
eq(enemy.holding, true, "holding after the line")
eq(enemy.z, -46, "z clamped to this lane's line")
eq(enemy.part.destroyed, false, "part is not destroyed")
eq(enemy.z >= -46, true, "does not pass the line")

local interval = constants.ENEMY_ATK_INTERVAL
local first = 0
local elapsed = 0
local guard = 0
while first == 0 and guard < 40 do
	first = BaseAttack.step(enemy, constants.MATCH_TICK, here)
	elapsed += constants.MATCH_TICK
	guard += 1
end
local cadence = elapsed / interval
if cadence < 0.85 or cadence > 1.15 then
	fail("first swing at " .. tostring(elapsed) .. "s, interval " .. tostring(interval))
end
eq(first, 5, "first swing is ATK")
eq(enemy.alive, true, "still alive after the swing")
eq(enemy.z, -46, "still on the line")
eq(enemy.part.destroyed, false, "swing does not destroy")

-- Fresh holder, 10s of ticks. Drop ≈ ATK × hits, ±15%.
local windowEnemy = body(-46, 0, 5)
windowEnemy.holding = true
windowEnemy.atkCd = interval
local windowLane = lane(-46, -1)
local window = 10
local ticks = math.floor(window / constants.MATCH_TICK + 1e-6)
local dealt = 0
for _ = 1, ticks do
	dealt += BaseAttack.step(windowEnemy, constants.MATCH_TICK, windowLane)
end
local expectHits = math.floor(window / interval)
local expect = expectHits * 5
if dealt < expect * 0.85 or dealt > expect * 1.15 then
	fail("10s damage " .. tostring(dealt) .. " outside ±15% of " .. tostring(expect))
end
eq(windowEnemy.alive, true, "alive through the window")
eq(windowEnemy.part.destroyed, false, "window does not destroy")
eq(windowEnemy.z, -46, "window stays on the line")

-- Thorns use the same swing, not a separate leak number.
local thorny = body(-46, 0, 5)
thorny.holding = true
thorny.atkCd = interval
local thornLane = lane(-46, -1)
thornLane.thorns = 3
eq(BaseAttack.step(thorny, interval, thornLane), 2, "interval swing minus thorns")
thorny.atkCd = interval
thornLane.thorns = 100
eq(BaseAttack.step(thorny, interval, thornLane), 1, "interval swing floors at 1")

-- Tip edir: +Z toward 46. Same helper, opposite approach. Do not flip this lane.
local tip = body(40, 80, 4)
local tipLane = lane(46, 1)
eq(BaseAttack.step(tip, constants.MATCH_TICK, tipLane), 0, "tip arrival deals nothing")
eq(tip.alive, true, "tip enemy stays alive")
eq(tip.holding, true, "tip enemy holds")
eq(tip.z, 46, "tip z clamped to 46")
eq(tip.z <= 46, true, "tip enemy does not pass 46")
local rushed = BaseAttack.step(tip, 5, tipLane)
eq(tip.z, 46, "later ticks stay on 46")
eq(tip.alive, true, "later ticks stay alive")
eq(tip.part.destroyed, false, "tip part stays")
if rushed <= 0 then
	fail("a long step on a holder should swing")
end

-- Soft cap. Extras wait short of the line. The list does not grow.
local pack = {}
local packLane = lane(-46, -1)
for index = 1, 13 do
	pack[index] = body(-20, 200, 3)
	pack[index].x = (index % 3) * 5
end
for _, member in pack do
	BaseAttack.step(member, constants.MATCH_TICK, packLane)
	eq(member.alive, true, "cap does not kill")
	eq(member.part.destroyed, false, "cap does not destroy")
	eq(member.z >= -46, true, "cap does not cross the line")
end
eq(#pack, 13, "no extra instances")
local holders = 0
local waiting = 0
for _, member in pack do
	if member.holding then
		holders += 1
	elseif member.waiting then
		waiting += 1
		eq(member.z, -46 + BaseAttack.QUEUE_GAP, "waiter parks before the line")
	end
end
eq(holders, 12, "twelve hold")
eq(waiting, 1, "the 13th waits")
eq(pack[1].x ~= pack[2].x, true, "holders stagger in x")
local spread = math.abs(pack[1].x - pack[1].homeX)
eq(spread < 8, true, "stagger stays on the lane")

-- A holder outside the 8–14 circle is still selectable. A walker is not.
local far = 28 * 28
eq(BaseAttack.selectable(pack[1], far, 14), true, "holder enters the strike list")
local walker = body(10, 7, 3)
eq(BaseAttack.selectable(walker, far, 14), false, "walker outside the circle is not selectable")
eq(BaseAttack.selectable(walker, 16, 8), true, "walker inside the circle is selectable")

-- A dead holder does not keep swinging. A waiter takes the freed slot.
local function recount(list: { any }, row: any)
	row.holding = 0
	row.waiters = 0
	row.nextSlot = 0
	for _, member in list do
		if type(member.holdSlot) == "number" and member.holdSlot + 1 > row.nextSlot then
			row.nextSlot = member.holdSlot + 1
		end
		if member.alive and member.holding then
			row.holding += 1
		end
	end
end
pack[1].alive = false
eq(BaseAttack.step(pack[1], constants.MATCH_TICK, packLane), 0, "dead holder does not swing")
recount(pack, packLane)
BaseAttack.step(pack[13], constants.MATCH_TICK, packLane)
eq(pack[13].holding, true, "waiter takes the freed slot")
eq(pack[13].alive, true, "promoted waiter stays alive")
eq(pack[13].z, -46, "promoted waiter stands on the line")
eq(pack[13].part.destroyed, false, "promotion does not destroy")

-- Wave clear is still "nothing alive". A holder blocks it until killEnemy.
local alive = 0
for _, member in pack do
	if member.alive then
		alive += 1
	end
end
eq(alive > 0, true, "holders block the wave clear")
for _, member in pack do
	member.alive = false
end
alive = 0
for _, member in pack do
	if member.alive then
		alive += 1
	end
end
eq(alive, 0, "killing them is what clears the wave")

-- E-BASE-04: shield reduce + invuln window
eq(BaseAttack.hitDamage(5, 0, 0.15), 5 * 0.85, "basic shield reduces")
eq(BaseAttack.hitDamage(5, 0, 0.25), 5 * 0.75, "advanced shield reduces")
eq(BaseAttack.hitDamage(5, 3, 0.15), 2 * 0.85, "thorns then shield")
eq(BaseAttack.hitDamage(5, 0, 0.15, true), 0, "invuln zeroes hitDamage")
local shielded = body(-46, 0, 5)
shielded.holding = true
shielded.atkCd = interval
local shieldLane = lane(-46, -1)
shieldLane.reduce = 0.15
eq(BaseAttack.step(shielded, interval, shieldLane), 5 * 0.85, "interval swing with shield")
local invulnEnemy = body(-46, 0, 5)
invulnEnemy.holding = true
invulnEnemy.atkCd = interval
local invulnLane = lane(-46, -1)
invulnLane.invuln = true
eq(BaseAttack.step(invulnEnemy, interval, invulnLane), 0, "invuln window dealt=0")
eq(constants.SHIELD_REDUCE_BASIC, 0.15, "SHIELD_REDUCE_BASIC")
eq(constants.SHIELD_REDUCE_ADVANCED, 0.25, "SHIELD_REDUCE_ADVANCED")
eq(constants.INVULN_CD, 20, "INVULN_CD")
eq(constants.INVULN_DURATION, 2, "INVULN_DURATION")
eq(constants.SHIELD_PETS_BASIC.pet_05, true, "basic shield whitelist")
eq(constants.INVULN_PETS.pet_08, true, "invuln whitelist")

print("base attack ok")

return true
