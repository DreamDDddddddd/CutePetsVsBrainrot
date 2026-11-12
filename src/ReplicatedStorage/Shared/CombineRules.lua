--!strict
-- Shared 4-in-1 rule checks used by CombineService.combine and by
-- CollectionFeedback eligibility. Reads require_max_level / costs from the
-- live rule rows; does not invent a max-level filter or a price.

local Gate
if script ~= nil then
	Gate = require(script.Parent.Gate)
else
	Gate = require("./Gate")
end

local CombineRules = {}

local function petsOf(ids: { any }, findPet: (string) -> any): ({ any }?, string?)
	if type(ids) ~= "table" then
		return nil, "bad_request"
	end
	local seen: { [string]: boolean } = {}
	local pets = {}
	for _, id in ids do
		if type(id) ~= "string" or seen[id] then
			return nil, "bad_request"
		end
		seen[id] = true
		local pet = findPet(id)
		if pet == nil then
			return nil, "missing_pet"
		end
		table.insert(pets, pet)
	end
	if #pets ~= 4 then
		return nil, "need_four"
	end
	return pets, nil
end

function CombineRules.evaluate(pets: { any }, ctx: any): any
	if type(pets) ~= "table" or #pets ~= 4 then
		return { ok = false, reason = "need_four" }
	end
	if type(ctx) ~= "table" or type(ctx.rules) ~= "table" then
		return { ok = false, reason = "no_rule" }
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

	local toQuality = ctx.qualities and ctx.qualities.byId and ctx.qualities.byId[rule.to_quality]
	if toQuality == nil or not Gate.row(ctx.flags, toQuality) then
		return { ok = false, reason = "quality_locked" }
	end

	local petId = pets[1].pet_id
	local element = pets[1].element_mutation
	for _, pet in pets do
		local template = ctx.pets and ctx.pets.byId and ctx.pets.byId[pet.pet_id]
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
	return { ok = true, rule = rule }
end

function CombineRules.collectPets(profile: any, ids: any): ({ any }?, string?)
	local ProfileFind = nil
	local function findPet(id: string): any
		if type(profile) ~= "table" or type(profile.pets) ~= "table" then
			return nil
		end
		for _, pet in profile.pets do
			if pet.instance_id == id then
				return pet
			end
		end
		return nil
	end
	-- keep the local unused-binding quiet in later lint
	ProfileFind = findPet
	return petsOf(ids, ProfileFind)
end

function CombineRules.findReady(profile: any, ctx: any): { any }
	local ready = {}
	if type(profile) ~= "table" or type(profile.pets) ~= "table" or type(ctx) ~= "table" or type(ctx.rules) ~= "table" then
		return ready
	end
	if type(ctx.rules.list) ~= "table" then
		return ready
	end
	for _, rule in ctx.rules.list do
		if Gate.row(ctx.flags, rule) and (rule.count == nil or rule.count == 4) then
			local buckets: { [string]: { any } } = {}
			for _, pet in profile.pets do
				if table.find(rule.from_quality, pet.quality_mutation) ~= nil then
					if not (rule.require_max_level and pet.level < (ctx.constants and ctx.constants.MAX_LEVEL or 0)) then
						local petKey = if rule.require_same_pet_id then tostring(pet.pet_id) else "*"
						local elementKey = if rule.require_same_element then tostring(pet.element_mutation) else "*"
						local key = petKey .. "\0" .. elementKey
						if buckets[key] == nil then
							buckets[key] = {}
						end
						table.insert(buckets[key], pet)
					end
				end
			end
			for _, group in buckets do
				if #group >= 4 then
					local sample = { group[1], group[2], group[3], group[4] }
					local judged = CombineRules.evaluate(sample, ctx)
					if judged.ok == true then
						local template = ctx.pets and ctx.pets.byId and ctx.pets.byId[group[1].pet_id]
						local ids = {}
						for index = 1, 4 do
							table.insert(ids, group[index].instance_id)
						end
						table.insert(ready, {
							fingerprint = string.format(
								"combine:%s:%s:%s",
								tostring(rule.id),
								tostring(group[1].pet_id),
								tostring(group[1].element_mutation)
							),
							ruleId = rule.id,
							petId = group[1].pet_id,
							element = group[1].element_mutation,
							displayName = if template then template.display_name else group[1].pet_id,
							ids = ids,
						})
					end
				end
			end
		end
	end
	return ready
end

return CombineRules
