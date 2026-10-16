--!strict
-- Final attack stack. Order matches the tech dependency doc:
-- base skill → quality + element → cosmetic tiny stats → gem numbers/mechanisms
-- → morph projectile → fusion passive/VFX.
-- Quality names are never branched on. Multipliers come from the quality row.

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")

local CombatPipeline = {}

local function relation(elements: any, attacker: string?, defender: string?): number
	local rel = elements.relations
	if attacker == nil or attacker == "" or defender == nil or defender == "" then
		return rel.neutral
	end
	if attacker == defender then
		return rel.same
	end
	local row = elements.byId[attacker]
	if row == nil then
		return rel.neutral
	end
	if table.find(row.beats, defender) then
		return rel.advantage
	end
	if table.find(row.beaten_by, defender) then
		return rel.disadvantage
	end
	return rel.neutral
end

function CombatPipeline.compose(input: any): any
	local flags = input.flags
	local pet = input.pet
	local instance = input.instance
	local constants = input.constants
	local rogue = input.rogue or {}
	local steps: { any } = {}

	local level = instance.level or 1
	local damage = pet.base_atk * (1 + (level - 1) * constants.LEVEL_ATK_STEP)
	table.insert(steps, { step = "base", damage = damage, skill = pet.base_skill })

	local quality = input.qualitiesById[instance.quality_mutation]
	local qualityMult = 1
	if quality and Gate.row(flags, quality) then
		qualityMult = quality.stat_multiplier
	elseif input.qualitiesById.Normal and Gate.row(flags, input.qualitiesById.Normal) then
		qualityMult = input.qualitiesById.Normal.stat_multiplier
	end
	damage *= qualityMult

	local elementId = instance.element_mutation
	local elementMult = relation(input.elements, elementId, input.targetElement)
	if instance.secondary_element ~= nil and Gate.on(flags, "MVP_DUAL_ELEMENT") then
		local second = relation(input.elements, instance.secondary_element, input.targetElement)
		elementMult = (elementMult + second) / 2
	end
	damage *= elementMult

	local eventMult = 1
	if Gate.on(flags, "MVP_WORLD_EVENTS") and input.worldEvent then
		for _, modifier in input.worldEvent.combat_modifiers do
			if modifier.damage_mult and (modifier.element == elementId or modifier.element == "*") then
				eventMult *= modifier.damage_mult
			end
		end
	end
	damage *= eventMult
	table.insert(steps, { step = "quality_element", quality = qualityMult, element = elementMult, event = eventMult })

	local cosmeticAtk = 0
	if Gate.on(flags, "MVP_COSMETICS") and Gate.on(flags, "MVP_COSMETIC_STATS") then
		for _, cosmeticId in instance.equip_slots do
			local cosmetic = input.cosmeticsById[cosmeticId]
			if Gate.row(flags, cosmetic) and cosmetic.stat_tiny and cosmetic.stat_tiny.atk_percent then
				cosmeticAtk += cosmetic.stat_tiny.atk_percent
			end
		end
	end
	damage *= (1 + cosmeticAtk)
	table.insert(steps, { step = "cosmetic", atk_percent = cosmeticAtk })

	local gemAtk = 0
	local burn = rogue.burn_flat or 0
	local cooldown = pet.base_cooldown
	local chosenMorph = nil
	local morphConflict = false
	local appliedGems = {}
	for _, gem in input.gems do
		if Gate.row(flags, gem) then
			table.insert(appliedGems, gem.id)
			if gem.stats then
				gemAtk += gem.stats.atk_percent or 0
				burn += gem.stats.burn_flat or 0
				if gem.stats.cooldown_mult then
					cooldown *= gem.stats.cooldown_mult
				end
			end
			if gem.morph_id ~= nil and Gate.on(flags, "MVP_GEM_MORPHS") then
				local morph = input.morphsById[gem.morph_id]
				if morph and Gate.row(flags, morph) then
					if chosenMorph == nil then
						chosenMorph = morph
					else
						morphConflict = true
					end
				end
			end
		end
	end
	damage *= (1 + gemAtk)
	local critChance = rogue.crit_chance or 0
	damage *= (1 + critChance * constants.CRIT_BONUS)
	damage += burn
	table.insert(steps, { step = "gems", atk_percent = gemAtk, burn = burn, gems = appliedGems })

	local projectile = pet.base_projectile
	local vfx = {}
	if chosenMorph then
		projectile = chosenMorph.projectile_type
		table.insert(vfx, chosenMorph.vfx)
		if chosenMorph.rules and chosenMorph.rules.damage_mult then
			damage *= chosenMorph.rules.damage_mult
		end
	end
	table.insert(steps, { step = "morph", projectile = projectile, conflict = morphConflict })

	local fusionAtk = 0
	local fusionId = nil
	local passive = nil
	if instance.fusion_id then
		local fusion = input.fusionsById[instance.fusion_id]
		if fusion and Gate.row(flags, fusion) then
			fusionAtk = (fusion.stat_mod and fusion.stat_mod.atk_percent) or 0
			fusionId = fusion.id
			passive = fusion.passive
			table.insert(vfx, fusion.vfx)
		end
	end
	local fusionRogue = 0
	if fusionId ~= nil then
		fusionRogue = rogue.fusion_atk or 0
	end
	damage *= (1 + fusionAtk + fusionRogue)

	local codex = 0
	if Gate.on(flags, "MVP_FUSE_CODEX") then
		codex = input.codex_bonus or 0
	end
	damage *= (1 + codex)
	damage *= (1 + (rogue.atk_percent or 0))
	cooldown *= rogue.cooldown_mult or 1
	table.insert(steps, { step = "fusion", id = fusionId, passive = passive, codex = codex })

	local setBonus = 0
	if Gate.on(flags, "MVP_GEM_SETS") then
		local have: { [string]: boolean } = {}
		for _, gem in input.gems do
			if Gate.row(flags, gem) then
				have[gem.id] = true
			end
		end
		for _, setRow in input.gemSets.list do
			if Gate.row(flags, setRow) then
				local complete = true
				for _, piece in setRow.pieces do
					if have[piece] ~= true then
						complete = false
					end
				end
				if complete and setRow.bonus and setRow.bonus.atk_percent then
					setBonus += setRow.bonus.atk_percent
				end
			end
		end
	end
	damage *= (1 + setBonus)

	local sourceHit = pet.hit
	local hit = {
		mode = sourceHit.mode,
		aoe_factor = (sourceHit.aoe_factor or 1) + (rogue.aoe_bonus or 0),
		pierce_count = sourceHit.pierce_count or 1,
		summon_factor = (sourceHit.summon_factor or 0) + (rogue.summon_bonus or 0),
		support_heal = sourceHit.support_heal or 0,
		slow_mul = sourceHit.slow_mul or 1,
		slow_time = sourceHit.slow_time or 0,
		tank_bonus = sourceHit.tank_bonus or 0,
	}
	if hit.slow_mul < 1 then
		hit.slow_mul = math.clamp(hit.slow_mul - (rogue.slow_bonus or 0), 0.15, 1)
	end
	if hit.tank_bonus > 0 then
		damage *= (1 + hit.tank_bonus)
	end

	return {
		damage = damage,
		range = pet.base_range + (rogue.range_add or 0),
		cooldown = cooldown,
		projectile = projectile,
		vfx = vfx,
		element = elementId,
		passive = passive,
		fusion_id = fusionId,
		hit = hit,
		burn_flat = burn,
		morph_conflict = morphConflict,
		event_traits_ignored = #(instance.event_traits or {}) > 0,
		steps = steps,
	}
end

function CombatPipeline.forInstance(profile: any, instance: any, bundle: any, targetElement: string, rogue: any, worldEvent: any): any
	local gems = {}
	for _, slot in bundle.constants.SOCKET_SLOTS do
		local gemInstanceId = instance.sockets[slot]
		if gemInstanceId ~= nil then
			for _, gemInst in profile.gems do
				if gemInst.instance_id == gemInstanceId then
					local row = bundle.gems.byId[gemInst.gem_id]
					if row then
						table.insert(gems, row)
					end
				end
			end
		end
	end
	return CombatPipeline.compose({
		pet = bundle.pets.byId[instance.pet_id],
		instance = instance,
		gems = gems,
		morphsById = bundle.morphs.byId,
		qualitiesById = bundle.qualities.byId,
		elements = bundle.elements,
		cosmeticsById = bundle.cosmetics.byId,
		fusionsById = bundle.fusions.byId,
		gemSets = bundle.gemSets,
		flags = bundle.flags,
		constants = bundle.constants,
		targetElement = targetElement,
		rogue = rogue,
		worldEvent = worldEvent,
		codex_bonus = 0,
	})
end

return CombatPipeline
