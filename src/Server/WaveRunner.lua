--!strict
-- Server-side lane. Pets and enemies are anchored Parts; hit points live in this script.

-- Resolved on the first Studio call so Lune can require this module and
-- exercise the lane math without a DataModel.
local Workspace: any = nil

local function workspaceService(): any
	if Workspace == nil then
		Workspace = game:GetService("Workspace")
	end
	return Workspace
end

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local SquadPlan = ImportShared("SquadPlan")
local BaseHp = ImportShared("BaseHp")
local PlayScene = ImportShared("PlayScene")
local BaseAttack = ImportShared("BaseAttack")
local GemTraits = ImportShared("GemTraits")
local CombatVfx = ImportShared("CombatVfx")
local ShieldHud = ImportShared("ShieldHud")
local BaseSkins = ImportShared("BaseSkins")
local BossReadable = ImportShared("BossReadable")
local FrontlineBoost = ImportShared("FrontlineBoost")
local ValidationLevel = ImportShared("ValidationLevel")
local ValidationProgress = ImportShared("ValidationProgress")
local RogueOffer = ImportShared("RogueOffer")
local HomeGraybox = ImportShared("HomeGraybox")

local nextMatchSeq = 0

local DisplayBaseServiceMod: any = nil
local function displayBase(): any
	if DisplayBaseServiceMod == nil then
		if script ~= nil then
			DisplayBaseServiceMod = require(script.Parent.DisplayBaseService)
		else
			DisplayBaseServiceMod = require("./DisplayBaseService")
		end
	end
	return DisplayBaseServiceMod
end

-- Enemies have no size_tier; visual-only scale for hit feedback (≈2.6/3.5).
local ENEMY_VFX_SCALE = 1.0
local SizeTiersMod: any = nil
local function sizeTiers(): any
	if SizeTiersMod == nil then
		if script ~= nil then
			SizeTiersMod =
				require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("SizeTiers"))
		else
			SizeTiersMod = require("../ReplicatedStorage/Config/SizeTiers")
		end
	end
	return SizeTiersMod
end

local WaveRunner = {}

local sessions: { [Player]: any } = {}
local slotSerial = 0

-- Legacy pet path (read-only transition): no longer feeds sessions; shield authority = BaseSkins.
function WaveRunner.squadShieldReduce(squad: { any }, constants: any): number
	local best = 0
	local basic = constants.SHIELD_PETS_BASIC or {}
	local advanced = constants.SHIELD_PETS_ADVANCED or {}
	local basicReduce = constants.SHIELD_REDUCE_BASIC or 0
	local advancedReduce = constants.SHIELD_REDUCE_ADVANCED or 0
	for _, inst in squad do
		local id = inst.pet_id
		if advanced[id] == true then
			best = math.max(best, advancedReduce)
		elseif basic[id] == true then
			best = math.max(best, basicReduce)
		end
	end
	return best
end

function WaveRunner.squadHasInvuln(squad: { any }, constants: any): boolean
	local invuln = constants.INVULN_PETS or {}
	for _, inst in squad do
		if invuln[inst.pet_id] == true then
			return true
		end
	end
	return false
end

local ELEMENT_COLOR: any = nil

local function colorFor(elementId: string): any
	if ELEMENT_COLOR == nil then
		ELEMENT_COLOR = {
			fire = Color3.fromRGB(242, 107, 46),
			water = Color3.fromRGB(64, 140, 242),
			grass = Color3.fromRGB(82, 184, 96),
			electric = Color3.fromRGB(242, 209, 56),
			light = Color3.fromRGB(242, 242, 220),
			dark = Color3.fromRGB(90, 72, 140),
		}
	end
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

local function fieldSquad(profile: any, bundle: any): ({ any }, string?)
	local plan = SquadPlan.resolve(profile, bundle)
	return plan.squad, plan.notice
end

-- Lane layout shared with tests. Orientation (E-DIR-01): the camera looks
-- toward -Z, so screen-up = world -Z and screen-down = world +Z. Enemies
-- spawn at negative z (top of screen) and walk toward +Z (down the screen).
-- The base sits at the bottom of the screen on BASE_LINE_Z (E-DIR-02).
-- Pets stand on PET_Z, inside the base line, on the enemy path.
-- Enemies keep their spawn x and only move in z. Reach is Euclidean.
local PET_Z = 18
local SLOT_SPACING = 7
-- Base line: enemies hold at z = BASE_LINE_Z and swing (R-02). leakZ() is the same value.
local BASE_LINE_Z = 46
local LEAK_Z = BASE_LINE_Z
local SQUAD_SLOTS = 6
-- Visual only. Hits still resolve the instant the enemy is in range.
-- 80 stud/s: a 36-stud shot lasts 0.45s. Nothing flies shorter than 0.3s.
-- These are presentation placeholders, not design-table numbers.
local PROJECTILE_STUDS_PER_SEC = 80
local PROJECTILE_MIN_LIFE = 0.3
local PROJECTILE_LENGTH = 1.5

function WaveRunner.petZ(): number
	return PET_Z
end

-- Same value as baseLineZ(): the leak line is the base line.
function WaveRunner.leakZ(): number
	return LEAK_Z
end

function WaveRunner.baseLineZ(): number
	return BASE_LINE_Z
end

-- E-PACE-B-01: seconds still to wait after a wave clears so it lasts at least `floor`.
function WaveRunner.clearPadSec(floor: number, elapsed: number): number
	return math.max(0, floor - elapsed)
end

function WaveRunner.spawnIntervalTicks(interval: number, tick: number): number
	if type(interval) ~= "number" or interval < 0 or interval ~= interval then
		error("spawn interval must be a non-negative number")
	end
	if type(tick) ~= "number" or tick <= 0 or tick ~= tick then
		error("match tick must be a positive number")
	end
	return math.ceil(interval / tick)
end

function WaveRunner.matchDurationSec(startedAt: number?, now: number): number
	return math.max(0, now - (startedAt or now))
end

-- Field contract: waves = highest wave index reached (session.waveIndex).
function WaveRunner.buildMatchEndAnalytics(mapId: string, durationSec: number, waveIndex: number): any
	return { map_id = mapId, match_duration_sec = durationSec, waves = waveIndex }
end

-- True on a spawn tick. The returned clock is the value for the next tick.
function WaveRunner.advanceSpawnClock(ticksUntilSpawn: number, intervalTicks: number): (boolean, number)
	local spawnNow = ticksUntilSpawn <= 0
	local remaining = if spawnNow then intervalTicks else ticksUntilSpawn
	return spawnNow, remaining - 1
end

