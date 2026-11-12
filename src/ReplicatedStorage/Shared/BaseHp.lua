--!strict
-- Match base HP = sum of deployed pets' runtime HP, captured at match start.
-- Templates have no HP column. Each instance HP is derived like CombatPipeline
-- attack growth: unit * growth^(level-1) * quality.stat_multiplier
-- * rarity_hp_mult * (1 + weight_k * weight_norm) (E-BASE-03 placeholder).
-- Never reads RARITY_UPGRADE_MULT or any size/scale field.
-- Unit PET_HP_UNIT=80 matches E-BASE-02 placeholder (6 Common → 480).
-- Forbidden: deployed_count * Constants.BASE_HP (160).
-- Current HP carries across waves. beginWave does not refill to max.

local BaseHp = {}

-- Placeholder unit HP for one L1 Normal pet (design E-BASE-02: 6×80=480).
BaseHp.PET_HP_UNIT = 80

function BaseHp.petHp(instance: any, template: any, bundle: any): number
	local constants = bundle.constants
	local qualities = bundle.qualities
	local level = 1
	if type(instance) == "table" and type(instance.level) == "number" and instance.level > 0 then
		level = instance.level
	end
	local growth = constants.LEVEL_GROWTH_MULT
	local qualityMult = 1
	if type(instance) == "table" and type(instance.quality_mutation) == "string" and qualities and qualities.byId then
		local quality = qualities.byId[instance.quality_mutation]
		if quality and type(quality.stat_multiplier) == "number" then
			qualityMult = quality.stat_multiplier
		elseif qualities.byId.Normal and type(qualities.byId.Normal.stat_multiplier) == "number" then
			qualityMult = qualities.byId.Normal.stat_multiplier
		end
	end
	-- E-BASE-03 placeholder multipliers; missing tables fall back to 1.0 / k=0.
	local rarityMult = 1
	local rarityTable = bundle.rarityHpMult
	if type(template) == "table" and rarityTable and rarityTable.byId then
		local row = rarityTable.byId[template.rarity]
		if row and type(row.rarity_mult) == "number" then
			rarityMult = row.rarity_mult
		end
	end
	local weightNorm = 0
	if type(instance) == "table" and type(instance.weight_norm) == "number" then
		weightNorm = instance.weight_norm
	elseif type(template) == "table" and type(template.weight_norm) == "number" then
		weightNorm = template.weight_norm
	end
	weightNorm = math.clamp(weightNorm, 0, 1)
	local weightK = 0
	local weightTable = bundle.weightHp
	if weightTable and type(weightTable.weight_k) == "number" and weightTable.weight_k >= 0 then
		weightK = weightTable.weight_k
	end
	local raw = BaseHp.PET_HP_UNIT * (growth ^ (level - 1)) * qualityMult * rarityMult * (1 + weightK * weightNorm)
	return math.max(1, math.floor(raw + 0.5))
end

function BaseHp.total(squad: { any }, bundle: any): number
	local pets = bundle.pets
	local sum = 0
	for _, instance in squad do
		local template = nil
		if pets and pets.byId and type(instance.pet_id) == "string" then
			template = pets.byId[instance.pet_id]
		end
		sum += BaseHp.petHp(instance, template, bundle)
	end
	return sum
end

function BaseHp.beginWave(currentHp: number, _waveIndex: number): number
	return currentHp
end

return BaseHp
