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
local GemTraits = ImportShared("GemTraits")

local CombatPipeline = {}

local RANGED_CLASSES = { Ranged = true, RangedAoE = true, RangedLong = true }
local MELEE_RANGE_CAP = 10

local function attackRange(pet: any, rogue: any): number
	local reach = pet.attack_range
	if type(reach) ~= "number" then
		error("pet " .. tostring(pet.id) .. " has no attack_range")
	end
	-- 远眺 range_add is ranged-only. Melee never takes it, and never exceeds 10.
	if pet.range_class == "Melee" then
		if reach > MELEE_RANGE_CAP then
			return MELEE_RANGE_CAP
		end
		return reach
	end
	local bonus = if type(rogue) == "table" then rogue.range_add or 0 else 0
	if type(bonus) ~= "number" or bonus == 0 then
		return reach
	end
	if RANGED_CLASSES[pet.range_class] ~= true then
		error("pet " .. tostring(pet.id) .. " range_add requires a ranged range_class")
	end
	return reach + bonus
end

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
	local growth = constants.LEVEL_GROWTH_MULT
	if type(growth) ~= "number" or growth <= 0 then
		error("LEVEL_GROWTH_MULT must come from the growth CSV")
	end
	local damage = pet.base_atk * (growth ^ (level - 1))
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
	local traits = input.gemTraits or {}
	local chosenMorph = nil
	local morphConflict = false
	local appliedGems = {}
	for _, gem in input.gems do
		if Gate.row(flags, gem) then
			table.insert(appliedGems, gem.id)
			if gem.stats then
				gemAtk += gem.stats.atk_percent or 0
				burn += gem.stats.burn_flat or 0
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
	-- Same-kind haste takes the best gem (no stacking), floored at cdr_min_cooldown_beats.
	local gemCdr = GemTraits.bestCooldownMult(input.gems)
	if gemCdr ~= nil then
		cooldown = GemTraits.floorCooldown(pet.base_cooldown, cooldown * gemCdr, traits, constants.MATCH_TICK)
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
	local hit: any = {
		mode = sourceHit.mode,
		aoe_factor = (sourceHit.aoe_factor or 1) + (rogue.aoe_bonus or 0),
		pierce_count = sourceHit.pierce_count or 1,
		summon_factor = (sourceHit.summon_factor or 0) + (rogue.summon_bonus or 0),
		support_heal = sourceHit.support_heal or 0,
		slow_mul = sourceHit.slow_mul or 1,
		slow_time = sourceHit.slow_time or 0,
		tank_bonus = sourceHit.tank_bonus or 0,
	}
	-- Morph rules write the attack shape. They never touch target choice.
	if chosenMorph and chosenMorph.rules then
		local rules = chosenMorph.rules
		if rules.pierce_extra ~= nil then
			local cap = traits.pierce_max_extra or rules.pierce_extra
			hit.mode = "pierce"
			hit.pierce_count = math.max(hit.pierce_count, 1 + math.min(rules.pierce_extra, cap))
		end
		if rules.aoe_factor ~= nil then
			hit.mode = "aoe"
			hit.aoe_factor = rules.aoe_factor + (rogue.aoe_bonus or 0)
			hit.aoe_radius = rules.aoe_radius_studs or traits.aoe_radius_studs
		end
		if rules.pellets ~= nil then
			hit.pellets = rules.pellets
		end
	end
	-- Heal and warp exist only when the gem is socketed. Heal takes the best source.
	local gemHeal = GemTraits.baseHeal(input.gems, traits)
	if gemHeal > hit.support_heal then
		hit.support_heal = gemHeal
	end
	hit.warp = GemTraits.warpOf(input.gems, traits)
	-- Separate hit-stage multiplier; the crit track above is untouched.
	hit.execute = GemTraits.executeOf(input.gems, traits)
	if hit.slow_mul < 1 then
		hit.slow_mul = math.clamp(hit.slow_mul - (rogue.slow_bonus or 0), 0.15, 1)
	end
	if hit.tank_bonus > 0 then
		damage *= (1 + hit.tank_bonus)
	end

	return {
		damage = damage,
		range = attackRange(pet, rogue),
		cooldown = cooldown,
		projectile = projectile,
		vfx = vfx,
		element = elementId,
		passive = passive,
		fusion_id = fusionId,
		hit = hit,
		burn_flat = burn,
		-- Display-only tag (CM transitional crit marker); never feeds damage.
		crit_active = (rogue.crit_chance or 0) > 0,
		morph_conflict = morphConflict,
		event_traits_ignored = #(instance.event_traits or {}) > 0,
		steps = steps,
	}
end

function CombatPipeline.forInstance(
	profile: any,
	instance: any,
	bundle: any,
	targetElement: string,
	rogue: any,
	worldEvent: any
): any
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
		gemTraits = bundle.gems.traits,
		flags = bundle.flags,
		constants = bundle.constants,
		targetElement = targetElement,
		rogue = rogue,
		worldEvent = worldEvent,
		codex_bonus = 0,
	})
end

return CombatPipeline
