--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local ProfileFactory = ImportShared("ProfileFactory")

local CombineService = {}

function CombineService.combine(profile: any, ids: any, ctx: any): any
	if type(ids) ~= "table" then
		return { ok = false, reason = "bad_request" }
	end
	local seen: { [string]: boolean } = {}
	local pets = {}
	for _, id in ids do
		if type(id) ~= "string" or seen[id] then
			return { ok = false, reason = "bad_request" }
		end
		seen[id] = true
		local pet = ProfileFactory.findPet(profile, id)
		if pet == nil then
			return { ok = false, reason = "missing_pet" }
		end
		table.insert(pets, pet)
	end
	if #pets ~= 4 then
		return { ok = false, reason = "need_four" }
	end

	local rule = nil
	for _, candidate in ctx.rules.list do
		if Gate.row(ctx.flags, candidate) and candidate.count == #pets then
			local qualitiesOk = true
			for _, pet in pets do
				if table.find(candidate.from_quality, pet.quality_mutation) == nil then
					qualitiesOk = false
				end
			end
			if qualitiesOk then
				rule = candidate
				break
			end
		end
	end
	if rule == nil then
		return { ok = false, reason = "no_rule" }
	end

	local toQuality = ctx.qualities.byId[rule.to_quality]
	if toQuality == nil or not Gate.row(ctx.flags, toQuality) then
		return { ok = false, reason = "quality_locked" }
	end

	local petId = pets[1].pet_id
	local element = pets[1].element_mutation
	for _, pet in pets do
		local template = ctx.pets.byId[pet.pet_id]
		if template == nil or template.reserved == true or not Gate.row(ctx.flags, template) then
			return { ok = false, reason = "pet_disabled" }
		end
		if rule.require_same_pet_id and pet.pet_id ~= petId then
			return { ok = false, reason = "pet_mismatch" }
		end
		if rule.require_same_element and pet.element_mutation ~= element then
			return { ok = false, reason = "element_mismatch" }
		end
		if rule.require_max_level and pet.level < ctx.constants.MAX_LEVEL then
			return { ok = false, reason = "level_too_low" }
		end
	end

	for _, pet in pets do
		ProfileFactory.removePet(profile, pet.instance_id)
	end
	local created = ProfileFactory.addPet(profile, {
		pet_id = petId,
		quality_mutation = rule.to_quality,
		element_mutation = element,
		level = 1,
	})
	profile.stats.combines += 1
	return {
		ok = true,
		pet = created,
		rule_id = rule.id,
	}
end

return CombineService
