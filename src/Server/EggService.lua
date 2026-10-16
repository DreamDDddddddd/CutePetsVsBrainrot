--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local Roll = ImportShared("Roll")
local ProfileFactory = ImportShared("ProfileFactory")

local EggService = {}

function EggService.adjustWeight(weight: number, rarePlus: boolean, pulls: number, pity: any): number
	if pulls < pity.rare_plus_start then
		return weight
	end
	local span = math.max(1, pity.rare_plus_ceiling - pity.rare_plus_start)
	local t = math.clamp((pulls - pity.rare_plus_start + 1) / span, 0, 1)
	if rarePlus then
		return weight * (1 + t * (pity.rare_plus_boost - 1))
	end
	return weight * (1 - t)
end

function EggService.elementWeight(base: number, elementId: string, flags: { [string]: any }, worldEvent: any): number
	if not Gate.on(flags, "MVP_WORLD_EVENTS") or worldEvent == nil then
		return base
	end
	local weight = base
	for _, modifier in worldEvent.egg_weight_modifiers do
		if modifier.element == elementId and modifier.weight_mult then
			weight *= modifier.weight_mult
		end
	end
	return weight
end

function EggService.hatch(profile: any, poolId: string, ctx: any): any
	local flags = ctx.flags
	if not Gate.on(flags, "MVP_EGGS") then
		return { ok = false, reason = "eggs_disabled" }
	end
	local pool = ctx.eggPools.byId[poolId]
	if not Gate.row(flags, pool) then
		return { ok = false, reason = "pool_closed" }
	end
	if profile.egg_tokens < pool.cost.amount then
		return { ok = false, reason = "not_enough_tokens" }
	end

	local pityCount = profile.pity[poolId] or 0
	local entries = {}
	for _, entry in pool.entries do
		local pet = ctx.pets.byId[entry.pet_id]
		if pet and pet.reserved ~= true and Gate.row(flags, pet) then
			local rarity = ctx.rarities.byId[pet.rarity]
			local rarePlus = rarity ~= nil and rarity.rare_plus == true
			local weight = EggService.adjustWeight(entry.weight, rarePlus, pityCount, pool.pity)
			if weight > 0 then
				table.insert(entries, { pet = pet, weight = weight })
			end
		end
	end

	local picked = Roll.weighted(ctx.rng, entries, function(row)
		return row.weight
	end)
	if picked == nil then
		return { ok = false, reason = "empty_pool" }
	end

	local qualities = {}
	for _, quality in ctx.qualities.list do
		if Gate.row(flags, quality) and quality.egg_weight > 0 then
			local allowed = quality.from_egg == true
			if pool.allows_event_qualities == true and quality.from_event_egg == true then
				allowed = true
			end
			if allowed then
				table.insert(qualities, quality)
			end
		end
	end
	local quality = Roll.weighted(ctx.rng, qualities, function(row)
		return row.egg_weight
	end)
	if quality == nil then
		return { ok = false, reason = "no_quality" }
	end

	local function poolWeight(elementId: string): number
		local tableWeights = pool.element_weights
		if tableWeights == nil or tableWeights[elementId] == nil then
			return 1
		end
		return tableWeights[elementId]
	end

	local enabledElements = {}
	for _, element in ctx.elements.list do
		if Gate.row(flags, element) then
			local weight = EggService.elementWeight(poolWeight(element.id), element.id, flags, ctx.worldEvent)
			if weight > 0 then
				table.insert(enabledElements, { id = element.id, weight = weight })
			end
		end
	end
	if #enabledElements == 0 then
		return { ok = false, reason = "no_element" }
	end

	local elementId = picked.pet.element_default
	local defaultRow = ctx.elements.byId[elementId]
	local bias = pool.element_bias_to_default or 0
	local biasRoll = ctx.rng()
	local usedDefault = defaultRow ~= nil
		and Gate.row(flags, defaultRow)
		and poolWeight(elementId) > 0
		and biasRoll < bias
	if not usedDefault then
		local rolled = Roll.weighted(ctx.rng, enabledElements, function(row)
			return row.weight
		end)
		if rolled == nil then
			return { ok = false, reason = "no_element" }
		end
		elementId = rolled.id
	end

	profile.egg_tokens -= pool.cost.amount
	local rarity = ctx.rarities.byId[picked.pet.rarity]
	if rarity and rarity.rare_plus then
		profile.pity[poolId] = 0
	else
		profile.pity[poolId] = pityCount + 1
	end

	local instance = ProfileFactory.addPet(profile, {
		pet_id = picked.pet.id,
		quality_mutation = quality.id,
		element_mutation = elementId,
		level = 1,
	})
	profile.stats.hatches += 1
	return {
		ok = true,
		pet = instance,
		pity = profile.pity[poolId],
		quality = quality.id,
		element = elementId,
	}
end

return EggService
