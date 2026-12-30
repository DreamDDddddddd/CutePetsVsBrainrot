--!strict

local SquadPlan
if script ~= nil then
	SquadPlan = require(script.Parent.SquadPlan)
else
	SquadPlan = require("./SquadPlan")
end

local PaidRandom
if script ~= nil then
	PaidRandom = require(script.Parent.PaidRandom)
else
	PaidRandom = require("./PaidRandom")
end

local GemTraits
if script ~= nil then
	GemTraits = require(script.Parent.GemTraits)
else
	GemTraits = require("./GemTraits")
end

local BaseHp
if script ~= nil then
	BaseHp = require(script.Parent.BaseHp)
else
	BaseHp = require("./BaseHp")
end

local DisplaySlots
if script ~= nil then
	DisplaySlots = require(script.Parent.DisplaySlots)
else
	DisplaySlots = require("./DisplaySlots")
end

local PlayScene
if script ~= nil then
	PlayScene = require(script.Parent.PlayScene)
else
	PlayScene = require("./PlayScene")
end

local ValidationLevel
if script ~= nil then
	ValidationLevel = require(script.Parent.ValidationLevel)
else
	ValidationLevel = require("./ValidationLevel")
end

local ValidationProgress
if script ~= nil then
	ValidationProgress = require(script.Parent.ValidationProgress)
else
	ValidationProgress = require("./ValidationProgress")
end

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

local Economy
if script ~= nil then
	Economy = require(script.Parent.Economy)
else
	Economy = require("./Economy")
end

local Incubator
if script ~= nil then
	Incubator = require(script.Parent.Incubator)
else
	Incubator = require("./Incubator")
end

local CombineRules
if script ~= nil then
	CombineRules = require(script.Parent.CombineRules)
else
	CombineRules = require("./CombineRules")
end

local function copyArray(list: any): any
	if type(list) ~= "table" then
		return {}
	end
	local out = {}
	for key, value in list do
		if type(value) == "table" then
			local row = {}
			for k, x in value do
				row[k] = x
			end
			out[key] = row
		else
			out[key] = value
		end
	end
	return out
end

local StateView = {}

