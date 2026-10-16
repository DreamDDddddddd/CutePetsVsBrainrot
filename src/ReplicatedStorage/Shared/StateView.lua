--!strict

local function rowLive(flags: { [string]: any }, row: any): boolean
	if type(row) ~= "table" or row.enabled == false then
		return false
	end
	if row.flag ~= nil and flags[row.flag] ~= true then
		return false
	end
	return true
end

local function materialCount(profile: any, materialId: string): number
	for _, stack in profile.materials do
		if stack.id == materialId then
			return stack.count
		end
	end
	return 0
end

local StateView = {}

function StateView.build(profile: any, bundle: any, matchState: any, studio: boolean): any
	local flags = bundle.flags
	local pets = {}
	for _, instance in profile.pets do
		local template = bundle.pets.byId[instance.pet_id]
		local element = bundle.elements.byId[instance.element_mutation]
		local quality = bundle.qualities.byId[instance.quality_mutation]
		local fusion = if instance.fusion_id then bundle.fusions.byId[instance.fusion_id] else nil
		local sockets = {}
		for _, slot in bundle.constants.SOCKET_SLOTS do
			local gemInstanceId = instance.sockets[slot]
			local label = "空"
			if gemInstanceId then
				for _, gemInst in profile.gems do
					if gemInst.instance_id == gemInstanceId then
						local gem = bundle.gems.byId[gemInst.gem_id]
						label = if gem then gem.display_name else gemInst.gem_id
					end
				end
			end
			sockets[slot] = label
		end
		table.insert(pets, {
			instanceId = instance.instance_id,
			petId = instance.pet_id,
			displayName = if template then template.display_name else instance.pet_id,
			displayNameEn = if template then template.display_name_en else "",
			rarity = instance.quality_mutation and template and template.rarity or "",
			role = if template then template.role else "",
			quality = instance.quality_mutation,
			qualityName = if quality then quality.display_name else instance.quality_mutation,
			element = instance.element_mutation,
			elementName = if element then element.display_name else instance.element_mutation,
			level = instance.level,
			maxLevel = bundle.constants.MAX_LEVEL,
			fusionId = instance.fusion_id,
			fusionName = if fusion then fusion.passive else nil,
			sockets = sockets,
		})
	end

	local materials = {}
	for _, stack in profile.materials do
		local catalog = bundle.materials.byId[stack.id]
		table.insert(materials, {
			id = stack.id,
			count = stack.count,
			kind = stack.kind,
			tag = stack.tag,
			displayName = stack.display_name or (if catalog then catalog.display_name else stack.id),
		})
	end

	local gems = {}
	for _, gemInst in profile.gems do
		local gem = bundle.gems.byId[gemInst.gem_id]
		table.insert(gems, {
			instanceId = gemInst.instance_id,
			gemId = gemInst.gem_id,
			displayName = if gem then gem.display_name else gemInst.gem_id,
			slot = if gem then gem.slot else "",
		})
	end

	local craft = {}
	if flags.MVP_GEMS == true then
		for _, gem in bundle.gems.list do
			if rowLive(flags, gem) then
				local affordable = true
				local costText = {}
				for _, cost in gem.craft_cost do
					local have = materialCount(profile, cost.id)
					if have < cost.count then
						affordable = false
					end
					table.insert(costText, tostring(cost.count))
				end
				table.insert(craft, {
					gemId = gem.id,
					displayName = gem.display_name,
					cost = table.concat(costText, "+"),
					affordable = affordable,
				})
			end
		end
	end

	local pityRow = bundle.eggPools.byId.starter.pity
	local vip = bundle.products.byId.vip
	local hint = "开始草地关隘，或继续养成。"
	if matchState and matchState.active and matchState.status == "rogue" then
		hint = "选一张本局强化。"
	elseif matchState and matchState.active then
		hint = "防守进行中。"
	elseif profile.egg_tokens >= bundle.eggPools.byId.starter.cost.amount then
		hint = "可以抽日常蛋，也可以直接开打。"
	end

	return {
		coins = profile.coins,
		eggTokens = profile.egg_tokens,
		vip = profile.vip == true,
		vipConfigured = vip ~= nil and vip.roblox_gamepass_id ~= 0,
		maxLevel = bundle.constants.MAX_LEVEL,
		levelCostFactor = bundle.constants.LEVEL_COST_FACTOR,
		hint = hint,
		log = profile.log,
		pets = pets,
		materials = materials,
		gems = gems,
		craft = craft,
		pity = {
			pulls = profile.pity.starter or 0,
			start = pityRow.rare_plus_start,
			ceiling = pityRow.rare_plus_ceiling,
		},
		match = matchState,
		studio = studio,
	}
end

return StateView
