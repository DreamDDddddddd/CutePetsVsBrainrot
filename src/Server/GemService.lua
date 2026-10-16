--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local ProfileFactory = ImportShared("ProfileFactory")

local GemService = {}

local function conflicts(gem: any, other: any): boolean
	if gem.morph_id == nil or other.morph_id == nil then
		return false
	end
	if gem.morph_id == other.morph_id then
		return true
	end
	if table.find(gem.exclusive_with, other.morph_id) or table.find(other.exclusive_with, gem.morph_id) then
		return true
	end
	return false
end

function GemService.craft(profile: any, gemId: string, ctx: any): any
	if not Gate.on(ctx.flags, "MVP_GEMS") then
		return { ok = false, reason = "gems_disabled" }
	end
	local gem = ctx.gems.byId[gemId]
	if gem == nil or not Gate.row(ctx.flags, gem) then
		return { ok = false, reason = "gem_disabled" }
	end
	if gem.morph_id ~= nil and not Gate.on(ctx.flags, "MVP_GEM_MORPHS") then
		return { ok = false, reason = "morphs_disabled" }
	end
	for _, cost in gem.craft_cost do
		if ProfileFactory.countMaterial(profile, cost.id) < cost.count then
			return { ok = false, reason = "not_enough_mats" }
		end
	end
	for _, cost in gem.craft_cost do
		ProfileFactory.consumeMaterial(profile, cost.id, cost.count)
	end
	local instance = ProfileFactory.addGem(profile, gemId)
	return { ok = true, gem = instance }
end

function GemService.reroll(_profile: any, _gemInstanceId: string, ctx: any): any
	if not Gate.on(ctx.flags, "MVP_GEM_REROLL") then
		return { ok = false, reason = "reroll_disabled" }
	end
	return { ok = false, reason = "reroll_unconfigured" }
end

function GemService.socket(profile: any, petInstanceId: string, gemInstanceId: string, ctx: any): any
	if not Gate.on(ctx.flags, "MVP_GEMS") then
		return { ok = false, reason = "gems_disabled" }
	end
	local pet = ProfileFactory.findPet(profile, petInstanceId)
	local gemInst = ProfileFactory.findGem(profile, gemInstanceId)
	if pet == nil or gemInst == nil then
		return { ok = false, reason = "missing_gem" }
	end
	local gem = ctx.gems.byId[gemInst.gem_id]
	if gem == nil or not Gate.row(ctx.flags, gem) then
		return { ok = false, reason = "gem_disabled" }
	end
	for slot, socketedId in pet.sockets do
		if socketedId ~= gemInstanceId then
			local otherInst = ProfileFactory.findGem(profile, socketedId)
			if otherInst and slot ~= gem.slot then
				local other = ctx.gems.byId[otherInst.gem_id]
				if other and conflicts(gem, other) then
					return { ok = false, reason = "exclusive" }
				end
			end
		end
	end
	for _, otherPet in profile.pets do
		local clearSlots = {}
		for slot, socketed in otherPet.sockets do
			if socketed == gemInstanceId then
				table.insert(clearSlots, slot)
			end
		end
		for _, slot in clearSlots do
			otherPet.sockets[slot] = nil
		end
	end
	pet.sockets[gem.slot] = gemInstanceId
	return { ok = true, slot = gem.slot }
end

function GemService.unsocket(profile: any, petInstanceId: string, gemInstanceId: string): any
	local pet = ProfileFactory.findPet(profile, petInstanceId)
	if pet == nil then
		return { ok = false, reason = "missing_pet" }
	end
	local cleared = false
	for slot, socketed in pet.sockets do
		if socketed == gemInstanceId then
			pet.sockets[slot] = nil
			cleared = true
		end
	end
	if not cleared then
		return { ok = false, reason = "not_socketed" }
	end
	return { ok = true }
end

return GemService