function WaveRunner.minionCount(writtenCount: number, countMult: number?, isBoss: boolean): number
	if isBoss then
		return writtenCount
	end
	local mult = if type(countMult) == "number" then countMult else 1
	local count = math.floor(writtenCount * mult + 0.5)
	if count < 1 then
		return 1
	end
	return count
end

-- Boss stays at base_hp. Everyone else keeps 1+(wave-1)*0.08, then hp_mult.
function WaveRunner.enemyHp(baseHp: number, waveIndex: number, isBoss: boolean, hpMult: number?): number
	local scale = if isBoss then 1 else (1 + (waveIndex - 1) * 0.08)
	if isBoss then
		return baseHp * scale
	end
	local stacked = if type(hpMult) == "number" then hpMult else 1
	return baseHp * scale * stacked
end

-- Debug lines. Printed only when the matching Constants flag is true.
function WaveRunner.formatWaveDebug(row: {
	match: number,
	wave: number,
	ticks: number,
	waits: number,
	wall: number,
	waitWall: number,
	matchTick: number,
	spawnInterval: number,
	spawnAt: { number },
	waveStart: number,
}): string
	local gaps = {}
	for index = 2, #row.spawnAt do
		table.insert(gaps, string.format("%.3f", row.spawnAt[index] - row.spawnAt[index - 1]))
	end
	local gapText = if #gaps == 0 then "-" else table.concat(gaps, ",")
	local waitMean = if row.waits > 0 then row.waitWall / row.waits else 0
	local firstClock = "-"
	local firstOffset = "-"
	if row.spawnAt[1] ~= nil then
		firstClock = string.format("%.3f", row.spawnAt[1])
		firstOffset = string.format("%.3f", row.spawnAt[1] - row.waveStart)
	end
	return string.format(
		"[CutePetsVsBrainrot][debug.wave] match=%d wave=%d ticks=%d waits=%d wall_s=%.3f wait_wall_s=%.3f wait_mean_s=%.3f match_tick=%.3f spawn_interval=%.3f spawns=%d first_spawn_clock=%s first_spawn_offset_s=%s spawn_gaps_s=%s",
		row.match,
		row.wave,
		row.ticks,
		row.waits,
		row.wall,
		row.waitWall,
		waitMean,
		row.matchTick,
		row.spawnInterval,
		#row.spawnAt,
		firstClock,
		firstOffset,
		gapText
	)
end

-- Per-tick wall deltas for the first three waves of a match. DEBUG_WAVE_TIMING only.
function WaveRunner.formatWaveTicksDebug(row: {
	match: number,
	wave: number,
	firstSpawn: number?,
	tickDt: { number },
}): string
	local dts = {}
	for _, dt in row.tickDt do
		table.insert(dts, string.format("%.3f", dt))
	end
	local dtText = if #dts == 0 then "-" else table.concat(dts, ",")
	local firstText = if row.firstSpawn == nil then "-" else string.format("%.3f", row.firstSpawn)
	return string.format(
		"[CutePetsVsBrainrot][debug.wave.ticks] match=%d wave=%d n=%d first_spawn_clock=%s tick_dt=%s",
		row.match,
		row.wave,
		#row.tickDt,
		firstText,
		dtText
	)
end

function WaveRunner.formatMeleeDebug(row: {
	match: number,
	wave: number,
	swings: { { label: string, count: number } },
	hits: { { id: string, spawnIndex: number, count: number } },
}): string
	local swings = {}
	if #row.swings == 0 then
		table.insert(swings, "none")
	else
		for _, pet in row.swings do
			table.insert(swings, string.format("%s=%d", pet.label, pet.count))
		end
	end
	local hits = {}
	for _, enemy in row.hits do
		table.insert(hits, string.format("%s#%d=%d", enemy.id, enemy.spawnIndex, enemy.count))
	end
	local hitText = if #hits == 0 then "-" else table.concat(hits, " ")
	return string.format(
		"[CutePetsVsBrainrot][debug.melee] match=%d wave=%d swings %s hits %s",
		row.match,
		row.wave,
		table.concat(swings, " "),
		hitText
	)
end

function WaveRunner.petSlotX(index: number, squadCount: number): number
	return (index - (squadCount + 1) / 2) * SLOT_SPACING
end

-- Fixed 6-wide line (x = ±3.5, ±10.5, ±17.5). Inner ±3.5 is melee-first
-- (max 2 melee). Ranged take ±10.5 first, then any inner slot a melee did
-- not use, then the far ±17.5 slots.
function WaveRunner.innerSlotXs(): { number }
	return { WaveRunner.petSlotX(3, SQUAD_SLOTS), WaveRunner.petSlotX(4, SQUAD_SLOTS) }
end

function WaveRunner.outerSlotXs(): { number }
	return {
		WaveRunner.petSlotX(2, SQUAD_SLOTS),
		WaveRunner.petSlotX(5, SQUAD_SLOTS),
		WaveRunner.petSlotX(1, SQUAD_SLOTS),
		WaveRunner.petSlotX(6, SQUAD_SLOTS),
	}
end

local RANGED_SLOT_CLASS = { Ranged = true, RangedAoE = true, RangedLong = true }

