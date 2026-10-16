--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProfileFactory = require(ReplicatedStorage.Shared.ProfileFactory)
local StateView = require(ReplicatedStorage.Shared.StateView)
local CombatPipeline = require(script.Parent.CombatPipeline)
local EggService = require(script.Parent.EggService)
local DropService = require(script.Parent.DropService)
local FuseService = require(script.Parent.FuseService)
local CombineService = require(script.Parent.CombineService)
local GemService = require(script.Parent.GemService)
local WaveRunner = require(script.Parent.WaveRunner)
local MarketplaceStub = require(script.Parent.MarketplaceStub)

local REASONS = {
	not_enough_tokens = "蛋币不够",
	pool_closed = "这个蛋池还没开",
	eggs_disabled = "抽蛋未开放",
	empty_pool = "蛋池是空的",
	need_four = "需要 4 只宠物",
	element_mismatch = "要同一元素",
	pet_mismatch = "要同一只宠物",
	level_too_low = "要先升到满级",
	no_rule = "没有符合的合成规则",
	quality_locked = "目标品相未开放",
	second_fuse_locked = "二次融合未开放",
	missing_material = "没有可融合的素材",
	no_recipe = "这个素材还没有可用配方",
	not_enough_mats = "胚料不够",
	not_enough_coins = "金币不够",
	exclusive = "这两颗形态石不能一起镶",
	max_level = "已经满级",
	already = "一场防守还在进行",
	no_pets = "没有可上场的宠物",
	waves_disabled = "推图未开放",
	dev_grant_refused = "正式服不能用工作室按钮",
	roster_full = "宠物太多了",
	gem_disabled = "这颗宝石未开放",
	gems_disabled = "宝石未开放",
	missing_gem = "找不到宝石或宠物",
	missing_pet = "找不到这只宠物",
	bad_request = "请求无效",
	reroll_disabled = "洗练未开放",
}

local Net = {}

