--!strict
-- Wave v2 data and a tick sim of waves 1-5. Run from the repo root:
--   lune run tests/wave_v2_accept.luau
-- Slow duration uses os.clock in the match, so this fast sim leaves slowMul at 1.

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local function server(name: string): any
	return require("../src/Server/" .. name)
end

local enemies = cfg("Enemies")
local waves = cfg("Waves")
local pets = cfg("Pets")
local qualities = cfg("Qualities")
local elements = cfg("Elements")
local flags = cfg("FeatureFlags")
local constants = shared("Constants")
local BaseAttack = shared("BaseAttack")
local WaveRunner = server("WaveRunner")
local CombatPipeline = server("CombatPipeline")

local function fail(message: string)
	error(message, 2)
end

local EXPECTED = {
	{ hp = 1.0, count = 1, spawn = "br_sprout_lump:5" },
	{ hp = 1.5, count = 1, spawn = "br_sprout_lump:3|br_moss_blob:3" },
	{ hp = 2.0, count = 1, spawn = "br_puddle_hop:6" },
	{ hp = 5.0, count = 1, spawn = "br_cinder_tot:4|br_pepper_roll:4" },
	{ hp = 6.5, count = 1, spawn = "br_static_puff:4|br_zap_mite:6" },
}

local map = waves.byId.map_01
for index = 1, 5 do
	local wave = map.waves[index]
	local expect = EXPECTED[index]
	if wave.hp_mult ~= expect.hp or wave.minion_count_mult ~= expect.count then
		fail(
			string.format(
				"wave %d mult hp=%s count=%s",
				index,
				tostring(wave.hp_mult),
				tostring(wave.minion_count_mult)
			)
		)
	end
	local parts = {}
	for _, group in wave.enemies do
		local template = enemies.byId[group.enemy_id]
		local count = WaveRunner.minionCount(group.count, wave.minion_count_mult, template.is_boss == true)
		table.insert(parts, group.enemy_id .. ":" .. tostring(count))
	end
	local shown = table.concat(parts, "|")
	if shown ~= expect.spawn then
		fail("wave " .. tostring(index) .. " spawn " .. shown)
	end
end

for index = 6, 10 do
	local wave = map.waves[index]
	if wave.hp_mult ~= nil or wave.minion_count_mult ~= nil then
		fail("wave " .. tostring(index) .. " was given a v2 multiplier the csv does not have")
	end
end

-- B' segmented spawn interval: w1-3 = 1.0 (5 ticks), w4+ = 1.2 (6 ticks).
if constants.spawnIntervalFor(1) ~= 1.0 or constants.spawnIntervalFor(4) ~= 1.2 then
	fail(
		"spawn interval w1="
			.. tostring(constants.spawnIntervalFor(1))
			.. " w4="
			.. tostring(constants.spawnIntervalFor(4))
	)
end
local ticks = WaveRunner.spawnIntervalTicks(constants.spawnIntervalFor(1), constants.MATCH_TICK)
if ticks ~= 5 then
	fail("spawn interval ticks " .. tostring(ticks))
end
local clock = 0
local gaps = {}
local previous = nil
for step = 1, 12 do
	local spawnNow
	spawnNow, clock = WaveRunner.advanceSpawnClock(clock, ticks)
	if spawnNow then
		if previous ~= nil then
			table.insert(gaps, step - previous)
		end
		previous = step
	end
end
if gaps[1] ~= 5 then
	fail("spawn gap is " .. tostring(gaps[1]) .. " ticks")
end

local bossHp = WaveRunner.enemyHp(480, 10, true, 3.5)
if bossHp ~= 480 then
	fail("boss hp became " .. tostring(bossHp))
end
local sprout = WaveRunner.enemyHp(42, 1, false, 1.0)
if sprout ~= 42 then
	fail("wave 1 sprout hp " .. tostring(sprout))
end

local inner = WaveRunner.innerSlotXs()
local outer = WaveRunner.outerSlotXs()
if inner[1] ~= -3.5 or inner[2] ~= 3.5 or outer[1] ~= -10.5 or outer[2] ~= 10.5 then
	fail(
		string.format(
			"slots inner %s,%s outer %s,%s",
			tostring(inner[1]),
			tostring(inner[2]),
			tostring(outer[1]),
			tostring(outer[2])
		)
	)
end

local runner = fs.readFile("src/Server/WaveRunner.lua")
local spawnBody = string.sub(runner, string.find(runner, "local queue = {}", 1, true) :: number)
local waitAt = string.find(spawnBody, "task.wait", 1, true)
local clockAt = string.find(spawnBody, "advanceSpawnClock", 1, true)
if clockAt == nil or (waitAt ~= nil and waitAt < clockAt) then
	fail("spawn spacing uses task.wait")