-- Melee take inner slots in squad order. Ranged take outer slots first,
-- then any inner slot a melee did not use. A third melee still errors here.
-- SquadPlan never sends one: extras are replaced, or left off the field.
function WaveRunner.assignSlotXs(rangeClasses: { string }): { number }
	local inner = WaveRunner.innerSlotXs()
	local outer = WaveRunner.outerSlotXs()
	local assigned: { number } = table.create(#rangeClasses)
	local innerCursor = 1
	for index, className in rangeClasses do
		if className == "Melee" then
			local x = inner[innerCursor]
			if x == nil then
				error("melee pet has no inner slot (only x=±3.5)")
			end
			assigned[index] = x
			innerCursor += 1
		elseif RANGED_SLOT_CLASS[className] ~= true then
			error("slot assignment range_class is " .. tostring(className))
		end
	end
	local rangedSlots = { outer[1], outer[2] }
	for cursor = innerCursor, #inner do
		table.insert(rangedSlots, inner[cursor])
	end
	for cursor = 3, #outer do
		table.insert(rangedSlots, outer[cursor])
	end
	local rangedCursor = 1
	for index, className in rangeClasses do
		if className ~= "Melee" then
			local x = rangedSlots[rangedCursor]
			if x == nil then
				error("no slot left for ranged pet")
			end
			assigned[index] = x
			rangedCursor += 1
		end
	end
	return assigned
end

function WaveRunner.enemyLaneX(spawned: number): number
	return ((spawned % 3) - 1) * 5
end

function WaveRunner.enemySpawnZ(spawned: number): number
	return -22 - (spawned % 4) * 2
end

function WaveRunner.dist2(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

function WaveRunner.inReach(ax: number, az: number, bx: number, bz: number, reach: number): boolean
	return WaveRunner.dist2(ax, az, bx, bz) <= reach * reach
end

-- Enemies walk +Z, so this is the smallest enemy z that is inside reach
-- (on the far, top-of-screen side of the pet). nil when the x gap alone is
-- farther than reach, so that column can never be hit.
function WaveRunner.firstHitZ(petX: number, enemyX: number, reach: number): number?
	local dx = petX - enemyX
	local slack2 = reach * reach - dx * dx
	if slack2 < 0 then
		return nil
	end
	return PET_Z - math.sqrt(slack2)
end

function WaveRunner.projectileLength(): number
	return PROJECTILE_LENGTH
end

function WaveRunner.projectileLife(distance: number): number
	if type(distance) ~= "number" or distance ~= distance or distance < 0 then
		error("projectile distance must be a non-negative number")
	end
	local life = distance / PROJECTILE_STUDS_PER_SEC
	if life < PROJECTILE_MIN_LIFE then
		return PROJECTILE_MIN_LIFE
	end
	return life
end

-- Defaults mirror Constants BOSS_MIN_WAVE / ELITE_EVERY_WAVES / BOSS_EVERY_WAVES.
local function onCadence(waveIndex: number, minWave: number, every: number): boolean
	return waveIndex >= minWave and (waveIndex - minWave) % every == 0
end

function WaveRunner.isEliteWave(waveIndex: number, minWave: number?, eliteEvery: number?): boolean
	return onCadence(waveIndex, minWave or 5, eliteEvery or 2)
end

function WaveRunner.isBossWave(waveIndex: number, minWave: number?, bossEvery: number?): boolean
	return onCadence(waveIndex, minWave or 5, bossEvery or 5)
end

-- Weighted pick of 1..#weights. rng returns [0,1).
function WaveRunner.rollBossSkillCount(rng: () -> number, weights: { number }?): number
	local w = weights or { 40, 35, 20, 5 }
	local total = 0
	for _, value in w do
		total += value
	end
	local roll = rng() * total
	for index, value in w do
		roll -= value
		if roll < 0 then
			return index
		end
	end
	return #w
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
	session.rogueOfferSeq = (session.rogueOfferSeq or 0) + 1
	local started = os.clock()
	-- Display deadline only. The 12s settlement below stays on os.clock.
	local nowUnix = RogueOffer.platformUnix()
	session.public.rogueOffer = RogueOffer.buildPublic(
		cards,
		session.rogueOfferSeq,
		nowUnix,
		session.matchSeq or (session.public and session.public.matchSeq),
		RogueOffer.DURATION_SECONDS
	)
	deps.push(player)
	while session.waiting and not session.cancelled and not RogueOffer.timedOut(started, os.clock()) do
		task.wait(0.1)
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
	do
		local at = if enemy.part then enemy.part.Position else nil
		CombatVfx.death(session.folder, at, enemy.isBoss == true)
	end
	if enemy.part then
		enemy.part:Destroy()
	end
	session.kills += 1
	FrontlineBoost.kill(session)
	-- E-BOSS-04: roll first so the Boss draw shell can carry the loot summary (odds unchanged).
	local loot = deps.bundle.loot.bySource[enemy.id]
	local grants = deps.dropRoll(loot, deps.rng, deps.bundle.flags, nil)
	if enemy.isBoss == true then
		-- E-BOSS-03: auto-grant run-only skill cards (session.mods only, never saved).
		local n = WaveRunner.rollBossSkillCount(deps.rng, deps.bundle.constants.BOSS_SKILL_COUNT_WEIGHTS)
		local cards = deps.pickRogue(deps.bundle.rogue, deps.bundle.flags, deps.rng, n)
		local names = {}
		for _, card in cards do
			applyCard(session, card)
			session.bossSkillGrantKeys = session.bossSkillGrantKeys or {}
			for key in card.stat do
				if key ~= "base_heal" then
					session.bossSkillGrantKeys[key] = true
				end
			end
			table.insert(names, card.display_name)
		end
		if #cards > 0 then
			deps.log(
				string.format(
					"Boss击杀：本局技能升级×%d（仅本局）: %s",
					#cards,
					table.concat(names, "、")
				)
			)
			session.public.bossSkillGrant = { count = #cards, names = names }
			-- BR-09/10: draw shell Opening -> Showing now; Chosen/Closing/Hidden follow (always ends Hidden).
			session.drawSeq = (session.drawSeq or 0) + 1
			local seq = session.drawSeq
			local function setPhase(phase: string)
				if session.drawSeq ~= seq then
					return
				end
				local pub = BossReadable.buildDrawPublic(cards, phase, grants)
				pub.drawSeq = seq
				session.public.drawUiState = pub.drawUiState
				session.public.drawShell = if phase == "Hidden" then nil else pub
				deps.push(player)
			end
			setPhase("Opening")
			setPhase(BossReadable.nextDrawState("Opening"))
			local step = BossReadable.DRAW_STEP
			local phase = "Showing"
			local function advance()
				phase = BossReadable.nextDrawState(phase)
				setPhase(phase)
				if phase ~= "Hidden" then
					task.delay(step, advance)
				end
			end
			task.delay(step, advance)
		end
	end
	local vipCoin = deps.coinMult()
	local vipToken = deps.tokenMult()
	deps.dropApply(deps.profile, grants, {
		coinMult = vipCoin * (session.mods.coin_mult or 1),
		tokenMult = vipToken,
		captureTags = deps.captureTags,
		captureNames = deps.captureNames,
		itemNames = deps.itemNames,
	})
	if
		session.kills > 0
		and session.kills % deps.bundle.constants.ROGUE_EVERY_KILLS == 0
		and session.kills ~= session.lastOfferAt
	then
		session.lastOfferAt = session.kills
		if deps.bundle.flags.MVP_ROGUE == true then
			offerRogue(player, session, deps)
		end
	end
end

local function run(player: Player, profile: any, session: any, deps: any)
	local bundle = deps.bundle
	local constants = bundle.constants
	local map = session.map
	if map == nil then
		map = select(1, ValidationLevel.resolveMap(bundle, session.levelId))
	end
	local fielded, squadNotice = fieldSquad(profile, bundle)
	local squad = session.squad
	if type(squad) ~= "table" or #squad == 0 then
		squad = PlayScene.combatSquad(fielded)
	end
	if #squad == 0 then
		deps.log("没有可上场的宠物")
		return
	end
	if squadNotice then
		deps.log(squadNotice)
	end

	-- Same lobby the player is already standing in. Not a second map.
	-- Headless Lune has no Vector3; stop after squad notice (tests only need the log).
	if Vector3 == nil then
		return
	end
	local origin = Vector3.zero
	local lobby = workspaceService():FindFirstChild("Lobby")
	local folder = Instance.new("Folder")
	folder.Name = "Match_" .. tostring(player.UserId)
	folder.Parent = if lobby then lobby else workspaceService()
	session.folder = folder

	-- Lane, berm, and lip live in Lobby/HomeGraybox (same blocks as the lobby).
	-- The match only pins the HP bar to the fort lip. Path length is unchanged.
	local hpAnchor = HomeGraybox.attachHpBar(folder, BASE_LINE_Z)
	session.hpAnchor = hpAnchor
	local baseLabel = if hpAnchor ~= nil then hpAnchor.label else nil
	session.baseLabel = baseLabel

	local attackers = {}
	local rangeClasses = {}
	for index, instance in squad do
		rangeClasses[index] = bundle.pets.byId[instance.pet_id].range_class
	end
	local slotXs = WaveRunner.assignSlotXs(rangeClasses)
	local tiers = sizeTiers()
	for index, instance in squad do
		local template = bundle.pets.byId[instance.pet_id]
		local x = slotXs[index]
		local scale = tiers.scaleOf(instance.size_tier, "battle")
		local sx, sy, sz = tiers.battleSize(scale)
		local cy = tiers.centerY(scale)
		local pos = origin + Vector3.new(x, cy, PET_Z)
		local body = part(folder, template.id, Vector3.new(sx, sy, sz), pos, colorFor(instance.element_mutation))
		-- Face the north entry (-Z). Do not retarget this toward leakers past the row.
		body.CFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
		part(
			folder,
			template.id .. "_face",
			Vector3.new(0.45, 0.45, 0.7),
			pos + Vector3.new(0, sy * 0.12, -(sz / 2) - 0.2),
			colorFor(instance.element_mutation)
		)
		local nameplate = label(body, template.display_name, tiers.nameplateStuds(scale))
		local nameBoard = nameplate.Parent
		if nameBoard ~= nil and nameBoard:IsA("BillboardGui") then
			nameBoard.Size = UDim2.fromOffset(180, 52)
			nameBoard.StudsOffset = Vector3.new(0, sy * 0.55 + 1.6, 0)
		end
		attackers[index] = {
			instance = instance,
			template = template,
			x = x,
			z = PET_Z,
			part = body,
			scale = scale,
			cooldown = 0.4,
		}
		CombatVfx.sizeSilhouette(body, scale)
	end

	local function teleport(cf: CFrame)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.CFrame = cf
		end
	end
	-- Keep the avatar in the south pen so it does not stand on the lane.
	teleport(CFrame.new(origin + Vector3.new(0, 6, HomeGraybox.SPAWN_Z)))

	session.public = {
		active = true,
		wave = 1,
		waveCount = #map.waves,
		baseHp = session.baseHp,
		baseMax = session.baseMax,
		status = "fighting",
		focus = { origin.X, origin.Y, origin.Z },
		rogueOffer = nil,
		matchSeq = session.matchSeq,
		bossWarn = nil,
		bossMarkerType = nil,
		drawUiState = "Hidden",
		bossTelegraph = nil,
		sceneMode = "combat",
		shield = ShieldHud.buildState(session, deps.bundle.constants, session.squad),
	}
	deps.push(player)

	local function refreshPublic()
		session.public.baseHp = math.max(0, math.floor(session.baseHp))
		session.public.baseMax = session.baseMax
		session.public.wave = session.waveIndex
		session.public.shield = ShieldHud.buildState(session, constants, session.squad)
		session.public.boost = FrontlineBoost.publicState(session, os.clock(), os.time())
		if baseLabel ~= nil then
			baseLabel.Text = string.format("第 %d 波  基地 %d/%d", session.waveIndex, session.public.baseHp, session.baseMax)
		end
		HomeGraybox.setHpBar(session.hpAnchor, session.public.baseHp, session.baseMax, session.waveIndex)
	end

	local debugTickWavesLeft = 3
	for _, wave in map.waves do
		if session.cancelled or session.baseHp <= 0 or player.Parent == nil then
			break
		end
		session.waveIndex = wave.index
		session.baseHp = BaseHp.beginWave(session.baseHp, wave.index)
		session.public.status = "fighting"
		session.drawSeq = (session.drawSeq or 0) + 1
		BossReadable.applyRunReset(session.public)
		session.bossCastSeq = (session.bossCastSeq or 0) + 1
		deps.log(string.format("第 %d / %d 波", wave.index, #map.waves))
		refreshPublic()
		deps.push(player)
		-- Per-wave gap (Constants.WAVE_GAP_SEC); sliced so a cancel is not held up.
		local gapLeft = constants.waveGapFor(wave.index)
		while gapLeft > 0 and not session.cancelled and player.Parent ~= nil do
			local slice = math.min(0.5, gapLeft)
			task.wait(slice)
			gapLeft -= slice
		end
		local waveClockStart = os.clock()

		-- BR-01/02 (VFX-11): warn BEFORE queue/spawn (wave>=5 boss cadence only).
		-- Placed above `local queue` so wave_v2 spawn-spacing static check stays valid.
		if
			WaveRunner.isBossWave(wave.index, constants.BOSS_MIN_WAVE, constants.BOSS_EVERY_WAVES)
			and BossReadable.shouldWarn(wave.index, constants.BOSS_MIN_WAVE)
		then
			session.public.bossWarn = {
				text = BossReadable.bossWarnText,
				duration = BossReadable.WARN_DURATION,
			}
			CombatVfx.bossWarn(folder, session.public.bossWarn)
			deps.log(BossReadable.bossWarnText)
			refreshPublic()
			deps.push(player)
			task.wait(BossReadable.WARN_DURATION)
			session.public.bossWarn = nil
			refreshPublic()
			deps.push(player)
		end

		-- BR-04/05/06 (VFX-18): boss cast timer. Cells drive both marker and hit test.
		local bossCastTimer = BossReadable.SKILL_CD_START
		local function castBossSkill(boss)
			session.bossCastSeq = (session.bossCastSeq or 0) + 1
			local seq = session.bossCastSeq
			local skillName = BossReadable.skillName
			local pub = BossReadable.buildTelegraphPublic(boss.x, boss.z, skillName)
			local cells = pub.telegraphCells
			session.public.bossTelegraph = pub
			CombatVfx.bossTelegraph(folder, cells, skillName, origin, BossReadable.TELEGRAPH_DURATION)
			deps.log("Boss 技能：" .. skillName)
			deps.push(player)
			task.spawn(function()
				task.wait(BossReadable.TELEGRAPH_DURATION)
				if session.bossCastSeq ~= seq or session.cancelled or folder.Parent == nil then
					return
				end
				local hitNames = {}
				for _, attacker in attackers do
					if BossReadable.cellContains(cells, attacker.x, attacker.z) then
						local at = if attacker.part
							then attacker.part.Position
							else origin + Vector3.new(attacker.x, 2, attacker.z)
						CombatVfx.bossSkillHit(folder, at)
						CombatVfx.hurt(folder, at, attacker.scale)
						table.insert(hitNames, attacker.template.display_name)
					end
				end
				if BossReadable.cellContains(cells, 0, BASE_LINE_Z) then
					local at = origin + Vector3.new(0, 2, BASE_LINE_Z)
					CombatVfx.bossSkillHit(folder, at)
					CombatVfx.hurt(folder, at)
					table.insert(hitNames, "基地")
				end
				if #hitNames > 0 then
					deps.log(skillName .. " 命中：" .. table.concat(hitNames, "、"))
				else
					deps.log(skillName .. " 未命中")
				end
				session.public.bossTelegraph = nil
				deps.push(player)
			end)
		end

		local enemies = {}
		local queue = {}
		for _, group in wave.enemies do
			local template = bundle.enemies.byId[group.enemy_id]
			local count = WaveRunner.minionCount(group.count, wave.minion_count_mult, template.is_boss == true)
			for _ = 1, count do
				table.insert(queue, template)
			end
		end
		-- E-BOSS-01/02: inject boss / elite (deduped against configured waves).
		if WaveRunner.isBossWave(wave.index, constants.BOSS_MIN_WAVE, constants.BOSS_EVERY_WAVES) then
			local hasBoss = false
			for _, template in queue do
				if template.is_boss == true then
					hasBoss = true
					break
				end
			end
			if not hasBoss then
				table.insert(queue, bundle.enemies.byId.br_kiln_king)
			end
			session.public.bossMarkerType = "size_tag" -- BR-03: size + Boss· label
			deps.log("Boss 来袭！")
		end
		if WaveRunner.isEliteWave(wave.index, constants.BOSS_MIN_WAVE, constants.ELITE_EVERY_WAVES) then
			local source = nil
			for _, template in queue do
				if template.is_boss ~= true then
					source = template
					break
				end
			end
			source = source or bundle.enemies.byId.br_mud_skip
			if source ~= nil then
				local elite = table.clone(source)
				elite.is_elite = true
				elite.base_hp = math.floor(source.base_hp * constants.ELITE_HP_MULT)
				elite.display_name = source.display_name .. "·精英"
				table.insert(queue, 1, elite)
				deps.log("精英出现")
			end
		end
		local spawned = 0
		local tick = constants.MATCH_TICK
		local intervalTicks = WaveRunner.spawnIntervalTicks(constants.spawnIntervalFor(wave.index), tick)
		local ticksUntilSpawn = 0
		local debugWave = constants.DEBUG_WAVE_TIMING == true
		local debugMelee = constants.DEBUG_MELEE_CONTACT == true
		local waveTicks = 0
		local waitCount = 0
		local waitWall = 0
		local waveStart = if debugWave then os.clock() else 0
		local spawnAt: { number } = {}
		local recordTicks = debugWave and debugTickWavesLeft > 0
		local tickDt: { number } = {}
		local tickMark = 0
		local meleeSwings: { { label: string, count: number } } = {}
		local meleeSwingOf: { [any]: { label: string, count: number } } = {}
		local meleeHits: { { id: string, spawnIndex: number, count: number } } = {}
		local meleeHitOf: { [any]: { id: string, spawnIndex: number, count: number } } = {}
		if debugMelee then
			for _, attacker in attackers do
				if attacker.template.range_class == "Melee" then
					local instanceId = attacker.instance.instance_id
					local petLabel = attacker.template.id
					if instanceId ~= nil then
						petLabel ..= "#" .. tostring(instanceId)
					end
					local swing = { label = petLabel, count = 0 }
					table.insert(meleeSwings, swing)
					meleeSwingOf[attacker] = swing
				end
			end
		end
		if CombatVfx.rangeDebug then
			for _, attacker in attackers do
				if attacker.part then
					local preview =
						deps.combat(profile, attacker.instance, bundle, attacker.template.element, session.mods, nil)
					CombatVfx.rangeRing(folder, attacker.part.Position, preview.range)
				end
			end
		end
		local function spawnNext()
			local template = table.remove(queue, 1)
			if template == nil then
				return
			end
			spawned += 1
			if debugWave then
				table.insert(spawnAt, os.clock())
			end
			-- move_speed is studs per tick-second (enemy.z += speed * MATCH_TICK below).
			-- hp_mult stacks on 1+(wave-1)*0.08. Boss hp stays base_hp.
			local hp = WaveRunner.enemyHp(template.base_hp, wave.index, template.is_boss == true, wave.hp_mult)
			local x = WaveRunner.enemyLaneX(spawned)
			local z = WaveRunner.enemySpawnZ(spawned)
			local isBoss = template.is_boss == true
			local isElite = template.is_elite == true
			local size = if isBoss
				then Vector3.new(6, 7, 6)
				elseif isElite then Vector3.new(2.6, 2.6, 2.6) * constants.ELITE_SIZE_MULT
				else Vector3.new(2.6, 2.6, 2.6)
			local color = colorFor(template.element)
			if isElite then
				color = color:Lerp(Color3.new(0, 0, 0), 0.35)
			end
			local spawnPos = origin + Vector3.new(x, size.Y / 2, z)
			local body = part(folder, template.id, size, spawnPos, color)
			body.CFrame = CFrame.lookAt(spawnPos, spawnPos + Vector3.new(0, 0, 1))
			local tag = if isBoss then "Boss·" elseif isElite then "精英·" else ""
			label(body, tag .. template.display_name, size.Y / 2 + 1.2)
			if isElite and not isBoss then
				CombatVfx.eliteMarker(body)
			end
			table.insert(enemies, {
				id = template.id,
				isBoss = isBoss,
				isElite = isElite,
				element = template.element,
				alive = true,
				hp = hp,
				speed = template.move_speed,
				damage = template.base_damage,
				x = x,
				z = z,
				spawnZ = z,
				slowMul = 1,
				slowUntil = 0,
				part = body,
			})
			if debugMelee then
				local enemy = enemies[#enemies]
				local hit = { id = template.id, spawnIndex = spawned, count = 0 }
				table.insert(meleeHits, hit)
				meleeHitOf[enemy] = hit
			end
		end

		while not session.cancelled and session.baseHp > 0 and player.Parent ~= nil do
			if debugWave then
				if recordTicks then
					local now = os.clock()
					if waveTicks > 0 then
						table.insert(tickDt, now - tickMark)
					end
					tickMark = now
				end
				waveTicks += 1
			end
			if #queue > 0 then
				local spawnNow
				spawnNow, ticksUntilSpawn = WaveRunner.advanceSpawnClock(ticksUntilSpawn, intervalTicks)
				if spawnNow then
					spawnNext()
				end
			end
			local alive = 0
			local holding = 0
			local nextSlot = 0
			for _, enemy in enemies do
				if enemy.alive and enemy.holding == true then
					holding += 1
				end
				if type(enemy.holdSlot) == "number" and enemy.holdSlot + 1 > nextSlot then
					nextSlot = enemy.holdSlot + 1
				end
			end
			if session.hasInvuln == true then
				if type(session.invulnLeft) == "number" and session.invulnLeft > 0 then
					session.invulnLeft -= tick
					if session.invulnLeft <= 0 then
						session.invulnLeft = 0
						CombatVfx.shieldWindow(folder, origin + Vector3.new(0, 0, BASE_LINE_Z), "close", session)
					end
				else
					session.invulnCd = (
						if type(session.invulnCd) == "number" then session.invulnCd else constants.INVULN_CD
					) - tick
					if session.invulnCd <= 0 then
						session.invulnLeft = constants.INVULN_DURATION
						session.invulnCd = constants.INVULN_CD
						CombatVfx.shieldWindow(folder, origin + Vector3.new(0, 0, BASE_LINE_Z), "open", session)
						-- E-VALID-SHIELD VH-11: mark done_shield only when primed h_shield (T0 ok; no paid skin gate).
						if ValidationProgress.onShieldWindowOpen(profile) then
							session.public.validProgress = ValidationProgress.view(profile)
						end
					end
				end
			end
			FrontlineBoost.tick(session, tick, os.clock())
			local attackLane = {
				interval = constants.ENEMY_ATK_INTERVAL,
				lineZ = BASE_LINE_Z, -- tip 46
				approach = 1, -- edir
				thorns = session.mods.thorns or 0,
				reduce = session.shieldReduce or 0,
				invuln = type(session.invulnLeft) == "number" and session.invulnLeft > 0,
				holding = holding,
				nextSlot = nextSlot,
				waiters = 0, -- reset every tick
			}
			for _, enemy in enemies do
				if enemy.alive then
					alive += 1
					if os.clock() > enemy.slowUntil then
						enemy.slowMul = 1
					end
					local dealt = BaseAttack.step(enemy, tick, attackLane)
					if dealt > 0 then
						session.baseHp -= dealt
						local vfxAt = origin + Vector3.new(enemy.x, 2, BASE_LINE_Z)
						CombatVfx.hurt(folder, vfxAt)
						CombatVfx.damageNumber(folder, vfxAt, dealt, true, nil, "normal")
						HomeGraybox.flashLip(session.hpAnchor)
						HomeGraybox.setHpBar(session.hpAnchor, session.baseHp, session.baseMax, session.waveIndex)
						if attackLane.reduce > 0 then
							CombatVfx.shieldWindow(folder, origin + Vector3.new(0, 0, BASE_LINE_Z), "pulse", session)
						end
					end
					if enemy.part then
						local stepPos = origin + Vector3.new(enemy.x, enemy.part.Size.Y / 2, enemy.z)
						enemy.part.CFrame = CFrame.lookAt(stepPos, stepPos + Vector3.new(0, 0, 1))
					end
				end
			end
			local liveBoss = nil
			for _, enemy in enemies do
				if enemy.alive and enemy.isBoss then
					liveBoss = enemy
					break
				end
			end
			if liveBoss ~= nil then
				bossCastTimer -= tick
				if bossCastTimer <= 0 then
					bossCastTimer = BossReadable.SKILL_CD + BossReadable.TELEGRAPH_DURATION
					castBossSkill(liveBoss)
				end
			elseif session.public.bossTelegraph ~= nil then
				session.bossCastSeq = (session.bossCastSeq or 0) + 1
				session.public.bossTelegraph = nil
			end
			if alive == 0 and #queue == 0 then
				CombatVfx.waveClear(folder, origin + Vector3.new(0, 0, BASE_LINE_Z))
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
						local preview =
							deps.combat(profile, attacker.instance, bundle, enemy.element, session.mods, nil)
						-- Pets stay anchored. attack_range is the whole engagement:
						-- ranged classes fire while the enemy is still up the lane,
						-- melee only connects once the enemy has closed in.
						local reach = preview.range
						local distSq = WaveRunner.dist2(attacker.x, attacker.z, enemy.x, enemy.z)
						if BaseAttack.selectable(enemy, distSq, reach) then
							table.insert(inRange, { enemy = enemy, attack = preview })
						end
					end
				end
				if #inRange == 0 then
					continue
				end
				table.sort(inRange, function(a, b)
					return a.enemy.z > b.enemy.z
				end)
				local primary = inRange[1]
				local attack = primary.attack
				attacker.cooldown = FrontlineBoost.scaleCooldown(session, attack.cooldown, os.clock())
				local mode = attack.hit.mode
				local countMelee = debugMelee and attacker.template.range_class == "Melee"
				if countMelee then
					local swing = meleeSwingOf[attacker]
					if swing then
						swing.count += 1
					end
				end
				local function strike(entry, amount)
					local enemy = entry.enemy
					if countMelee then
						local hit = meleeHitOf[enemy]
						if hit then
							hit.count += 1
						end
					end
					local executed = false
					if attack.hit.execute ~= nil then
						local mult = GemTraits.executeRoll(attack.hit.execute, enemy, os.clock(), deps.rng)
						if mult > 1 then
							executed = true
							amount *= mult
							CombatVfx.emit(
								"vfx_execute",
								{ mult = mult, amount = amount, elite = enemy.isElite == true }
							)
						end
					end
					enemy.hp -= amount
					local strikePos = if enemy.part
						then enemy.part.Position
						else origin + Vector3.new(enemy.x, 2, enemy.z)
					local floatKind = if enemy.hp <= 0 then "kill" else "normal"
					if attack.crit_active == true then
						floatKind = "crit" -- transitional: crit-chance card active (no RNG crit yet)
					end
					if executed then
						floatKind = "execute"
					end
					CombatVfx.damageNumber(folder, strikePos, amount, false, ENEMY_VFX_SCALE, floatKind)
					if attack.hit.slow_mul < 1 then
						enemy.slowMul = attack.hit.slow_mul
						enemy.slowUntil = os.clock() + attack.hit.slow_time
					end
					if attacker.template.range_class == "Melee" then
						-- Melee: ring flash at the strike point, no flying bolt.
						local color = colorFor(attack.element)
						CombatVfx.meleeSwing(folder, strikePos, color)
						CombatVfx.hit(folder, strikePos, color, ENEMY_VFX_SCALE)
					elseif enemy.part and attacker.part then
						local fromPos = attacker.part.Position
						local toPos = enemy.part.Position
						local offset = toPos - fromPos
						local distance = offset.Magnitude
						local life = WaveRunner.projectileLife(distance)
						local length = WaveRunner.projectileLength()
						local aim = toPos
						if distance < 0.05 then
							aim = fromPos + Vector3.new(0, 0, -1)
						end
						local color = colorFor(attack.element)
						local bolt = CombatVfx.pooledPart(folder, "plain", life, function(b: any)
							b.Name = attack.projectile
							b.Shape = Enum.PartType.Block
							-- Size.Z lies on the look axis, so the body is long along the shot.
							b.Size = Vector3.new(0.35, 0.35, length)
							b.Color = color
							color = CombatVfx.styleBolt(b, color, length) or color
							b.Transparency = 0
							b.CFrame = CFrame.lookAt(fromPos, aim)
						end)
						if bolt ~= nil then
							CombatVfx.projectileTrail(bolt, color, length)
						end
						if bolt ~= nil and distance >= 0.05 then
							local tween = game:GetService("TweenService"):Create(
								bolt,
								TweenInfo.new(life, Enum.EasingStyle.Linear),
								{ CFrame = CFrame.lookAt(toPos, toPos + offset) }
							)
							tween:Play()
							CombatVfx.onRelease(bolt, function()
								tween:Cancel()
							end)
						end
						local flashAt = toPos
						task.delay(life, function()
							if folder.Parent == nil then
								return
							end
							CombatVfx.pooledPart(folder, "plain", 0.15, function(flash: any)
								flash.Name = "HitFlash"
								flash.Shape = Enum.PartType.Ball
								flash.Size = Vector3.new(1.6, 1.6, 1.6)
								flash.Color = color
								flash.Transparency = 0
								flash.CFrame = CFrame.new(flashAt)
							end)
							CombatVfx.hit(folder, flashAt, color, ENEMY_VFX_SCALE)
						end)
					else
						-- No world parts (lune / headless): still flash so VFX-01/04 are not silent.
						CombatVfx.hit(folder, strikePos, colorFor(attack.element), ENEMY_VFX_SCALE)
					end
					if enemy.hp <= 0 and enemy.alive then
						killEnemy(player, session, enemy, deps)
					elseif attack.hit.warp ~= nil then
						-- Control only: pushes enemy.z back. Never marks the enemy unselectable.
						local pushed = GemTraits.warpRoll(attack.hit.warp, enemy, os.clock(), deps.rng)
						if pushed > 0 and enemy.part then
							enemy.part.Position = origin + Vector3.new(enemy.x, enemy.part.Size.Y / 2, enemy.z)
							CombatVfx.landingRing(folder, enemy.part.Position, colorFor(attack.element))
						end
					end
				end

				if mode == "aoe" then
					local aoePos = if primary.enemy.part
						then primary.enemy.part.Position
						else origin + Vector3.new(primary.enemy.x, 0.2, primary.enemy.z)
					CombatVfx.landingRing(folder, aoePos, colorFor(attack.element))
					local radius = attack.hit.aoe_radius
					for _, entry in inRange do
						-- With a gem radius the ring is a circle around the primary; pet-native AoE keeps all in range.
						if
							radius == nil
							or WaveRunner.dist2(primary.enemy.x, primary.enemy.z, entry.enemy.x, entry.enemy.z)
								<= radius * radius
						then
							strike(entry, entry.attack.damage * attack.hit.aoe_factor)
						end
					end
				elseif mode == "pierce" then
					local count = attack.hit.pierce_count
					for index = 1, math.min(count, #inRange) do
						strike(inRange[index], attack.damage)
					end
				elseif (attack.hit.pellets or 1) > 1 then
					-- Volley: pellet i takes the i-th First target, wrapping back to the primary.
					for pellet = 1, attack.hit.pellets do
						strike(inRange[(pellet - 1) % #inRange + 1], attack.damage)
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
			local waitStart = if debugWave then os.clock() else nil
			task.wait(tick)
			if waitStart ~= nil then
				waitWall += os.clock() - waitStart
				waitCount += 1
			end
		end
		-- Clear floor: pad a quick clear up to CLEAR_MIN_SEC before the next gap. Not a timeout.
		if session.baseHp > 0 and wave.index < #map.waves then
			local padLeft = WaveRunner.clearPadSec(constants.clearMinFor(wave.index), os.clock() - waveClockStart)
			while padLeft > 0 and not session.cancelled and player.Parent ~= nil do
				local slice = math.min(0.5, padLeft)
				task.wait(slice)
				padLeft -= slice
			end
		end
		if recordTicks and waveTicks > 0 then
			table.insert(tickDt, os.clock() - tickMark)
			debugTickWavesLeft -= 1
		end
		if debugWave then
			print(WaveRunner.formatWaveDebug({
				match = slotSerial,
				wave = wave.index,
				ticks = waveTicks,
				waits = waitCount,
				wall = os.clock() - waveStart,
				waitWall = waitWall,
				matchTick = tick,
				spawnInterval = constants.spawnIntervalFor(wave.index),
				spawnAt = spawnAt,
				waveStart = waveStart,
			}))
			if recordTicks then
				print(WaveRunner.formatWaveTicksDebug({
					match = slotSerial,
					wave = wave.index,
					firstSpawn = spawnAt[1],
					tickDt = tickDt,
				}))
			end
		end
		if debugMelee then
			print(WaveRunner.formatMeleeDebug({
				match = slotSerial,
				wave = wave.index,
				swings = meleeSwings,
				hits = meleeHits,
			}))
		end
	end

	local function endAnalytics(): any
		local dur = WaveRunner.matchDurationSec(session.startedAt, os.clock())
		return WaveRunner.buildMatchEndAnalytics(map.id, dur, session.waveIndex)
	end
	local cleared = session.baseHp > 0 and not session.cancelled and player.Parent ~= nil
	BaseSkins.recordWave(profile, if cleared then session.waveIndex else session.waveIndex - 1)
	FrontlineBoost.clear(session)
	session.public.active = false
	session.drawSeq = (session.drawSeq or 0) + 1
	BossReadable.applyRunReset(session.public, session)
	session.public.status = if cleared then "victory" else "defeat"
	if session.validationRow ~= nil then
		session.public.failHint = session.validationRow.fail_hint
		session.public.cardHint = session.validationRow.card_hint
		session.public.safeZoneHint = session.validationRow.safe_zone_hint
	end
	session.public.validProgress = ValidationProgress.view(profile)
	session.public.rogueOffer = nil
	refreshPublic()
	if player.Parent ~= nil then
		local coinMult = deps.coinMult()
		local tokenMult = deps.tokenMult()
		if cleared then
			-- Per-stage payout: stageGold(n) for the n-th clear; replaces the flat MATCH_CLEAR_COINS.
			local clearGold = constants.clearGold((profile.stats.matches or 0) + 1)
			profile.coins += math.floor(clearGold * coinMult + 0.5)
			profile.egg_tokens += math.floor(constants.MATCH_CLEAR_TOKENS * tokenMult + 0.5)
			profile.stats.matches += 1
			deps.log("草地关隘清空。")
			deps.analytics("match_victory", endAnalytics())
		else
			profile.coins += math.floor(constants.MATCH_FAIL_COINS * coinMult + 0.5)
			deps.log("基地被突破了，带回了一点金币。")
			deps.analytics("match_defeat", endAnalytics())
		end
		deps.push(player)
		task.wait(1.5)
		teleport(CFrame.new(0, 6, HomeGraybox.SPAWN_Z))
	end
	if folder.Parent then
		CombatVfx.releaseOwner(folder)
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

function WaveRunner.submitCard(player: Player, cardId: string, offerId: any): boolean
	local session = sessions[player]
	if session == nil or session.waiting ~= true or type(cardId) ~= "string" then
		return false
	end
	if not RogueOffer.pickBelongs(session.public and session.public.rogueOffer, offerId) then
		return false
	end
	session.chosenCard = cardId
	session.waiting = false
	return true
end

-- E-FRONTLINE-BOOST-01: server-authoritative trigger. Returns ok, reason.
function WaveRunner.requestBoost(player: Player): (boolean, string?)
	local session = sessions[player]
	if session == nil or session.public == nil or session.public.active ~= true then
		return false, "not_in_combat"
	end
	local ok, reason = FrontlineBoost.request(session, os.clock())
	session.public.boost = FrontlineBoost.publicState(session, os.clock(), os.time())
	-- E-VALID-BOOST VH-14: mark done_boost only when primed h_boost and request opened the speed window.
	if ok == true and type(session.profile) == "table" then
		if ValidationProgress.onBoostActivated(session.profile) then
			session.public.validProgress = ValidationProgress.view(session.profile)
		end
	end
	return ok, reason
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
	local fielded = fieldSquad(profile, deps.bundle)
	local squad = PlayScene.combatSquad(fielded)
	if #squad == 0 then
		return false, "no_pets"
	end
	if not displayBase().tryEnter(player) then
		return false, "scene_busy"
	end
	local total = BaseHp.total(squad, deps.bundle)
	local levelId = ValidationLevel.normalizeId(deps.levelId)
	local map, resolvedId = ValidationLevel.resolveMap(deps.bundle, levelId)
	local levelRow = ValidationLevel.row(deps.bundle, resolvedId)
	local constants = deps.bundle.constants
	nextMatchSeq += 1
	local session = {
		cancelled = false,
		waiting = false,
		baseHp = total,
		baseMax = total,
		kills = 0,
		lastOfferAt = 0,
		matchSeq = nextMatchSeq,
		waveIndex = 1,
		startedAt = os.clock(),
		mods = {},
		squad = squad,
		public = nil,
		levelId = resolvedId,
		map = map,
		validationRow = levelRow,
		validationRules = ValidationLevel.sessionRules(levelRow),
		profile = profile, -- E-VALID-BOOST: requestBoost needs profile for done_boost hook
	}
	-- E-VALID-SKIN: prime profile.validProgress context (skin levels only write done_skin later).
	if ValidationLevel.isValidation(resolvedId) then
		ValidationProgress.prime(profile, resolvedId)
	else
		ValidationProgress.clearActive(profile)
	end
	for key, value in BaseSkins.sessionFields(profile, deps.bundle.flags, constants) do
		session[key] = value
	end
	session.public = {
		active = true,
		wave = 1,
		waveCount = if map and map.waves then #map.waves else 1,
		baseHp = total,
		baseMax = total,
		status = "fighting",
		focus = { 0, 0, 0 },
		rogueOffer = nil,
		matchSeq = session.matchSeq,
		bossWarn = nil,
		bossMarkerType = nil,
		drawUiState = "Hidden",
		bossTelegraph = nil,
		sceneMode = "combat",
		shield = ShieldHud.buildState(session, constants, squad),
		levelId = resolvedId,
		cardHint = if levelRow then levelRow.card_hint else nil,
		failHint = if levelRow then levelRow.fail_hint else nil,
		safeZoneHint = if levelRow then levelRow.safe_zone_hint else nil,
		validationRequired = if levelRow then levelRow.required == true else false,
		validationExits = if levelRow then levelRow.exits else { "skip", "retry" },
		pvpKeyVisible = ValidationLevel.pvpKeyVisible(levelRow, deps.bundle.flags, profile),
		validProgress = ValidationProgress.view(profile),
	}
	BossReadable.applyRunReset(session.public)
	FrontlineBoost.init(session, deps.bundle.flags)
	session.public.boost = FrontlineBoost.publicState(session, os.clock(), os.time())
	sessions[player] = session
	local spawnMatch = if type(deps.spawn) == "function" then deps.spawn else task.spawn
	spawnMatch(function()
		local ok, err = pcall(function()
			run(player, profile, session, deps)
		end)
		if session.folder then
			CombatVfx.releaseOwner(session.folder)
			session.folder:Destroy()
		end
		sessions[player] = nil
		displayBase().leave(player)
		if not ok then
			warn("[CutePetsVsBrainrot] match failed ", err)
			deps.log("战斗中断了。")
		end
		if player.Parent then
			displayBase().sync(profile, deps.bundle)
			deps.push(player)
		end
	end)
	return true, "ok"
end

return WaveRunner
