--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local ProfileFactory = ImportShared("ProfileFactory")

local FuseService = {}

local function recipeFor(ctx: any, pet: any, tag: string?, generation: number, currentGen: number): any
	if tag == nil then
		return nil
	end
	for _, recipe in ctx.fusions.list do
		local petOk = recipe.pet_id == "*" or recipe.pet_id == pet.pet_id
		local genOk = recipe.requires_generation == nil or recipe.requires_generation == currentGen
		if recipe.generation == generation and recipe.brainrot_tag == tag and petOk and genOk and Gate.row(ctx.flags, recipe) then
			return recipe
		end
	end
	return nil
end

function FuseService.fuse(profile: any, instanceId: string, materialId: string?, ctx: any): any
	if not Gate.on(ctx.flags, "MVP_FUSE_SINGLE") then
		return { ok = false, reason = "fuse_disabled" }
	end
	local pet = ProfileFactory.findPet(profile, instanceId)
	if pet == nil then
		return { ok = false, reason = "missing_pet" }
	end
	local template = ctx.pets.byId[pet.pet_id]
	if template == nil or not Gate.row(ctx.flags, template) then
		return { ok = false, reason = "pet_disabled" }
	end

	local currentGen = pet.fusion_generation or 0
	local targetGen = 1
	if currentGen >= 1 then
		if not Gate.on(ctx.flags, "MVP_FUSE_SECOND") then
			return { ok = false, reason = "second_fuse_locked" }
		end
		targetGen = currentGen + 1
	end

	local stack = nil
	if materialId ~= nil then
		stack = ProfileFactory.findMaterial(profile, materialId)
	else
		for _, candidate in profile.materials do
			if candidate.kind == "capture" and candidate.count > 0 and recipeFor(ctx, pet, candidate.tag, targetGen, currentGen) then
				stack = candidate
				break
			end
		end
	end
	if stack == nil or stack.count < 1 or stack.kind ~= "capture" then
		return { ok = false, reason = "missing_material" }
	end

	local recipe = recipeFor(ctx, pet, stack.tag, targetGen, currentGen)
	if recipe == nil then
		return { ok = false, reason = "no_recipe" }
	end

	if not ProfileFactory.consumeMaterial(profile, stack.id, 1) then
		return { ok = false, reason = "missing_material" }
	end
	pet.fusion_id = recipe.id
	pet.fusion_generation = recipe.generation
	profile.stats.fuses += 1
	return {
		ok = true,
		fusion_id = recipe.id,
		generation = recipe.generation,
	}
end

function FuseService.unfuse(profile: any, instanceId: string): any
	local pet = ProfileFactory.findPet(profile, instanceId)
	if pet == nil or pet.fusion_id == nil then
		return { ok = false, reason = "not_fused" }
	end
	pet.fusion_id = nil
	pet.fusion_generation = 0
	ProfileFactory.addMaterial(profile, {
		id = "mat_dust",
		count = 1,
		kind = "mat",
		display_name = "融合粉尘",
	})
	return { ok = true }
end

function FuseService.codexAttackBonus(flags: { [string]: any }): number
	if flags.MVP_FUSE_CODEX ~= true then
		return 0
	end
	return 0
end

return FuseService