end

-- v1 typical squads, levels from the planner sheet. One melee cap is already satisfied.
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

local neutralDamage = attackOf("pet_02", 1, "electric").damage
local advantage = attackOf("pet_02", 1, "grass").damage / neutralDamage
local disadvantage = attackOf("pet_02", 1, "water").damage / neutralDamage
local sameElement = attackOf("pet_02", 1, "fire").damage / neutralDamage
if math.abs(advantage - 1.25) > 1e-9 or math.abs(disadvantage - 0.8) > 1e-9 or math.abs(sameElement - 0.9) > 1e-9 then
	fail(
		string.format(
			"element mult advantage=%s disadvantage=%s same=%s",
			tostring(advantage),
			tostring(disadvantage),
			tostring(sameElement)
		)
	)
end

local function simulate(waveIndex: number): (number, number, number, number, number)
	local wave = map.waves[waveIndex]
	local squad = SQUADS[waveIndex]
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

local results = {}
for waveIndex = 1, 5 do
	local leak, seconds, baseHp, spawned, everHolding = simulate(waveIndex)
	results[waveIndex] = {
		leak = leak,
		seconds = seconds,
		baseHp = baseHp,
		spawned = spawned,
		everHolding = everHolding,
	}
	print(
		string.format(
			"wave %d leak=%.1f spawned=%d hold=%s clear=%.1fs base=%.1f",
			waveIndex,
			leak,
			spawned,
			tostring(everHolding),
			seconds,
			baseHp
		)
	)
end
for waveIndex = 1, 5 do
	local row = results[waveIndex]
	if waveIndex <= 3 and row.leak ~= 0 then
		fail(string.format("wave %d leaked %.1f", waveIndex, row.leak))
	end
	-- w4+: R-06-C/D stand gate (old leak soft TODOs retired)
	if waveIndex >= 4 then
		if row.leak > 0 and row.everHolding ~= true then
			fail(string.format("wave %d dealt %.1f without a holder (vanish leak?)", waveIndex, row.leak))
		end
	end
end

-- R-06-C/D tip edir stand window (align base_attack.luau): alive on 46, drop ≈ ATK×hits ±15%
do
	local interval = constants.ENEMY_ATK_INTERVAL
	local tipEnemy = {
		alive = true,
		z = 46,
		x = 0,
		speed = 0,
		damage = 5,
		slowMul = 1,
		holding = true,
		atkCd = interval,
	}
	local tipLane = {
		interval = interval,
		lineZ = WaveRunner.leakZ(),
		approach = 1,
		thorns = 0,
		holding = 1,
		nextSlot = 1,
		waiters = 0,
	}
	local window = 10
	local windowTicks = math.floor(window / constants.MATCH_TICK + 1e-6)
	local dealt = 0
	for _ = 1, windowTicks do
		dealt += BaseAttack.step(tipEnemy, constants.MATCH_TICK, tipLane)
	end
	if tipEnemy.alive ~= true or tipEnemy.z ~= 46 then
		fail("tip holder must stay alive on z=46")
	end
	local expectHits = math.floor(window / interval)
	local expect = expectHits * 5
	if dealt < expect * 0.85 or dealt > expect * 1.15 then
		fail("tip 10s damage " .. tostring(dealt) .. " outside ±15% of " .. tostring(expect))
	end
end

-- E-BOSS-01/02/03 cadence
do
	for w = 1, 4 do
		if WaveRunner.isEliteWave(w) or WaveRunner.isBossWave(w) then
			fail(string.format("wave %d must not be elite/boss", w))
		end
	end
	if not (WaveRunner.isEliteWave(5) and WaveRunner.isBossWave(5)) then
		fail("wave 5 must be elite and boss")
	end
	for _, w in { 7, 9 } do
		if not WaveRunner.isEliteWave(w) or WaveRunner.isBossWave(w) then
			fail(string.format("wave %d must be elite only", w))
		end
	end
	if not WaveRunner.isBossWave(10) or WaveRunner.isEliteWave(10) then
		fail("wave 10 must be boss only")
	end
	local seq = { 0, 0.39, 0.4, 0.74, 0.75, 0.94, 0.95, 0.999 }
	local expected = { 1, 1, 2, 2, 3, 3, 4, 4 }
	local i = 0
	local function rng(): number
		i += 1
		return seq[i]
	end
	for k = 1, #seq do
		local n = WaveRunner.rollBossSkillCount(rng, constants.BOSS_SKILL_COUNT_WEIGHTS)
		if n ~= expected[k] then
			fail(string.format("rollBossSkillCount roll %d gave %d, want %d", k, n, expected[k]))
		end
	end
end

print("wave v2 accept ok")
