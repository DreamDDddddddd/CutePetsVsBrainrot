--!strict
-- E-GEM-ATK-01. Pure helpers for gem traits that change attack / control.
-- Traits never choose a target. Targeting stays First (enemy.z descending) with no player menu.
-- Same-kind numbers take the best one, they do not stack.

local GemTraits = {}

-- Lowest cooldown_mult among the gems (best haste), or nil when none carry one.
function GemTraits.bestCooldownMult(gems: { any }): number?
	local best: number? = nil
	for _, gem in gems do
		local mult = gem.stats and gem.stats.cooldown_mult
		if type(mult) == "number" and (best == nil or mult < best) then
			best = mult
		end
	end
	return best
end

-- Floor in whole beats (MATCH_TICK). Never raises a cooldown above its own base.
function GemTraits.floorCooldown(base: number, cooldown: number, traits: any, beat: number): number
	local minBeats = traits and traits.cdr_min_cooldown_beats
	if type(minBeats) ~= "number" or minBeats <= 0 then
		return cooldown
	end
	local floor = math.min(base, minBeats * beat)
	return math.max(cooldown, floor)
end

-- Base heal per attack from gems only. "max" takes the best, "sum" adds (not default).
function GemTraits.baseHeal(gems: { any }, traits: any): number
	local mode = if traits then traits.heal_stack_mode else "max"
	local out = 0
	for _, gem in gems do
		local heal = gem.stats and gem.stats.base_heal_per_attack
		if type(heal) == "number" and heal > 0 then
			if mode == "sum" then
				out += heal
			else
				out = math.max(out, heal)
			end
		end
	end
	return out
end

-- Strongest warp proc among gems (highest chance), with trait defaults filled in.
function GemTraits.warpOf(gems: { any }, traits: any): any?
	local best: any = nil
	for _, gem in gems do
		local stats = gem.stats
		if stats and type(stats.warp_proc_chance) == "number" then
			if best == nil or stats.warp_proc_chance > best.chance then
				best = {
					chance = stats.warp_proc_chance,
					cd_s = stats.warp_proc_cd_s or traits.warp_proc_cd_s,
					push = stats.warp_push_studs or traits.warp_push_studs,
					affects_elite = stats.warp_affects_elite,
					affects_boss = stats.warp_affects_boss,
				}
			end
		end
	end
	if best == nil then
		return nil
	end
	if best.affects_elite == nil then
		best.affects_elite = traits.warp_affects_elite == true
	end
	if best.affects_boss == nil then
		best.affects_boss = traits.warp_affects_boss == true
	end
	return best
end

-- Whether a warp may move this enemy. Holders at the base line stay put.
function GemTraits.warpCanAffect(warp: any, enemy: any): boolean
	if enemy.alive == false or enemy.holding == true then
		return false
	end
	if enemy.isBoss == true then
		return warp.affects_boss == true
	end
	if enemy.isElite == true then
		return warp.affects_elite == true
	end
	return true
end

-- Roll one warp proc. Returns studs to push back (0 = none). Rate-limited per enemy.
-- Only enemy.z moves; the enemy stays selectable and First order is unchanged by rules.
function GemTraits.warpRoll(warp: any, enemy: any, now: number, rng: () -> number): number
	if not GemTraits.warpCanAffect(warp, enemy) then
		return 0
	end
	if type(enemy.warpUntil) == "number" and now < enemy.warpUntil then
		return 0
	end
	if rng() >= warp.chance then
		return 0
	end
	enemy.warpUntil = now + warp.cd_s
	local floorZ = if type(enemy.spawnZ) == "number" then enemy.spawnZ else enemy.z - warp.push
	local pushed = math.max(0, math.min(warp.push, enemy.z - floorZ))
	enemy.z -= pushed
	return pushed
end

-- Strongest execute proc among gems (highest multiplier), table defaults filled in.
-- The multiplier is clamped to execute_mult_cap. Never a targeting rule.
function GemTraits.executeOf(gems: { any }, traits: any): any?
	local best: any = nil
	for _, gem in gems do
		local stats = gem.stats
		if stats and type(stats.execute_mult) == "number" then
			if best == nil or stats.execute_mult > best.mult then
				best = {
					mult = stats.execute_mult,
					chance = stats.execute_proc_chance or traits.execute_proc_chance or 0,
					cd_s = stats.execute_proc_cd_s or traits.execute_proc_cd_s or 0,
					affects_elite = stats.execute_affects_elite,
					affects_boss = stats.execute_affects_boss,
				}
			end
		end
	end
	if best == nil then
		return nil
	end
	local cap = traits.execute_mult_cap
	if type(cap) == "number" then
		best.mult = math.min(best.mult, cap)
	end
	best.mult = math.max(best.mult, 1)
	if best.affects_elite == nil then
		best.affects_elite = traits.execute_affects_elite == true
	end
	if best.affects_boss == nil then
		best.affects_boss = traits.execute_affects_boss == true
	end
	return best
end

-- Roll one execute proc. Returns the damage multiplier (1 = none). Rate-limited per enemy.
-- Elites and bosses are skipped unless the table says otherwise. Enemy hp plays no part.
function GemTraits.executeRoll(execute: any, enemy: any, now: number, rng: () -> number): number
	if enemy.alive == false then
		return 1
	end
	if enemy.isBoss == true and execute.affects_boss ~= true then
		return 1
	end
	if enemy.isElite == true and execute.affects_elite ~= true then
		return 1
	end
	if type(enemy.executeUntil) == "number" and now < enemy.executeUntil then
		return 1
	end
	if rng() >= execute.chance then
		return 1
	end
	enemy.executeUntil = now + execute.cd_s
	return execute.mult
end

-- Effective execute multiplier for card text: min(execute_mult, execute_mult_cap), read from the table.
function GemTraits.effectiveExecuteMult(gem: any, traits: any?): number?
	local mult = gem.stats and gem.stats.execute_mult
	if type(mult) ~= "number" then
		mult = traits and traits.execute_mult
	end
	if type(mult) ~= "number" then
		return nil
	end
	local cap = traits and traits.execute_mult_cap
	if type(cap) == "number" then
		mult = math.min(mult, cap)
	end
	return math.max(mult, 1)
end

-- Kids-readable card line: what it changes, and who it does not work on.
-- "{execute_mult}" in desc is filled with the effective multiplier from the table.
function GemTraits.cardText(gem: any, traits: any?): string
	local text = gem.desc or ""
	if string.find(text, "{execute_mult}", 1, true) then
		local mult = GemTraits.effectiveExecuteMult(gem, traits)
		local shown = if mult then string.format("%g", mult) else ""
		text = string.gsub(text, "{execute_mult}", (string.gsub(shown, "%%", "%%%%")))
	end
	if gem.elite_note and not string.find(text, gem.elite_note, 1, true) then
		text ..= gem.elite_note .. "。"
	end
	return text
end

return GemTraits
