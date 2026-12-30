--!strict

local function sibling(name: string): any
	if script ~= nil then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end

local DisplaySlots = sibling("DisplaySlots")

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
		size_pity = 0,
		seq = 1,
		log = {},
		hatchSeq = 0,
		hatchReceipts = {},
		flags = {
			base_first_discount_used = false,
			trait_first_discount_used = false,
			pvp_allow_be_stolen = false,
			pvp_participate = false,
			kids_mode = false,
			unlock_steal_pve = false, -- M3: Z5/Z6 placeholder unlock (real gate = later)
			steal_guide_seen = false, -- M3: one-shot skippable guide
		},
		base_level = 1,
		equipped_base_skin = "BaseSkin_Default", -- E-SHIELD-SKIN-01 (server-written)
		best_wave = 0,
		display_slots = {},
		incubator = { slots = {}, slot_count = 2 },
		carrying_egg = nil, -- M1: { egg_id, stolen_at } while carrying a guard egg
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
	local sizeTier = spec.size_tier
	if type(sizeTier) ~= "number" then
		sizeTier = 2 -- SizeTiers.DEFAULT_ID mid; EggService overwrites on hatch
	end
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
		size_tier = sizeTier,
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
			DisplaySlots.release(profile, instanceId)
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

function ProfileFactory.beginCombatLog(profile: any)
	profile.combatLog = {}
end

function ProfileFactory.pushCombatLog(profile: any, line: string)
	ProfileFactory.pushLog(profile, line)
	if type(profile.combatLog) ~= "table" then
		profile.combatLog = {}
	end
	table.insert(profile.combatLog, line)
	while #profile.combatLog > 12 do
		table.remove(profile.combatLog, 1)
	end
end

-- Session-only hatch receipts (not saved). Each handled HatchEgg (success,
-- business fail, or rate-limit fail) gets a unique seq (result order) and,
-- when the client sent a valid one, a requestId (client-cycle correlation).
-- seq is not request identity. The ring is bounded: dropped receipts are
-- gone and are not reconstructed.
ProfileFactory.HATCH_RECEIPT_CAP = 32
ProfileFactory.HATCH_REQUEST_ID_MAX = 32

-- Untrusted correlation token only. Never used for prices, rewards, or
-- whether a hatch is processed. Invalid values are dropped, not defaulted
-- into a guessed identity.
function ProfileFactory.sanitizeHatchRequestId(value: any): string?
	local text: string? = nil
	if type(value) == "string" then
		text = value
	elseif type(value) == "number" and value == value and value >= 0 and value % 1 == 0 then
		text = tostring(value)
	else
		return nil
	end
	if #text == 0 or #text > ProfileFactory.HATCH_REQUEST_ID_MAX then
		return nil
	end
	if string.match(text, "^[%w_%-]+$") == nil then
		return nil
	end
	return text
end

function ProfileFactory.ensureHatchResults(profile: any)
	if type(profile.hatchSeq) ~= "number" then
		profile.hatchSeq = 0
	end
	if type(profile.hatchReceipts) ~= "table" then
		profile.hatchReceipts = {}
	end
	if type(profile.log) ~= "table" then
		profile.log = {}
	end
end

function ProfileFactory.appendHatchResult(profile: any, kind: string, line: string, requestId: any)
	ProfileFactory.ensureHatchResults(profile)
	ProfileFactory.pushLog(profile, line)
	profile.hatchSeq += 1
	local receipt: any = { seq = profile.hatchSeq, kind = kind, line = line }
	local id = ProfileFactory.sanitizeHatchRequestId(requestId)
	if id ~= nil then
		receipt.requestId = id
	end
	table.insert(profile.hatchReceipts, receipt)
	while #profile.hatchReceipts > ProfileFactory.HATCH_RECEIPT_CAP do
		table.remove(profile.hatchReceipts, 1)
	end
end

function ProfileFactory.tryLevel(profile: any, instanceId: string, constants: any, rarity: string?): (boolean, string)
	local pet = ProfileFactory.findPet(profile, instanceId)
	if not pet then
		return false, "missing_pet"
	end
	if pet.level >= constants.MAX_LEVEL then
		return false, "max_level"
	end
	local quote = constants.upgradeCost
	if type(quote) ~= "function" then
		error("upgrade cost must come from the upgrade csv")
	end
	local cost = quote(pet.level + 1, rarity)
	if profile.coins < cost then
		return false, "not_enough_coins"
	end
	profile.coins -= cost
	pet.level += 1
	ProfileFactory.pushLog(profile, string.format("升级到 %d 级（-%d 金币）", pet.level, cost))
	return true, "ok"
end

return ProfileFactory
