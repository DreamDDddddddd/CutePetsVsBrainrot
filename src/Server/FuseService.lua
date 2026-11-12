--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Economy = ImportShared("Economy")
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
		if
			recipe.generation == generation
			and recipe.brainrot_tag == tag
			and petOk
			and genOk
			and Gate.row(ctx.flags, recipe)
		then
			return recipe
		end
	end
	return nil
end

-- E-TRAIT-FUSE-01. One pet + an explicit capture material (= the chosen trait).
--   no old trait   -> write fusion_id
--   other trait    -> rule D: overwrite fusion_id (still generation 1, never gen2, no unfuse refund)
--   same trait     -> refused as "same_trait" before anything is charged
-- Every check runs before the first write, so a refusal leaves coins / materials / pet untouched.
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
	if materialId == nil then
		return { ok = false, reason = "material_required" }
	end
	local stack = ProfileFactory.findMaterial(profile, materialId)
	if stack == nil or stack.count < 1 or stack.kind ~= "capture" then
		return { ok = false, reason = "missing_material" }
	end

	local recipe = recipeFor(ctx, pet, stack.tag, 1, pet.fusion_generation or 0)
	if recipe == nil then
		return { ok = false, reason = "no_recipe" }
	end

	local old = if pet.fusion_id ~= nil then ctx.fusions.byId[pet.fusion_id] else nil
	if old ~= nil and old.brainrot_tag == recipe.brainrot_tag then
		return { ok = false, reason = "same_trait" }
	end

	Economy.ensureFlags(profile)
	local quote = Economy.traitFuseQuote(profile, ctx.constants)
	if stack.count < quote.materialCost then
		return { ok = false, reason = "missing_material" }
	end
	if profile.coins < quote.payPrice then
		return { ok = false, reason = "not_enough_coins" }
	end

	if not ProfileFactory.consumeMaterial(profile, stack.id, quote.materialCost) then
		return { ok = false, reason = "missing_material" }
	end
	profile.coins -= quote.payPrice
	if quote.usingDiscount then
		profile.flags.trait_first_discount_used = true
	end
	pet.fusion_id = recipe.id
	pet.fusion_generation = recipe.generation
	profile.stats.fuses += 1
	return {
		ok = true,
		fusion_id = recipe.id,
		generation = recipe.generation,
		trait_name = recipe.trait_name,
		replaced = if old ~= nil then old.trait_name else nil,
		paid = quote.payPrice,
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