function StateView.build(profile: any, bundle: any, matchState: any, studio: boolean, extra: any?): any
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
			nextLevelCost = if instance.level >= bundle.constants.MAX_LEVEL
				then nil
				else bundle.constants.upgradeCost(instance.level + 1, if template then template.rarity else nil),
			fusionId = instance.fusion_id,
			fusionName = if fusion then fusion.passive else nil,
			fusionTag = if fusion then fusion.brainrot_tag else nil,
			fusionTraitName = if fusion then fusion.trait_name else nil,
			sockets = sockets,
		})
	end

	local materials = {}
	for _, stack in profile.materials do
		local catalog = bundle.materials.byId[stack.id]
		local traitName = nil
		if stack.kind == "capture" and stack.tag ~= nil then
			for _, recipe in bundle.fusions.list do
				if recipe.generation == 1 and recipe.brainrot_tag == stack.tag and rowLive(bundle.flags, recipe) then
					traitName = recipe.trait_name
					break
				end
			end
		end
		table.insert(materials, {
			id = stack.id,
			count = stack.count,
			kind = stack.kind,
			tag = stack.tag,
			traitName = traitName,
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
			desc = if gem then GemTraits.cardText(gem, bundle.gems.traits) else "",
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
					desc = GemTraits.cardText(gem, bundle.gems.traits),
					cost = table.concat(costText, "+"),
					affordable = affordable,
				})
			end
		end
	end

	local pityRow = bundle.eggPools.byId.starter.pity
	local vip = bundle.products.byId.vip
	local plan = SquadPlan.resolve(profile, bundle)
	DisplaySlots.sanitize(profile)
	local combatSquad = PlayScene.combatSquad(plan.squad)
	local hpSum = BaseHp.total(combatSquad, bundle)
	local sceneMode = PlayScene.mode(matchState)
	local baseHp = hpSum
	local baseMax = hpSum
	if sceneMode == "combat" and type(matchState) == "table" then
		if type(matchState.baseHp) == "number" then
			baseHp = matchState.baseHp
		end
		if type(matchState.baseMax) == "number" then
			baseMax = matchState.baseMax
		end
	end
	local names: { [string]: string } = {}
	for _, instance in profile.pets do
		local template = bundle.pets.byId[instance.pet_id]
		names[instance.instance_id] = if template then template.display_name else instance.pet_id
	end
	local displaySlots = {}
	for _, row in DisplaySlots.rows(profile) do
		table.insert(displaySlots, {
			id = row.id,
			instanceId = row.instanceId,
			displayName = if row.instanceId then names[row.instanceId] else nil,
		})
	end
	local squad: { [string]: boolean } = {}
	for _, instance in plan.squad do
		squad[instance.instance_id] = true
	end
	local fieldable: { [string]: boolean } = {}
	for _, instance in profile.pets do
		local id = instance.instance_id
		if type(id) == "string" then
			local can, _reason = SquadPlan.canField(profile, bundle, id)
			if can and squad[id] ~= true then
				fieldable[id] = true
			end
		end
	end
	local combineReady = {}
	if type(bundle.combine) == "table" then
		combineReady = CombineRules.findReady(profile, {
			flags = flags,
			rules = bundle.combine,
			qualities = bundle.qualities,
			pets = bundle.pets,
			constants = bundle.constants,
		})
	end
	local fieldAlert = if type(profile.squadAlert) == "string" and profile.squadAlert ~= ""
		then profile.squadAlert
		else nil
	local hint = "开始草地关隘，或继续养成。"
	local matchStatus = if matchState then matchState.status else nil
	if matchStatus == "rogue" then
		hint = "选一张本局强化。"
	elseif matchState and matchState.active then
		hint = "防守进行中。"
	elseif matchStatus == "victory" then
		hint = "草地关隘清空。"
	elseif matchStatus == "defeat" then
		hint = "基地被突破了，带回了一点金币。"
	elseif fieldAlert then
		hint = fieldAlert
	elseif plan.notice then
		hint = plan.notice
	elseif profile.egg_tokens >= bundle.eggPools.byId.starter.cost.amount then
		hint = "可以抽日常蛋，也可以直接开打。"
	end

	local incubatorOn = flags.MVP_INCUBATOR ~= false
	local now = if extra and extra.now then extra.now else os.time()
	local incubator = Incubator.view(profile, now)
	incubator.enabled = incubatorOn
	local nestView = if extra and extra.nest then extra.nest else { enabled = false, visible = false }
	local carrying = profile.carrying_egg ~= nil
	local sizePityPulls = profile.size_pity
	if type(sizePityPulls) ~= "number" or sizePityPulls ~= sizePityPulls then
		sizePityPulls = 0
	end
	sizePityPulls = math.clamp(math.floor(sizePityPulls), 0, 14)
	local sizePityView = { pulls = sizePityPulls, ceiling = 15 }

	return {
		incubator = incubator,
		guardNest = nestView,
		pvp = if extra and extra.pvp then extra.pvp else { enabled = false },
		carryingEgg = carrying,
		coins = profile.coins,
		eggTokens = profile.egg_tokens,
		vip = profile.vip == true,
		-- E-GACHA-SHOW-02: mirror of the server verdict; the server re-checks on every spend.
		paidRandom = {
			restricted = not (extra ~= nil and extra.paidRandomRestricted == false),
			notice = PaidRandom.NOTICE,
		},
		vipConfigured = vip ~= nil and vip.roblox_gamepass_id ~= 0,
		maxLevel = bundle.constants.MAX_LEVEL,
		levelCostFactor = bundle.constants.LEVEL_COST_FACTOR,
		baseLevel = profile.base_level or 1,
		baseUpgradeQuote = Economy.baseUpgradeQuote(profile, bundle.constants),
		traitFuseQuote = Economy.traitFuseQuote(profile, bundle.constants),
		hint = hint,
		squadNotice = plan.notice,
		fieldAlert = fieldAlert,
		squad = squad,
		fieldable = fieldable,
		combineReady = combineReady,
		log = copyArray(profile.log),
		combatLog = copyArray(profile.combatLog),
		hatchReceipts = copyArray(profile.hatchReceipts),
		pets = pets,
		materials = materials,
		gems = gems,
		craft = craft,
		pity = {
			pulls = profile.pity.starter or 0,
			start = pityRow.rare_plus_start,
			ceiling = pityRow.rare_plus_ceiling,
		},
		-- GST-06 / E-PITY-SIZE-02 overlap: account-wide size pity for egg-drawer bar.
		sizePity = sizePityView,
		validationLevels = ValidationLevel.lobbyEntries(bundle, flags, profile),
		validProgress = ValidationProgress.view(profile),
		match = matchState,
		studio = studio,
		sceneMode = sceneMode,
		baseHp = baseHp,
		baseMax = baseMax,
		squadCount = #combatSquad,
		displaySlots = displaySlots,
	}
end

return StateView
