--!strict
-- Server-side lane. Pets and enemies are anchored Parts; hit points live in this script.

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local WaveRunner = {}

local sessions: { [Player]: any } = {}
local slotSerial = 0

local ELEMENT_COLOR = {
	fire = Color3.fromRGB(242, 107, 46),
	water = Color3.fromRGB(64, 140, 242),
	grass = Color3.fromRGB(82, 184, 96),
	electric = Color3.fromRGB(242, 209, 56),
	light = Color3.fromRGB(242, 242, 220),
	dark = Color3.fromRGB(90, 72, 140),
}

local function colorFor(elementId: string): Color3
	return ELEMENT_COLOR[elementId] or Color3.fromRGB(180, 180, 180)
end

local function label(parent: BasePart, text: string, studsY: number)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(120, 28)
	board.StudsOffset = Vector3.new(0, studsY, 0)
	board.AlwaysOnTop = true
	board.Parent = parent
	local textLabel = Instance.new("TextLabel")
	textLabel.BackgroundTransparency = 1
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.TextStrokeTransparency = 0.35
	textLabel.TextColor3 = Color3.fromRGB(244, 239, 230)
	textLabel.Text = text
	textLabel.Parent = board
	return textLabel
end

local function part(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local block = Instance.new("Part")
	block.Name = name
	block.Anchored = true
	block.CanCollide = false
	block.Material = Enum.Material.SmoothPlastic
	block.Size = size
	block.Position = position
	block.Color = color
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	block.Parent = parent
	return block
end

local function squadOf(profile: any, bundle: any): { any }
	local rows = {}
	for _, instance in profile.pets do
		local template = bundle.pets.byId[instance.pet_id]
		if template and template.enabled == true and template.reserved ~= true then
			table.insert(rows, instance)
		end
	end
	table.sort(rows, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.instance_id < b.instance_id
	end)
	local squad = {}
	local limit = math.min(bundle.constants.SQUAD_SIZE, #rows)
	for index = 1, limit do
		squad[index] = rows[index]
	end
	return squad
end

local function dist2(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function applyCard(session: any, card: any)
	for key, value in card.stat do
		if key == "cooldown_mult" or key == "coin_mult" then
			session.mods[key] = (session.mods[key] or 1) * value
		elseif key == "base_heal" then
			session.baseHp = math.min(session.baseMax, session.baseHp + value)
		else
			session.mods[key] = (session.mods[key] or 0) + value
		end
	end
end

local function offerRogue(player: Player, session: any, deps: any)
	local cards = deps.pickRogue(deps.bundle.rogue, deps.bundle.flags, deps.rng, 3)
	if #cards == 0 then
		return
	end
	local view = {}
	local allowed: { [string]: any } = {}
	for _, card in cards do
		allowed[card.id] = card
		table.insert(view, {
			id = card.id,
			displayName = card.display_name,
			detail = card.detail,
		})
	end
	session.waiting = true
	session.chosenCard = nil
	session.public.status = "rogue"
	session.public.rogueOffer = { cards = view }
	deps.push(player)
	local elapsed = 0
	while session.waiting and not session.cancelled and elapsed < 12 do
		task.wait(0.1)
		elapsed += 0.1
	end
	session.waiting = false
	local chosen = allowed[session.chosenCard] or cards[1]
	applyCard(session, chosen)
	session.public.rogueOffer = nil
	session.public.status = "fighting"
	deps.log(string.format("本局强化：%s", chosen.display_name))
	deps.push(player)
end

local function killEnemy(player: Player, session: any, enemy: any, deps: any)
	enemy.alive = false
	if enemy.part then
		enemy.part:Destroy()
	end
	session.kills += 1
	local loot = deps.bundle.loot.bySource[enemy.id]
	local grants = deps.dropRoll(loot, deps.rng, deps.bundle.flags, nil)
	local vipCoin = deps.coinMult()
	local vipToken = deps.tokenMult()
	deps.dropApply(deps.profile, grants, {
		coinMult = vipCoin * (session.mods.coin_mult or 1),
		tokenMult = vipToken,
		captureTags = deps.captureTags,
		captureNames = deps.captureNames,
		itemNames = deps.itemNames,
	})
	if session.kills > 0 and session.kills % deps.bundle.constants.ROGUE_EVERY_KILLS == 0 and session.kills ~= session.lastOfferAt then
		session.lastOfferAt = session.kills
		if deps.bundle.flags.MVP_ROGUE == true then
			offerRogue(player, session, deps)
		end
	end
end

local function run(player: Player, profile: any, session: any, deps: any)
	local bundle = deps.bundle
	local constants = bundle.constants
	local map = bundle.waves.byId.map_01
	local squad = squadOf(profile, bundle)
	if #squad == 0 then
		deps.log("没有可上场的宠物")
		return
	end

	slotSerial += 1
	local origin = Vector3.new(slotSerial * 220, 0, 300)
	local folder = Instance.new("Folder")
	folder.Name = "Match_" .. tostring(player.UserId)
	folder.Parent = Workspace
	session.folder = folder

	part(folder, "Lane", Vector3.new(36, 1, 100), origin + Vector3.new(0, 0, 0), Color3.fromRGB(92, 140, 78))
	local base = part(folder, "Base", Vector3.new(12, 6, 4), origin + Vector3.new(0, 3, -46), Color3.fromRGB(186, 78, 64))
	local baseLabel = label(base, "基地", 4)
	session.baseLabel = baseLabel

	local PET_Z = -18
	local attackers = {}
	for index, instance in squad do
		local template = bundle.pets.byId[instance.pet_id]
		local x = (index - (#squad + 1) / 2) * 7
		local body = part(
			folder,
			template.id,
			Vector3.new(3, 3.5, 3),
			origin + Vector3.new(x, 2.4, PET_Z),
			colorFor(instance.element_mutation)
		)
		label(body, template.display_name, 2.6)
		attackers[index] = {
			instance = instance,
			template = template,
			x = x,
			z = PET_Z,
			part = body,
			cooldown = 0.4,
		}
	end

	local function teleport(cf: CFrame)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.CFrame = cf
		end
	end
	teleport(CFrame.new(origin + Vector3.new(0, 6, 24)))

	session.public = {
		active = true,
		wave = 1,
		waveCount = #map.waves,
		baseHp = session.baseHp,
		baseMax = session.baseMax,
		status = "fighting",
		focus = { origin.X, origin.Y, origin.Z },
		rogueOffer = nil,
	}
	deps.push(player)

	local function refreshPublic()
		session.public.baseHp = math.max(0, math.floor(session.baseHp))
		session.public.wave = session.waveIndex
		baseLabel.Text = string.format("基地 %d", session.public.baseHp)
	end

	for _, wave in map.waves do
		if session.cancelled or session.baseHp <= 0 or player.Parent == nil then
			break
		end
		session.waveIndex = wave.index
		session.public.status = "fighting"
		deps.log(string.format("第 %d / %d 波", wave.index, #map.waves))
		refreshPublic()
		deps.push(player)
		task.wait(0.45)

		local enemies = {}
		local spawned = 0
		for _, group in wave.enemies do
			local template = bundle.enemies.byId[group.enemy_id]
			for _ = 1, group.count do
				spawned += 1
				local scale = if template.is_boss then 1 else (1 + (wave.index - 1) * 0.08)
				local x = ((spawned % 3) - 1) * 5
				local z = 22 + (spawned % 4) * 2
				local size = if template.is_boss then Vector3.new(6, 7, 6) else Vector3.new(2.6, 2.6, 2.6)
				local body = part(folder, template.id, size, origin + Vector3.new(x, size.Y / 2, z), colorFor(template.element))
				label(body, template.display_name, size.Y / 2 + 1.2)
				table.insert(enemies, {
					id = template.id,
					element = template.element,
					alive = true,
					hp = template.base_hp * scale,
					speed = template.move_speed,
					damage = template.base_damage,
					x = x,
					z = z,
					slowMul = 1,
					slowUntil = 0,
					part = body,
				})
			end
		end

		local tick = constants.MATCH_TICK
		while not session.cancelled and session.baseHp > 0 and player.Parent ~= nil do
			local alive = 0
			for _, enemy in enemies do
				if enemy.alive then
					alive += 1
					if os.clock() > enemy.slowUntil then
						enemy.slowMul = 1
					end
					enemy.z -= enemy.speed * tick * enemy.slowMul
					if enemy.part then
						enemy.part.Position = origin + Vector3.new(enemy.x, enemy.part.Size.Y / 2, enemy.z)
					end
					if enemy.z <= -46 then
						local leak = math.max(1, enemy.damage - (session.mods.thorns or 0))
						session.baseHp -= leak
						enemy.alive = false
						if enemy.part then
							enemy.part:Destroy()
						end
					end
				end
			end
			if alive == 0 then
				break
			end

			for _, attacker in attackers do
				attacker.cooldown -= tick
				if attacker.cooldown > 0 then
					continue
				end
				local inRange = {}
				for _, enemy in enemies do
					if enemy.alive then
						local reach = 0
						local preview = deps.combat(profile, attacker.instance, bundle, enemy.element, session.mods, nil)
						reach = preview.range
						if dist2(attacker.x, attacker.z, enemy.x, enemy.z) <= reach * reach then
							table.insert(inRange, { enemy = enemy, attack = preview })
						end
					end
				end
				if #inRange == 0 then
					continue
				end
				table.sort(inRange, function(a, b)
					return a.enemy.z < b.enemy.z
				end)
				local primary = inRange[1]
				local attack = primary.attack
				attacker.cooldown = attack.cooldown
				local mode = attack.hit.mode
				local function strike(entry, amount)
					local enemy = entry.enemy
					enemy.hp -= amount
					if attack.hit.slow_mul < 1 then
						enemy.slowMul = attack.hit.slow_mul
						enemy.slowUntil = os.clock() + attack.hit.slow_time
					end
					if enemy.part and attacker.part then
						local bolt = Instance.new("Part")
						bolt.Name = attack.projectile
						bolt.Anchored = true
						bolt.CanCollide = false
						bolt.Material = Enum.Material.Neon
						bolt.Size = Vector3.new(0.35, 0.35, 1.4)
						bolt.Color = colorFor(attack.element)
						bolt.CFrame = CFrame.lookAt(attacker.part.Position, enemy.part.Position)
						bolt.Parent = folder
						Debris:AddItem(bolt, 0.12)
					end
					if enemy.hp <= 0 and enemy.alive then
						killEnemy(player, session, enemy, deps)
					end
				end

				if mode == "aoe" then
					for _, entry in inRange do
						strike(entry, entry.attack.damage * attack.hit.aoe_factor)
					end
				elseif mode == "pierce" then
					local count = attack.hit.pierce_count
					for index = 1, math.min(count, #inRange) do
						strike(inRange[index], attack.damage)
					end
				else
					strike(primary, attack.damage)
					if mode == "summon" and attack.hit.summon_factor > 0 and primary.enemy.alive then
						strike(primary, attack.damage * attack.hit.summon_factor)
					end
				end
				if attack.hit.support_heal > 0 then
					session.baseHp = math.min(session.baseMax, session.baseHp + attack.hit.support_heal)
				end
			end

			refreshPublic()
			if session.baseHp <= 0 then
				break
			end
			task.wait(tick)
		end
	end

	local cleared = session.baseHp > 0 and not session.cancelled and player.Parent ~= nil
	session.public.active = false
	session.public.status = if cleared then "victory" else "defeat"
	session.public.rogueOffer = nil
	refreshPublic()
	if player.Parent ~= nil then
		local coinMult = deps.coinMult()
		local tokenMult = deps.tokenMult()
		if cleared then
			profile.coins += math.floor(constants.MATCH_CLEAR_COINS * coinMult + 0.5)
			profile.egg_tokens += math.floor(constants.MATCH_CLEAR_TOKENS * tokenMult + 0.5)
			profile.stats.matches += 1
			deps.log("草地关隘清空。")
			deps.analytics("match_victory", map.id)
		else
			profile.coins += math.floor(constants.MATCH_FAIL_COINS * coinMult + 0.5)
			deps.log("基地被突破了，带回了一点金币。")
			deps.analytics("match_defeat", map.id)
		end
		deps.push(player)
		task.wait(1.5)
		teleport(CFrame.new(0, 5, 20))
	end
	if folder.Parent then
		folder:Destroy()
	end
	session.folder = nil
end

function WaveRunner.getState(player: Player): any
	local session = sessions[player]
	if session == nil then
		return nil
	end
	return session.public
end

function WaveRunner.submitCard(player: Player, cardId: string): boolean
	local session = sessions[player]
	if session == nil or session.waiting ~= true or type(cardId) ~= "string" then
		return false
	end
	session.chosenCard = cardId
	session.waiting = false
	return true
end

function WaveRunner.stop(player: Player)
	local session = sessions[player]
	if session then
		session.cancelled = true
	end
end

function WaveRunner.isActive(player: Player): boolean
	return sessions[player] ~= nil
end

function WaveRunner.start(player: Player, profile: any, deps: any): (boolean, string)
	if sessions[player] ~= nil then
		return false, "already"
	end
	if deps.bundle.flags.MVP_WAVES ~= true then
		return false, "waves_disabled"
	end
	if #squadOf(profile, deps.bundle) == 0 then
		return false, "no_pets"
	end
	local constants = deps.bundle.constants
	local session = {
		cancelled = false,
		waiting = false,
		baseHp = constants.BASE_HP,
		baseMax = constants.BASE_HP,
		kills = 0,
		lastOfferAt = 0,
		waveIndex = 1,
		mods = {},
		public = nil,
	}
	sessions[player] = session
	task.spawn(function()
		local ok, err = pcall(function()
			run(player, profile, session, deps)
		end)
		if session.folder then
			session.folder:Destroy()
		end
		sessions[player] = nil
		if not ok then
			warn("[CutePetsVsBrainrot] match failed ", err)
			deps.log("战斗中断了。")
		end
		if player.Parent then
			deps.push(player)
		end
	end)
	return true, "ok"
end

return WaveRunner
