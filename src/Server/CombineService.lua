--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local ProfileFactory = ImportShared("ProfileFactory")
local CombineRules = ImportShared("CombineRules")

local CombineService = {}

function CombineService.combine(profile: any, ids: any, ctx: any): any
	local pets, collectReason = CombineRules.collectPets(profile, ids)
	if pets == nil then
		return { ok = false, reason = collectReason }
	end

	local judged = CombineRules.evaluate(pets, ctx)
	if judged.ok ~= true then
		return judged
	end
	local rule = judged.rule
	local petId = pets[1].pet_id
	local element = pets[1].element_mutation

	local outLevel = 1
	for _, pet in pets do
		outLevel = math.max(outLevel, pet.level)
	end
	for _, pet in pets do
		ProfileFactory.removePet(profile, pet.instance_id)
	end
	local created = ProfileFactory.addPet(profile, {
		pet_id = petId,
		quality_mutation = rule.to_quality,
		element_mutation = element,
		level = outLevel,
	})
	profile.stats.combines += 1
	return {
		ok = true,
		pet = created,
		rule_id = rule.id,
	}
end

return CombineService