local function textId(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	if #value == 0 or #value > 64 then
		return nil
	end
	return value
end

function Net.attach(deps: any)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local bundle = deps.bundle
	local studio = RunService:IsStudio()
	local rng = Random.new()
	local lastFire: { [string]: number } = {}

	local captureTags = {}
	local captureNames = {}
	for _, enemy in bundle.enemies.list do
		if enemy.capture_id then
			captureTags[enemy.capture_id] = enemy.tag
			captureNames[enemy.capture_id] = enemy.display_name
		end
	end
	local itemNames = {}
	for _, material in bundle.materials.list do
		itemNames[material.id] = material.display_name
	end

	local function allow(player: Player, action: string, gap: number): boolean
		local key = tostring(player.UserId) .. ":" .. action
		local now = os.clock()
		local previous = lastFire[key]
		if previous and now - previous < gap then
			return false
		end
		lastFire[key] = now
		return true
	end

	local function push(player: Player)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local view = StateView.build(profile, bundle, WaveRunner.getState(player), studio)
		remotes.StatePush:FireClient(player, view)
		local stats = player:FindFirstChild("leaderstats")
		if stats == nil then
			stats = Instance.new("Folder")
			stats.Name = "leaderstats"
			stats.Parent = player
		end
		local function stat(name: string, value: number)
			local node = stats:FindFirstChild(name)
			if node == nil then
				node = Instance.new("IntValue")
				node.Name = name
				node.Parent = stats
			end
			node.Value = math.floor(value)
		end
		stat("Coins", profile.coins)
		stat("EggTokens", profile.egg_tokens)
	end

	local function fail(profile, reason: string)
		ProfileFactory.pushLog(profile, REASONS[reason] or reason)
	end

	local function matchDeps(profile)
		return {
			bundle = bundle,
			profile = profile,
			rng = function()
				return rng:NextNumber()
			end,
			push = push,
			log = function(line: string)
				ProfileFactory.pushLog(profile, line)
			end,
			analytics = deps.analytics,
			dropRoll = DropService.roll,
			dropApply = DropService.apply,
			captureTags = captureTags,
			captureNames = captureNames,
			itemNames = itemNames,
			coinMult = function()
				return MarketplaceStub.coinMultiplier(profile, bundle.products.byId.vip, bundle.flags)
			end,
			tokenMult = function()
				return MarketplaceStub.tokenMultiplier(profile, bundle.products.byId.vip, bundle.flags)
			end,
			combat = CombatPipeline.forInstance,
			pickRogue = deps.pickRogue,
		}
	end

	remotes.RequestState.OnServerEvent:Connect(function(player)
		push(player)
	end)

	remotes.StartMatch.OnServerEvent:Connect(function(player)
		if not allow(player, "start", 1) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local ok, reason = WaveRunner.start(player, profile, matchDeps(profile))
		if not ok then
			fail(profile, reason)
		else
			ProfileFactory.pushLog(profile, "草地关隘开始。")
			deps.analytics("match_start", player.UserId)
		end
		push(player)
	end)

	remotes.HatchEgg.OnServerEvent:Connect(function(player, poolId)
		if not allow(player, "hatch", 0.35) then
			return
		end
		local profile = deps.profiles.get(player)
		local id = textId(poolId) or "starter"
		if profile == nil then
			return
		end
		local result = EggService.hatch(profile, id, {
			flags = bundle.flags,
			eggPools = bundle.eggPools,
			pets = bundle.pets,
			rarities = bundle.rarities,
			qualities = bundle.qualities,
			elements = bundle.elements,
			rng = function()
				return rng:NextNumber()
			end,
			worldEvent = nil,
		})
		if result.ok then
			local template = bundle.pets.byId[result.pet.pet_id]
			local quality = bundle.qualities.byId[result.quality]
			local element = bundle.elements.byId[result.element]
			ProfileFactory.pushLog(profile, string.format(
				"抽到 %s · %s · %s",
				template.display_name,
				quality.display_name,
				element.display_name
			))
			deps.analytics("hatch", result.pet.pet_id)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.LevelPet.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "level", 0.2) then
			return
		end
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		if profile == nil or instanceId == nil then
			return
		end
		local ok, reason = ProfileFactory.tryLevel(profile, instanceId, bundle.constants)
		if not ok then
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.CombinePets.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "combine", 0.4) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil or type(payload) ~= "table" or type(payload.ids) ~= "table" then
			return
		end
		local result = CombineService.combine(profile, payload.ids, {
			flags = bundle.flags,
			rules = bundle.combine,
			qualities = bundle.qualities,
			pets = bundle.pets,
			constants = bundle.constants,
		})
		if result.ok then
			local template = bundle.pets.byId[result.pet.pet_id]
			ProfileFactory.pushLog(profile, string.format("合成了金品相的%s", template.display_name))
			deps.analytics("combine", result.rule_id)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.FusePet.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "fuse", 0.3) then
			return
		end
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		local materialId = textId(type(payload) == "table" and payload.materialId or nil)
		if profile == nil or instanceId == nil then
			return
		end
		local result = FuseService.fuse(profile, instanceId, materialId, {
			flags = bundle.flags,
			fusions = bundle.fusions,
			pets = bundle.pets,
		})
		if result.ok then
			ProfileFactory.pushLog(profile, string.format("融合完成（第 %d 次）", result.generation))
			deps.analytics("fuse", result.fusion_id)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.UnfusePet.OnServerEvent:Connect(function(player, payload)
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		if profile == nil or instanceId == nil then
			return
		end
		local result = FuseService.unfuse(profile, instanceId)
		if result.ok then
			ProfileFactory.pushLog(profile, "拆掉融合，返还了 1 份粉尘。")
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.CraftGem.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "craft", 0.25) then
			return
		end
		local profile = deps.profiles.get(player)
		local gemId = textId(type(payload) == "table" and payload.gemId or nil)
		if profile == nil or gemId == nil then
			return
		end
		local result = GemService.craft(profile, gemId, {
			flags = bundle.flags,
			gems = bundle.gems,
		})
		if result.ok then
			local gem = bundle.gems.byId[gemId]
			ProfileFactory.pushLog(profile, "合成了" .. gem.display_name)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.SocketGem.OnServerEvent:Connect(function(player, payload)
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		local gemInstanceId = textId(type(payload) == "table" and payload.gemInstanceId or nil)
		if profile == nil or instanceId == nil or gemInstanceId == nil then
			return
		end
		local result = GemService.socket(profile, instanceId, gemInstanceId, {
			flags = bundle.flags,
			gems = bundle.gems,
		})
		if result.ok then
			ProfileFactory.pushLog(profile, "宝石已镶到 " .. result.slot)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.UnsocketGem.OnServerEvent:Connect(function(player, payload)
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		local gemInstanceId = textId(type(payload) == "table" and payload.gemInstanceId or nil)
		if profile == nil or instanceId == nil or gemInstanceId == nil then
			return
		end
		local result = GemService.unsocket(profile, instanceId, gemInstanceId)
		if result.ok then
			ProfileFactory.pushLog(profile, "宝石已卸下")
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.PickRogueCard.OnServerEvent:Connect(function(player, payload)
		local cardId = textId(type(payload) == "table" and payload.cardId or payload)
		if cardId == nil then
			return
		end
		WaveRunner.submitCard(player, cardId)
	end)

	remotes.DevGrantVip.OnServerEvent:Connect(function(player)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local ok, reason = MarketplaceStub.devGrant(profile, bundle.products.byId.vip, studio, bundle.flags)
		if ok then
			player:SetAttribute("CutePetsVsBrainrotVip", true)
			player:SetAttribute("ChatTag", bundle.products.byId.vip.grants.chat_tag)
			ProfileFactory.pushLog(profile, "工作室：已挂上 VIP（Gamepass ID 仍是 0 就还没正式接线）。")
		else
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.DevGrantPractice.OnServerEvent:Connect(function(player)
		if not studio then
			local profile = deps.profiles.get(player)
			if profile then
				fail(profile, "dev_grant_refused")
				push(player)
			end
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if #profile.pets > 24 then
			fail(profile, "roster_full")
			push(player)
			return
		end
		for _ = 1, 4 do
			ProfileFactory.addPet(profile, {
				pet_id = "pet_02",
				quality_mutation = "Normal",
				element_mutation = "fire",
				level = bundle.constants.MAX_LEVEL,
			})
		end
		ProfileFactory.pushLog(profile, "工作室：发了 4 只满级火花狐，可以直接四合一。")
		push(player)
	end)

	deps.push = push
	return push
end

return Net
