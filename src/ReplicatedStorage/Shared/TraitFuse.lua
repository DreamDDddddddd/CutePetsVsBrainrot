--!strict
-- E-TRAIT-FUSE-01: pure view model for the "特点融合" tab (client + lune tests; no `game`).
-- Path B only: 1 pet + 1 explicit trait material. Nothing here touches 4合1 or eggs.
-- Rule D: a different trait overwrites the old one (warned, paid, no refund); the same trait is refused.

local TraitFuse = {}

-- Fuse drawer tabs. One button, one meaning: the two paths never share a control.
TraitFuse.TABS = { { "trait", "特点融合" }, { "combine", "4合1" } }

-- TF-13 / G-09: deterministic path must never carry these.
TraitFuse.FORBIDDEN = { "保证", "必出", "再抽必中", "运气爆棚" }

function TraitFuse.warningText(oldName: string): string
	return "会换掉原来的" .. oldName .. "，不能撤销"
end

function TraitFuse.sameText(name: string): string
	return "已经是" .. name
end

function TraitFuse.payText(quote: any): string
	return string.format("实付 %d 金币%s", quote.payPrice, if quote.usingDiscount then "（首次优惠）" else "")
end

-- E-TRAIT-FUSE-02: branch label on the existing confirm card (no old trait = add, else replace).
function TraitFuse.branchText(hasOld: boolean): string
	return if hasOld then "更换特点" else "添加特点"
end

-- Material cost reads the quote (Constants.TRAIT_FUSE_MATERIALS), never a hard-coded count.
function TraitFuse.costText(quote: any): string
	return string.format("消耗 %d 料", quote.materialCost)
end

local function findPet(state: any, petId: string?): any
	if petId == nil then
		return nil
	end
	for _, pet in state.pets do
		if pet.instanceId == petId then
			return pet
		end
	end
	return nil
end

-- Capture materials that can become a trait, with per-pet state.
function TraitFuse.options(state: any, pet: any, materialId: string?): { any }
	local out = {}
	for _, stack in state.materials do
		if stack.kind == "capture" and stack.count > 0 and stack.traitName ~= nil then
			local same = pet ~= nil and pet.fusionTag ~= nil and pet.fusionTag == stack.tag
			table.insert(out, {
				materialId = stack.id,
				text = if same
					then string.format(
						"%s ×%d · %s",
						stack.traitName,
						stack.count,
						TraitFuse.sameText(stack.traitName)
					)
					else string.format("%s ×%d（%s）", stack.traitName, stack.count, stack.displayName),
				traitName = stack.traitName,
				tag = stack.tag,
				enabled = pet ~= nil and not same,
				same = same,
				selected = stack.id == materialId,
			})
		end
	end
	return out
end

-- confirming is honoured only while the pick is still valid; any change upstream closes it.
function TraitFuse.view(state: any, petId: string?, materialId: string?, confirming: boolean): any
	local pet = findPet(state, petId)
	local view: any = {
		petText = if pet ~= nil then "选中：" .. pet.displayName else "未选宠物（在「宠物」里点选）",
		options = TraitFuse.options(state, pet, materialId),
		compare = nil,
		warning = nil,
		blocked = nil,
		canOpenConfirm = false,
		confirmOpen = false,
		payText = nil,
		payPrice = nil,
		branch = nil,
		branchText = nil,
		costText = nil,
	}
	if pet == nil then
		view.blocked = "先选一只宠物"
		return view
	end
	if materialId == nil then
		view.blocked = "再选一个特点素材"
		return view
	end
	local pick = nil
	for _, option in view.options do
		if option.materialId == materialId then
			pick = option
		end
	end
	if pick == nil then
		view.blocked = "这个素材不能用"
		return view
	end
	local oldName = pet.fusionTraitName
	if pick.same then
		view.compare = TraitFuse.sameText(pick.traitName)
		view.blocked = view.compare
		return view
	end
	view.compare = if oldName ~= nil
		then string.format("现有：%s → 新：%s", oldName, pick.traitName)
		else "新特点：" .. pick.traitName
	local quote = state.traitFuseQuote
	view.payPrice = quote.payPrice
	view.payText = TraitFuse.payText(quote)
	view.branch = if oldName ~= nil then "replace" else "add"
	view.branchText = TraitFuse.branchText(oldName ~= nil)
	view.costText = TraitFuse.costText(quote)
	if oldName ~= nil then
		view.warning = TraitFuse.warningText(oldName)
	end
	if state.coins < quote.payPrice then
		view.blocked = "金币不够"
		return view
	end
	view.canOpenConfirm = true
	view.confirmOpen = confirming
	return view
end

return TraitFuse
