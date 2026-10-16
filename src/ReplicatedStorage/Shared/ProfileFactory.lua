--!strict

local ProfileFactory = {}

function ProfileFactory.new(constants: any): any
	return {
		coins = constants.STARTER_COINS,
		egg_tokens = constants.STARTER_TOKENS,
		vip = false,
		pets = {},
		materials = {},
		gems = {},
		pity = {},
		seq = 1,
		log = {},
		stats = {
			matches = 0,
			hatches = 0,
			fuses = 0,
			combines = 0,
		},
	}
end

function ProfileFactory.nextId(profile: any, prefix: string): string
	local id = prefix .. tostring(profile.seq)
	profile.seq += 1
	return id
end

function ProfileFactory.addPet(profile: any, spec: any): any
	local instance = {
		instance_id = ProfileFactory.nextId(profile, "inst_"),
		pet_id = spec.pet_id,
		quality_mutation = spec.quality_mutation,
		element_mutation = spec.element_mutation,
		event_traits = {},
		equip_slots = {},
		sockets = {},
		fusion_generation = 0,
		level = spec.level or 1,
		xp = 0,
	}
	table.insert(profile.pets, instance)
	return instance
end

function ProfileFactory.addGem(profile: any, gemId: string): any
	local instance = {
		instance_id = ProfileFactory.nextId(profile, "gem_"),
		gem_id = gemId,
	}
	table.insert(profile.gems, instance)
	return instance
end

function ProfileFactory.findPet(profile: any, instanceId: string): any
	for _, pet in profile.pets do
		if pet.instance_id == instanceId then
			return pet
		end
	end
	return nil
end

function ProfileFactory.findGem(profile: any, instanceId: string): any
	for _, gem in profile.gems do
		if gem.instance_id == instanceId then
			return gem
		end
	end
	return nil
end

function ProfileFactory.findMaterial(profile: any, materialId: string): any
	for _, stack in profile.materials do
		if stack.id == materialId then
			return stack
		end
	end
	return nil
end

function ProfileFactory.addMaterial(profile: any, spec: any): any
	local stack = ProfileFactory.findMaterial(profile, spec.id)
	if stack then
		stack.count += spec.count
		return stack
	end
	stack = {
		id = spec.id,
		count = spec.count,
		kind = spec.kind,
		tag = spec.tag,
		display_name = spec.display_name,
	}
	table.insert(profile.materials, stack)
	return stack
end

function ProfileFactory.countMaterial(profile: any, materialId: string): number
	local stack = ProfileFactory.findMaterial(profile, materialId)
	if stack then
		return stack.count
	end
	return 0
end

function ProfileFactory.consumeMaterial(profile: any, materialId: string, count: number): boolean
	local stack = ProfileFactory.findMaterial(profile, materialId)
	if not stack or stack.count < count then
		return false
	end
	stack.count -= count
	if stack.count <= 0 then
		local index = table.find(profile.materials, stack)
		if index then
			table.remove(profile.materials, index)
		end
	end
	return true
end

function ProfileFactory.removePet(profile: any, instanceId: string): any
	for index, pet in profile.pets do
		if pet.instance_id == instanceId then
			table.remove(profile.pets, index)
			return pet
		end
	end
	return nil
end

function ProfileFactory.pushLog(profile: any, line: string)
	table.insert(profile.log, line)
	while #profile.log > 12 do
		table.remove(profile.log, 1)
	end
end

function ProfileFactory.tryLevel(profile: any, instanceId: string, constants: any): (boolean, string)
	local pet = ProfileFactory.findPet(profile, instanceId)
	if not pet then
		return false, "missing_pet"
	end
	if pet.level >= constants.MAX_LEVEL then
		return false, "max_level"
	end
	local cost = constants.LEVEL_COST_FACTOR * pet.level
	if profile.coins < cost then
		return false, "not_enough_coins"
	end
	profile.coins -= cost
	pet.level += 1
	ProfileFactory.pushLog(profile, string.format("升级到 %d 级（-%d 金币）", pet.level, cost))
	return true, "ok"
end

return ProfileFactory
