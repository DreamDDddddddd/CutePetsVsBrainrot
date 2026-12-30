--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local ProfileFactory = require(ReplicatedStorage.Shared.ProfileFactory)
local StateView = require(ReplicatedStorage.Shared.StateView)
local StateDiff = require(ReplicatedStorage.Shared.StateDiff)
local FrontlineBoost = require(ReplicatedStorage.Shared.FrontlineBoost)
local SquadPlan = require(ReplicatedStorage.Shared.SquadPlan)
local DisplaySlots = require(ReplicatedStorage.Shared.DisplaySlots)
local HatchVfx = require(ReplicatedStorage.Shared.HatchVfx)
local Incubator = require(ReplicatedStorage.Shared.Incubator)
local CombatPipeline = require(script.Parent.CombatPipeline)
local EggService = require(script.Parent.EggService)
local DropService = require(script.Parent.DropService)
local FuseService = require(script.Parent.FuseService)
local BaseService = require(script.Parent.BaseService)
local DisplayBaseService = require(script.Parent.DisplayBaseService)
local CombineService = require(script.Parent.CombineService)
local GemService = require(script.Parent.GemService)
local WaveRunner = require(script.Parent.WaveRunner)
local MarketplaceStub = require(script.Parent.MarketplaceStub)
local PaidRandom = require(ReplicatedStorage.Shared.PaidRandom)
local RemoteGuard = require(script.Parent.RemoteGuard)
local StealService = require(script.Parent.StealService)
local GuardNestService = require(script.Parent.GuardNestService)
local PvpService = require(script.Parent.PvpService)
local ValidationProgress = require(ReplicatedStorage.Shared.ValidationProgress)

