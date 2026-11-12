--!strict
-- R-06-F: same-wave weak squad vs strong squad (SQUADS[1] vs SQUADS[5]).
-- Sim copied from tests/wave_v2_accept.luau with the squad as a parameter.
-- Run: lune run tests/c6_r06f_dps.luau

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local enemies = cfg("Enemies")
local waves = cfg("Waves")
local pets = cfg("Pets")
local qualities = cfg("Qualities")
local elements = cfg("Elements")
local flags = cfg("FeatureFlags")
local constants = shared("Constants")
local BaseAttack = shared("BaseAttack")
local WaveRunner = require("../src/Server/WaveRunner")
local CombatPipeline = require("../src/Server/CombatPipeline")

local function fail(message: string)
	error(message, 2)
end

local map = waves.byId.map_01

local SQUADS = {
	{
		{ "pet_01", 1 },
		{ "pet_02", 1 },
		{ "pet_03", 1 },
		{ "pet_05", 1 },
	},
	{
		{ "pet_01", 2 },
		{ "pet_02", 2 },
		{ "pet_04", 2 },
		{ "pet_05", 2 },
	},
	{
		{ "pet_02", 3 },
		{ "pet_04", 3 },
		{ "pet_05", 3 },
		{ "pet_06", 3 },
	},
	{
		{ "pet_02", 4 },
		{ "pet_04", 4 },
		{ "pet_06", 4 },
		{ "pet_07", 4 },
	},
	{
		{ "pet_02", 5 },
		{ "pet_04", 5 },
		{ "pet_06", 6 },
		{ "pet_08", 5 },
	},
}

local function attackOf(petId: string, level: number, targetElement: string): any
	local template = pets.byId[petId]
	return CombatPipeline.compose({
		pet = template,
		instance = {
			pet_id = petId,
			level = level,
			quality_mutation = "Normal",
			element_mutation = template.element_default,
			equip_slots = {},
			event_traits = {},
			sockets = {},
		},
		gems = {},
		morphsById = {},
		qualitiesById = qualities.byId,
		elements = elements,
		cosmeticsById = {},
		fusionsById = {},
		gemSets = { list = {} },
		flags = flags,
		constants = constants,
		targetElement = targetElement,
		rogue = {},
		worldEvent = nil,
		codex_bonus = 0,
	})
end

