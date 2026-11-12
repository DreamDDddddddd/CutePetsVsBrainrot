--!strict
-- Hold at the base line and swing on an interval.
-- Does not set alive=false and does not destroy the part.
--
-- approach +1: z increases toward the line (tip edir, line 46, hold when z >= line).
-- approach -1: z decreases toward the line (this branch, line -46, hold when z <= line).
-- The caller passes lineZ. This module does not own the tip's BASE_LINE_Z.
--
-- ATK is enemy.damage (template base_damage). Interval is enemy.interval when
-- set, otherwise lane.interval (Constants.ENEMY_ATK_INTERVAL).

local function loadConstants(): any
	if script ~= nil then
		return require(script.Parent:WaitForChild("Constants"))
	end
	return require("./Constants")
end

local Constants = loadConstants()

local BaseAttack = {}

-- Soft cap. Further arrivals wait one gap short of the line. No extra instances.
BaseAttack.HOLDER_CAP = 12
-- Studs. Six columns stay readable without leaving the lane.
BaseAttack.STAGGER_X = 1.1
-- Studs before the line. Faster than one tick of the fastest minion (13 * 0.2).
BaseAttack.QUEUE_GAP = 3

local function intervalOf(enemy: any, lane: any): number
	if type(enemy.interval) == "number" and enemy.interval > 0 and enemy.interval == enemy.interval then
		return enemy.interval
	end
	if type(lane.interval) == "number" and lane.interval > 0 and lane.interval == lane.interval then
		return lane.interval
	end
	local fallback = Constants.ENEMY_ATK_INTERVAL
	if type(fallback) == "number" and fallback > 0 then
		return fallback
	end
	return 1.2
end

local function reached(z: number, lineZ: number, approach: number): boolean
	if approach >= 0 then
		return z >= lineZ
	end
	return z <= lineZ
end

function BaseAttack.hitDamage(damage: number, thorns: number?, reduce: number?, invuln: boolean?): number
	if invuln == true then
		return 0
	end
	local atk = if type(damage) == "number" then damage else 0
	local pen = if type(thorns) == "number" then thorns else 0
	local raw = math.max(1, atk - pen)
	local red = if type(reduce) == "number" then reduce else 0
	if red ~= red or red <= 0 then
		return raw
	end
	if red > 1 then
		red = 1
	end
	return raw * (1 - red)
end

function BaseAttack.staggerX(homeX: number, slot: number): number
	local col = slot % 6
	local phase = if slot >= 6 then 0.55 else 0
	return homeX + (col - 2.5) * BaseAttack.STAGGER_X + phase
end

-- Walkers use the Euclidean circle. Holders stand on the line, which on this
-- lane is 28 studs past the pet row (ranges stay 8–14), so the circle misses
-- them. They still enter the strike / killEnemy list.
function BaseAttack.selectable(enemy: any, distSquared: number, reach: number): boolean
	if enemy.holding == true then
		return true
	end
	return distSquared <= reach * reach
end

local function claim(enemy: any, lane: any, lineZ: number)
	if type(enemy.homeX) ~= "number" then
		enemy.homeX = enemy.x
	end
	local slot = if type(lane.nextSlot) == "number" then lane.nextSlot else 0
	lane.nextSlot = slot + 1
	lane.holding = (if type(lane.holding) == "number" then lane.holding else 0) + 1
	enemy.holdSlot = slot
	enemy.holding = true
	enemy.waiting = false
	enemy.z = lineZ
	enemy.x = BaseAttack.staggerX(enemy.homeX, slot)
	-- First swing is one interval later, not a contact burst.
	enemy.atkCd = intervalOf(enemy, lane)
end

local function park(enemy: any, lane: any, parkZ: number)
	if type(enemy.homeX) ~= "number" then
		enemy.homeX = enemy.x
	end
	local slot = if type(lane.waiters) == "number" then lane.waiters else 0
	lane.waiters = slot + 1
	enemy.waiting = true
	enemy.holding = false
	enemy.z = parkZ
	enemy.x = BaseAttack.staggerX(enemy.homeX, slot)
end

-- Returns base damage dealt this tick (0 if the enemy only moved or waited).
function BaseAttack.step(enemy: any, dt: number, lane: any): number
	if enemy.alive == false then
		return 0
	end
	if type(dt) ~= "number" or dt <= 0 or dt ~= dt then
		return 0
	end
	local lineZ = lane.lineZ
	local approach = if type(lane.approach) == "number" then lane.approach else -1
	if type(lineZ) ~= "number" then
		return 0
	end
	if type(lane.holding) ~= "number" then
		lane.holding = 0
	end
	if type(lane.waiters) ~= "number" then
		lane.waiters = 0
	end
	local gap = BaseAttack.QUEUE_GAP
	local parkZ = lineZ - approach * gap
	local cap = BaseAttack.HOLDER_CAP

	if enemy.holding == true then
		local interval = intervalOf(enemy, lane)
		local hit = BaseAttack.hitDamage(enemy.damage, lane.thorns, lane.reduce, lane.invuln == true)
		enemy.atkCd = (if type(enemy.atkCd) == "number" then enemy.atkCd else interval) - dt
		local dealt = 0
		local guard = 0
		-- 0.2 * 6 is a hair over 1.2, so an exact <= 0 misses the sixth tick.
		while enemy.atkCd <= 1e-6 and guard < 32 do
			dealt += hit
			enemy.atkCd += interval
			guard += 1
		end
		enemy.z = lineZ
		return dealt
	end

	if enemy.waiting == true and lane.holding >= cap then
		park(enemy, lane, parkZ)
		return 0
	end

	local slow = if type(enemy.slowMul) == "number" then enemy.slowMul else 1
	local speed = if type(enemy.speed) == "number" then enemy.speed else 0
	enemy.waiting = false
	enemy.z += approach * speed * dt * slow
	if not reached(enemy.z, lineZ, approach) then
		return 0
	end
	if lane.holding >= cap then
		park(enemy, lane, parkZ)
		return 0
	end
	claim(enemy, lane, lineZ)
	return 0
end

return BaseAttack