local REASONS = {
	not_enough_tokens = "蛋币不够",
	hatch_busy = "抽蛋太快了，请稍候",
	pool_closed = "这个蛋池还没开",
	eggs_disabled = "抽蛋未开放",
	empty_pool = "蛋池是空的",
	need_four = "需要 4 只宠物",
	element_mismatch = "要同一元素",
	pet_mismatch = "要同一只宠物",
	no_rule = "没有符合的合成规则",
	quality_locked = "目标品相未开放",
	second_fuse_locked = "二次融合未开放",
	material_required = "先选一个特点素材",
	same_trait = "已经是这个特点了",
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
	paid_random_restricted = PaidRandom.NOTICE,
	scene_busy = "场景正在使用",
	display_occupied = "这只宠物已在别的展示位",
	bad_slot = "没有这个展示位",
	bad_egg = "不认识这颗蛋",
	slot_busy = "孵化位已占用",
	empty_slot = "孵化位是空的",
	not_ready = "还没孵好",
	incubator_disabled = "孵化位未开放",
	steal_disabled = "守卫巢未开放",
	locked = "守卫巢尚未解锁",
	in_combat = "战斗中不能这样做",
	already_carrying = "已经抱着一颗蛋了",
	nest_empty = "巢里现在没有蛋",
	too_far = "离得太远了",
	no_ground_egg = "地上没有蛋",
	not_yours = "这颗蛋不是你的",
	no_carry = "你手里没有蛋",
	not_in_pen = "要回到孵化区才能放蛋",
	pvp_disabled = "玩家互动未开放",
	not_opted_in = "对方或你没有开启互动",
	target_not_carrying = "对方手里没有蛋",
	safe_zone = "安全区里不能绊倒",
	protected = "这位玩家的蛋受保护",
	target_immune = "对方刚掉过蛋，暂时绊不倒",
	trip_cooldown = "绊倒还在冷却",
	ground_busy = "地上已经有一颗蛋了",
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
	local cooldowns = RemoteGuard.newCooldowns(os.clock)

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
		return cooldowns.allow(player.UserId, action, gap)
	end

	local pvpState = PvpService.newState()
	local lastView: { [number]: any } = {}
	local pushRev: { [number]: number } = {}

	Players.PlayerRemoving:Connect(function(player)
		cooldowns.clear(player.UserId)
		PvpService.clear(pvpState, player.UserId)
		lastView[player.UserId] = nil
		pushRev[player.UserId] = nil
	end)

	local function push(player: Player, forceFull: boolean?)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local paidRestricted = deps.policy:isRestricted(player)
		local extra = {
			paidRandomRestricted = paidRestricted,
			now = os.time(),
			nest = StealService.view(
				GuardNestService.world,
				profile,
				bundle.flags,
				WaveRunner.isActive(player),
				player.UserId
			),
			pvp = PvpService.view(
				pvpState,
				bundle.flags,
				profile,
				player.UserId,
				os.clock(),
				WaveRunner.isActive(player)
			),
		}
		local view = StateView.build(profile, bundle, WaveRunner.getState(player), studio, extra)
		DisplayBaseService.sync(profile, bundle)
		local uid = player.UserId
		local last = lastView[uid]
		if forceFull == true or last == nil then
			local rev = (pushRev[uid] or 0) + 1
			pushRev[uid] = rev
			remotes.StatePush:FireClient(player, { full = true, view = view, rev = rev })
		else
			local patch = StateDiff.diff(last, view)
			if patch ~= nil then
				local rev = (pushRev[uid] or 0) + 1
				pushRev[uid] = rev
				remotes.StatePush:FireClient(player, { full = false, patch = patch, rev = rev })
			end
		end
		lastView[uid] = StateDiff.capture(view)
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
				ProfileFactory.pushCombatLog(profile, line)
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
		if not allow(player, "state", 0.25) then
			return
		end
		push(player, true)
	end)

	remotes.FieldPet.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "field", 0.2) then
			return
		end
		local profile = deps.profiles.get(player)
		local instanceId = textId(type(payload) == "table" and payload.instanceId or nil)
		if profile == nil or instanceId == nil then
			return
		end
		if WaveRunner.isActive(player) then
			fail(profile, "already")
			push(player)
			return
		end
		profile.squadAlert = nil
		local ok, notice = SquadPlan.tryField(profile, bundle, instanceId)
		if ok then
			profile.squadAlert = nil
		elseif notice == "近战位只有2个" then
			profile.squadAlert = notice
			ProfileFactory.pushLog(profile, notice)
		elseif notice then
			fail(profile, notice)
		end
		push(player)
	end)

	remotes.StartMatch.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "start", 1) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		profile.squadAlert = nil
		-- VT-02: optional level_id (缺省 = 正式 map_01). Validation h_* resolved in WaveRunner.
		local levelId = if type(payload) == "table" then textId(payload.level_id or payload.levelId) else nil
		local depsForMatch = matchDeps(profile)
		depsForMatch.levelId = levelId
		local previousCombatLog = profile.combatLog
		ProfileFactory.beginCombatLog(profile)
		local ok, reason = WaveRunner.start(player, profile, depsForMatch)
		if not ok then
			-- Rejected starts, including a duplicate StartMatch, must keep the live match log.
			profile.combatLog = previousCombatLog
			fail(profile, reason)
		else
			local resolved = if type(levelId) == "string" and levelId ~= "" then levelId else "map_01"
			ProfileFactory.pushCombatLog(
				profile,
				if resolved == "map_01" then "草地关隘开始。" else ("验证关开始：" .. resolved)
			)
			deps.analytics("match_start", { user_id = player.UserId, map_id = resolved, level_id = resolved })
		end
		push(player)
	end)

	remotes.SetDisplaySlot.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "display", 0.15) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil or type(payload) ~= "table" then
			return
		end
		if WaveRunner.isActive(player) then
			fail(profile, "already")
			push(player)
			return
		end
		local slotId = textId(payload.slot)
		local instanceId = textId(payload.instanceId)
		if slotId == nil then
			return
		end
		local ok, reason = DisplaySlots.assign(profile, slotId, instanceId)
		if not ok then
			fail(profile, reason)
		else
			ProfileFactory.pushLog(profile, if instanceId then "放到了 " .. slotId else "清空了 " .. slotId)
		end
		push(player)
	end)

	remotes.HatchEgg.OnServerEvent:Connect(function(player, poolId, requestId)
		-- requestId is untrusted correlation only. It must not change
		-- allow(), prices, rewards, or whether this hatch is processed.
		if not allow(player, "hatch", 0.35) then
			local busyProfile = deps.profiles.get(player)
			if busyProfile ~= nil then
				ProfileFactory.appendHatchResult(busyProfile, "fail", REASONS.hatch_busy, requestId)
				push(player)
			end
			return
		end
		local profile = deps.profiles.get(player)
		local id = textId(poolId) or "starter"
		if profile == nil then
			return
		end
		local result = EggService.hatch(profile, id, {
			-- Server decides both fields; nothing here comes from the client payload.
			spendSource = PaidRandom.SOURCE_GAMEPLAY,
			paidRandomRestricted = (deps.policy:isRestricted(player)),
			flags = bundle.flags,
			eggPools = bundle.eggPools,
			pets = bundle.pets,
			rarities = bundle.rarities,
			qualities = bundle.qualities,
			elements = bundle.elements,
			sizeTiers = bundle.sizeTiers,
			rng = function()
				return rng:NextNumber()
			end,
			worldEvent = nil,
		})
		if result.ok then
			local template = bundle.pets.byId[result.pet.pet_id]
			local quality = bundle.qualities.byId[result.quality]
			local element = bundle.elements.byId[result.element]
			local tierRow = bundle.sizeTiers.rowOf(result.size_tier)
			ProfileFactory.appendHatchResult(
				profile,
				"success",
				string.format(
					"抽到 %s · %s · %s · %s · %s",
					template.display_name,
					quality.display_name,
					element.display_name,
					HatchVfx.tierText(tierRow),
					HatchVfx.valueHint()
				),
				requestId
			)
			deps.analytics("hatch", {
				user_id = player.UserId,
				pet_id = result.pet.pet_id,
				size_tier = result.size_tier,
				size_pity_forced = result.size_pity_forced,
				rarity = template.rarity,
				quality = result.quality,
			})
		else
			ProfileFactory.appendHatchResult(profile, "fail", REASONS[result.reason] or result.reason, requestId)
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
		local owned = ProfileFactory.findPet(profile, instanceId)
		local ownedTemplate = if owned then bundle.pets.byId[owned.pet_id] else nil
		local ok, reason = ProfileFactory.tryLevel(
			profile,
			instanceId,
			bundle.constants,
			if ownedTemplate then ownedTemplate.rarity else nil
		)
		if not ok then
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.BaseUpgrade.OnServerEvent:Connect(function(player)
		if not allow(player, "base_upgrade", 0.3) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local result = BaseService.upgrade(profile, bundle.constants)
		if result.ok then
			ProfileFactory.pushLog(
				profile,
				string.format("基地升到 Lv%d，花费 %d 金币", result.baseLevel, result.paid)
			)
			deps.analytics("base_upgrade", tostring(result.baseLevel))
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.CombinePets.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "combine", 0.4) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil or type(payload) ~= "table" then
			return
		end
		local ids = RemoteGuard.idList(payload.ids, 8)
		if ids == nil then
			return
		end
		local result = CombineService.combine(profile, ids, {
			flags = bundle.flags,
			rules = bundle.combine,
			qualities = bundle.qualities,
			pets = bundle.pets,
			constants = bundle.constants,
		})
		if result.ok then
			-- E-VALID-FUSE VH-05: only marks done_fuse when validationLevelId is h_fuse41.
			ValidationProgress.onCombineSuccess(profile)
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
			constants = bundle.constants,
		})
		if result.ok then
			-- E-VALID-FUSE VH-08: only marks done_trait when validationLevelId is h_trait.
			ValidationProgress.onTraitFuseSuccess(profile)
			local line = if result.replaced ~= nil
				then string.format("特点换成了%s（原来的%s没有了）", result.trait_name, result.replaced)
				else string.format("融合完成：%s", result.trait_name)
			ProfileFactory.pushLog(profile, line)
			deps.analytics("fuse", result.fusion_id)
		else
			fail(profile, result.reason)
		end
		push(player)
	end)

	remotes.UnfusePet.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "unfuse", 0.3) then
			return
		end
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
		if not allow(player, "socket", 0.25) then
			return
		end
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
		if not allow(player, "unsocket", 0.25) then
			return
		end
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
		if not allow(player, "rogue", 0.1) then
			return
		end
		local cardId = textId(type(payload) == "table" and payload.cardId or payload)
		if cardId == nil then
			return
		end
		local offerId = if type(payload) == "table" then payload.offerId else nil
		WaveRunner.submitCard(player, cardId, offerId)
	end)

	-- E-FRONTLINE-BOOST-01: C->S trigger, ~300ms rate limit; reasons go back on FrontlineBoostResult.
	remotes.RequestFrontlineBoost.OnServerEvent:Connect(function(player)
		if not allow(player, "frontline_boost", FrontlineBoost.rateLimitSec()) then
			return
		end
		local ok, reason
		if bundle.flags[FrontlineBoost.FLAG] ~= true then
			ok, reason = false, "flag_off"
		else
			ok, reason = WaveRunner.requestBoost(player)
		end
		remotes.FrontlineBoostResult:FireClient(player, { ok = ok, reason = reason })
		if ok then
			push(player)
		end
	end)

	remotes.DevGrantVip.OnServerEvent:Connect(function(player)
		if not allow(player, "dev_vip", 1) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local ok, reason = MarketplaceStub.devGrant(profile, bundle.products.byId.vip, studio, bundle.flags)
		if ok then
			player:SetAttribute("CutePetsVsBrainrotVip", true)
			player:SetAttribute("ChatTag", bundle.products.byId.vip.grants.chat_tag)
			ProfileFactory.pushLog(
				profile,
				"工作室：已挂上 VIP（Gamepass ID 仍是 0 就还没正式接线）。"
			)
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

	local function stealCtx(player: Player): any
		return {
			flags = bundle.flags,
			now = os.clock(),
			pos = GuardNestService.posOf(player),
			inCombat = WaveRunner.isActive(player),
			userId = player.UserId,
		}
	end

	remotes.StealGuardEgg.OnServerEvent:Connect(function(player)
		if not allow(player, "steal", StealService.COOLDOWN.steal) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		-- client sends nothing: position, nest state and combat state are all server-side
		local ok, reason = StealService.steal(GuardNestService.world, profile, stealCtx(player))
		if ok then
			ProfileFactory.pushLog(profile, "从守卫巢偷到一颗蛋！快跑，守卫会追。")
		else
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.DismissStealGuide.OnServerEvent:Connect(function(player)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		StealService.dismissGuide(profile)
		push(player)
	end)

	-- Studio-only placeholder unlock for Z5/Z6 (real gate = first win / Claim, not wired in this package).
	remotes.DebugUnlockStealPve.OnServerEvent:Connect(function(player)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if not studio then
			fail(profile, "dev_grant_refused")
			push(player)
			return
		end
		StealService.DebugUnlockStealPve(profile)
		push(player)
	end)

	remotes.PickupGroundEgg.OnServerEvent:Connect(function(player)
		if not allow(player, "pickup", StealService.COOLDOWN.pickup) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if bundle.flags.MVP_STEAL_PVE ~= true then
			fail(profile, "steal_disabled")
			push(player)
			return
		end
		local pctx = stealCtx(player)
		pctx.canGrabForeign = PvpService.participates(bundle.flags, profile)
		local ok, reason, ground = StealService.pickup(GuardNestService.world, profile, pctx)
		if ok then
			PvpService.onPickup(pvpState, player.UserId, ground, pctx.now)
			ProfileFactory.pushLog(profile, "捡回了掉落的蛋。")
		else
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.SetPvpOptIn.OnServerEvent:Connect(function(player, payload)
		if not allow(player, "pvp_optin", PvpService.COOLDOWN.optin) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		local ok, reason = false, "bad_request"
		if type(payload) == "table" then
			ok, reason = PvpService.setOptIn(bundle.flags, profile, payload.which, payload.value)
		end
		if ok then
			deps.profiles.save(player)
		else
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.TripCarryEgg.OnServerEvent:Connect(function(player, targetUserId)
		if not allow(player, "pvp_trip", PvpService.COOLDOWN.trip) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if type(targetUserId) ~= "number" then
			fail(profile, "bad_request")
			push(player)
			return
		end
		local target = Players:GetPlayerByUserId(targetUserId)
		local targetProfile = target and deps.profiles.get(target)
		if target == nil or targetProfile == nil then
			fail(profile, "bad_request")
			push(player)
			return
		end
		-- every input is server-side: positions, combat state, clock
		local ok, reason = PvpService.trip(pvpState, GuardNestService.world, profile, targetProfile, {
			flags = bundle.flags,
			now = os.clock(),
			attackerId = player.UserId,
			targetId = target.UserId,
			attackerPos = GuardNestService.posOf(player),
			targetPos = GuardNestService.posOf(target),
			attackerCombat = WaveRunner.isActive(player),
			targetCombat = WaveRunner.isActive(target),
		})
		if ok then
			ProfileFactory.pushLog(profile, "绊倒成功，对方掉蛋了！")
			ProfileFactory.pushLog(targetProfile, "你被绊倒，蛋掉在地上！走近可以捡回。")
			GuardNestService.flashDrop(GuardNestService.posOf(target))
			push(target)
		else
			fail(profile, reason)
		end
		push(player)
	end)

	function deps.onEggDropped(player: Player)
		local profile = deps.profiles.get(player)
		if profile ~= nil then
			ProfileFactory.pushLog(profile, "守卫追上了你，蛋掉在地上！走近可以捡回。")
			push(player)
		end
	end

	remotes.IncubateEgg.OnServerEvent:Connect(function(player, slot)
		if not allow(player, "incubate", StealService.COOLDOWN.incubate) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if bundle.flags.MVP_INCUBATOR == false then
			fail(profile, "incubator_disabled")
			push(player)
			return
		end
		-- client sends only the slot; the egg is the server-held carrying_egg, ready_at is server time.
		-- (M0 let the client name any eggId; that path is closed now.)
		local ctx = stealCtx(player)
		ctx.now = os.time()
		local ok, reason = StealService.incubateCarried(profile, slot, ctx)
		if ok then
			-- E-VALID-SKIN VH-01: only marks done_skin when validationLevelId is h_skin_*.
			ValidationProgress.onIncubateSuccess(profile)
			PvpService.onIncubate(pvpState, player.UserId, os.clock())
			ProfileFactory.pushLog(profile, "蛋已放入孵化位。")
			deps.profiles.save(player)
		else
			fail(profile, reason) -- full slot: egg stays in carrying_egg
		end
		push(player)
	end)

	remotes.ClaimEgg.OnServerEvent:Connect(function(player, slot)
		if not allow(player, "claim", StealService.COOLDOWN.claim) then
			return
		end
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if bundle.flags.MVP_INCUBATOR == false then
			fail(profile, "incubator_disabled")
			push(player)
			return
		end
		local ok, reason = Incubator.claim(profile, slot, os.time(), nil)
		if ok then
			ProfileFactory.pushLog(
				profile,
				string.format("领取了孵化好的宠物，+%d 金币。", Incubator.CLAIM_COINS)
			)
			deps.profiles.save(player)
		else
			fail(profile, reason)
		end
		push(player)
	end)

	remotes.DebugGrantEgg.OnServerEvent:Connect(function(player, slot)
		local profile = deps.profiles.get(player)
		if profile == nil then
			return
		end
		if not studio then
			fail(profile, "dev_grant_refused")
			push(player)
			return
		end
		local ok, reason = Incubator.incubate(profile, slot, "egg_starter", os.time(), nil)
		if not ok then
			fail(profile, reason)
		end
		push(player)
	end)

	deps.push = push
	return push
end

return Net