local function simulate(waveIndex: number, squad: { any }): (number, number, number, number, number)
	local wave = map.waves[waveIndex]
	local classes = {}
	for index, row in squad do
		classes[index] = pets.byId[row[1]].range_class
	end
	local slotX = WaveRunner.assignSlotXs(classes)
	local attackers = {}
	for index, row in squad do
		attackers[index] = {
			petId = row[1],
			level = row[2],
			x = slotX[index],
			z = WaveRunner.petZ(),
			cooldown = 0.4,
		}
	end
	local queue = {}
	for _, group in wave.enemies do
		local template = enemies.byId[group.enemy_id]
		local count = WaveRunner.minionCount(group.count, wave.minion_count_mult, template.is_boss == true)
		for _ = 1, count do
			table.insert(queue, template)
		end
	end
	local aliveEnemies = {}
	local spawned = 0
	local spawnClock = 0
	local intervalTicks = WaveRunner.spawnIntervalTicks(constants.spawnIntervalFor(waveIndex), constants.MATCH_TICK)
	local leak = 0
	local everHolding = false
	local baseHp = constants.BASE_HP
	local ticksRun = 0
	local tick = constants.MATCH_TICK
	while ticksRun < 4000 and baseHp > 0 do
		if #queue > 0 then
			local spawnNow
			spawnNow, spawnClock = WaveRunner.advanceSpawnClock(spawnClock, intervalTicks)
			if spawnNow then
				local template = table.remove(queue, 1)
				spawned += 1
				table.insert(aliveEnemies, {
					element = template.element,
					alive = true,
					hp = WaveRunner.enemyHp(template.base_hp, wave.index, template.is_boss == true, wave.hp_mult),
					speed = template.move_speed,
					damage = template.base_damage,
					x = WaveRunner.enemyLaneX(spawned),
					z = WaveRunner.enemySpawnZ(spawned),
					slowMul = 1,
				})
			end
		end
		local alive = 0
		local holding = 0
		local nextSlot = 0
		for _, enemy in aliveEnemies do
			if enemy.alive and enemy.holding == true then
				holding += 1
			end
			if type(enemy.holdSlot) == "number" and enemy.holdSlot + 1 > nextSlot then
				nextSlot = enemy.holdSlot + 1
			end
		end
		local attackLane = {
			interval = constants.ENEMY_ATK_INTERVAL,
			lineZ = WaveRunner.leakZ(), -- tip 46
			approach = 1, -- edir
			thorns = 0,
			holding = holding,
			nextSlot = nextSlot,
			waiters = 0,
		}
		for _, enemy in aliveEnemies do
			if enemy.alive then
				alive += 1
				if enemy.holding == true then
					everHolding = true
				end
				local dealt = BaseAttack.step(enemy, tick, attackLane)
				if dealt > 0 then
					leak += dealt
					baseHp -= dealt
				end
			end
		end
		ticksRun += 1
		if alive == 0 and #queue == 0 then
			break
		end
		for _, attacker in attackers do
			attacker.cooldown -= tick
			if attacker.cooldown > 0 then
				continue
			end
			local inRange = {}
			for _, enemy in aliveEnemies do
				if enemy.alive then
					local preview = attackOf(attacker.petId, attacker.level, enemy.element)
					local distSq = WaveRunner.dist2(attacker.x, attacker.z, enemy.x, enemy.z)
					if BaseAttack.selectable(enemy, distSq, preview.range) then
						table.insert(inRange, { enemy = enemy, attack = preview })
					end
				end
			end
			if #inRange == 0 then
				continue
			end
			table.sort(inRange, function(a, b)
				return a.enemy.z > b.enemy.z
			end)
			local primary = inRange[1]
			local attack = primary.attack
			attacker.cooldown = attack.cooldown
			local mode = attack.hit.mode
			local function strike(entry, amount)
				entry.enemy.hp -= amount
				if entry.enemy.hp <= 0 then
					entry.enemy.alive = false
				end
			end
			if mode == "aoe" then
				for _, entry in inRange do
					strike(entry, entry.attack.damage * attack.hit.aoe_factor)
				end
			elseif mode == "pierce" then
				local count = attack.hit.pierce_count
				for index = 1, math.min(count, #inRange) do
					strike(inRange[index], attack.damage)
				end
			else
				strike(primary, attack.damage)
				if mode == "summon" and attack.hit.summon_factor > 0 and primary.enemy.alive then
					strike(primary, attack.damage * attack.hit.summon_factor)
				end
			end
		end
		if baseHp <= 0 then
			break
		end
	end
	return leak, ticksRun * tick, baseHp, spawned, everHolding
end

local WAVE = 4
local weakLeak, weakSec, weakBase, _, _ = simulate(WAVE, SQUADS[1])
local strongLeak, strongSec, strongBase, _, _ = simulate(WAVE, SQUADS[5])
local baseMax = constants.BASE_HP
print(
	string.format(
		"R-06-F w%d weak   (SQUADS[1]) remaining=%.1f clear=%s leak=%.1f t=%.1fs",
		WAVE,
		weakBase,
		tostring(weakBase > 0),
		weakLeak,
		weakSec
	)
)
print(
	string.format(
		"R-06-F w%d strong (SQUADS[5]) remaining=%.1f clear=%s leak=%.1f t=%.1fs",
		WAVE,
		strongBase,
		tostring(strongBase > 0),
		strongLeak,
		strongSec
	)
)

if not (strongBase > weakBase) then
	fail("strong squad remaining must exceed weak")
end
if not (strongBase > 0) then
	fail("strong squad must clear (base > 0)")
end
if not (weakBase <= 0) then
	-- weak not dead: acceptable only if the gap is significant
	if strongBase - weakBase < baseMax * 0.2 then
		fail(string.format("weak gap too small: weak=%.1f strong=%.1f", weakBase, strongBase))
	end
end

print("c6 r06f dps ok")

return true
