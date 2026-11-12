--!strict
-- Roblox glue for StealService: greybox nest + guard Parts, server Heartbeat chase, carry slowdown.
-- Greybox only (ART-R): plain silhouette blocks, no themed props (see notes checklist).
-- Headless (Lune): install() is a no-op; use StealService directly.

local StealService = require(script.Parent.StealService)

local GuardNestService = {}

GuardNestService.world = StealService.newWorld()

local BASE_WALK = 16
-- M2 producer ask: guard greybox much bigger than M1's (4, 6, 4) for pressure; ~2x player height.
GuardNestService.GUARD_SIZE = Vector3.new(7, 11, 7)
local pvpRing = false
local folder: any = nil
local parts: any = {}
local conn: any = nil

local COLOR_NEST = Color3.fromRGB(96, 92, 104)
local COLOR_EGG_FULL = Color3.fromRGB(250, 236, 170)
local COLOR_EGG_EMPTY = Color3.fromRGB(45, 45, 52)
local COLOR_GUARD = Color3.fromRGB(150, 70, 70)
local COLOR_GROUND = Color3.fromRGB(255, 200, 80)
local COLOR_PEN = Color3.fromRGB(110, 200, 170)
-- LS2-01: bright cyan + Neon + low transparency so the safe area reads against the ground at a glance.
local COLOR_SAFE_RING = Color3.fromRGB(0, 235, 255)
local SAFE_RING_TRANSPARENCY = 0.1

function GuardNestService.posOf(player: Player): any
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	return { x = root.Position.X, z = root.Position.Z }
end

local function mk(name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = folder
	return p
end

local function setShown(on: boolean)
	for _, p in parts do
		if p.Name == "PenZone" then
			p.Transparency = if on then 0.7 else 1
		elseif p.Name == "SafeRing" then
			p.Transparency = if on and pvpRing then SAFE_RING_TRANSPARENCY else 1
		elseif p.Name == "GroundEgg" then
			-- visibility handled in refresh
		else
			p.Transparency = if on then 0 else 1
		end
	end
end

local function refresh(shown: boolean)
	local world = GuardNestService.world
	setShown(shown)
	if not shown then
		parts.GroundEgg.Transparency = 1
		return
	end
	parts.EggSocket.Color = if world.nest.has_egg then COLOR_EGG_FULL else COLOR_EGG_EMPTY
	parts.EggSocket.Size = if world.nest.has_egg then Vector3.new(2.4, 2.4, 2.4) else Vector3.new(2.4, 0.4, 2.4)
	parts.Guard.Position = Vector3.new(world.guard.x, GuardNestService.GUARD_SIZE.Y / 2, world.guard.z)
	local g = world.ground
	if g ~= nil then
		parts.GroundEgg.Position = Vector3.new(g.x, 1.2, g.z)
		parts.GroundEgg.Transparency = 0
	else
		parts.GroundEgg.Transparency = 1
	end
end

local function build(flags: any)
	local Workspace = game:GetService("Workspace")
	folder = Instance.new("Folder")
	folder.Name = "GuardNest"
	folder.Parent = Workspace
	local n = StealService.NEST_POS
	local pen = StealService.PEN_POS
	parts.NestBody = mk("NestBody", Vector3.new(7, 2.5, 7), COLOR_NEST)
	parts.NestBody.Position = Vector3.new(n.x, 1.25, n.z)
	parts.NestBody.CanCollide = true
	parts.EggSocket = mk("EggSocket", Vector3.new(2.4, 2.4, 2.4), COLOR_EGG_FULL, Enum.PartType.Ball)
	parts.EggSocket.Position = Vector3.new(n.x, 3.7, n.z)
	parts.Guard = mk("Guard", GuardNestService.GUARD_SIZE, COLOR_GUARD) -- greybox, deliberately imposing
	parts.GroundEgg = mk("GroundEgg", Vector3.new(2, 2.4, 2), COLOR_GROUND, Enum.PartType.Ball)
	parts.GroundEgg.Transparency = 1
	parts.PenZone = mk("PenZone", Vector3.new(StealService.PEN_RADIUS * 2, 0.2, StealService.PEN_RADIUS * 2), COLOR_PEN)
	parts.PenZone.Position = Vector3.new(pen.x, 0.1, pen.z)
	parts.PenZone.Transparency = 0.7
	-- M2 safe zone = the Pen circle (PvpService.inSafeZone). The colour ring marks its edge; shown only when PVP is live.
	pvpRing = flags.MVP_STEAL_PVP == true and flags.KIDS_MODE ~= true
	parts.SafeRing = mk(
		"SafeRing",
		Vector3.new(0.4, StealService.PEN_RADIUS * 2 + 2, StealService.PEN_RADIUS * 2 + 2),
		COLOR_SAFE_RING,
		Enum.PartType.Cylinder
	)
	parts.SafeRing.Material = Enum.Material.Neon
	parts.SafeRing.CanCollide = false -- LS2-03: never blocks the path or the 开始防守 CTA
	parts.SafeRing.CFrame = CFrame.new(pen.x, 0.05, pen.z) * CFrame.Angles(0, 0, math.rad(90))
	refresh(true)
end

-- Z5/Z6 are not Spawned until shown, and are Destroyed again when hidden (U1: no grey locked walls).
local function destroyZones()
	if folder ~= nil then
		folder:Destroy()
	end
	folder = nil
	table.clear(parts)
end

-- Short floating "掉蛋了" text at the trip spot (server-made, greybox; auto-removed).
function GuardNestService.flashDrop(pos: any)
	if folder == nil or pos == nil then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "TripFlash"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = Vector3.new(pos.x, 6, pos.z)
	anchor.Parent = folder
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "掉蛋了"
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = COLOR_GROUND
	text.Parent = gui
	local hl = Instance.new("Highlight")
	hl.FillColor = COLOR_GROUND
	hl.FillTransparency = 0.6
	hl.Parent = parts.GroundEgg
	task.delay(1.5, function()
		anchor:Destroy()
		hl:Destroy()
	end)
end

-- deps: { flags, profiles, isInCombat(player), anyCombat(): boolean, onDrop(player) }
function GuardNestService.install(deps: any)
	if conn ~= nil then
		return
	end
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local Workspace = game:GetService("Workspace")
	local old = Workspace:FindFirstChild("GuardNest")
	if old then
		old:Destroy()
	end
	if deps.flags.MVP_STEAL_PVE ~= true then
		return -- flag off: nest never appears, no loop, nothing to interact with (SE-14)
	end
	local acc = 0
	conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then
			return
		end
		local step = acc
		acc = 0
		local now = os.clock()
		local carriers = {}
		local anyUnlocked = false
		for _, player in Players:GetPlayers() do
			local profile = deps.profiles.get(player)
			if profile ~= nil then
				anyUnlocked = anyUnlocked or StealService.unlocked(profile)
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					local want = BASE_WALK * StealService.speedMult(profile)
					if
						hum.WalkSpeed ~= want
						and (profile.carrying_egg ~= nil or hum.WalkSpeed == BASE_WALK * StealService.CARRY_SPEED_MULT)
					then
						hum.WalkSpeed = want
					end
				end
				if profile.carrying_egg ~= nil then
					table.insert(carriers, {
						userId = player.UserId,
						profile = profile,
						pos = GuardNestService.posOf(player),
						inCombat = deps.isInCombat(player),
						player = player,
					})
				end
			end
		end
		local dropped = StealService.guardStep(GuardNestService.world, carriers, step, now)
		for _, userId in dropped do
			for _, c in carriers do
				if c.userId == userId then
					deps.onDrop(c.player)
				end
			end
		end
		-- Authority: PVE on (install gate) ∧ some player unlocked ∧ nobody in Combat.
		local show = not deps.anyCombat() and anyUnlocked
		if show and folder == nil then
			build(deps.flags)
		elseif not show and folder ~= nil then
			destroyZones()
		end
		if folder ~= nil then
			refresh(true)
		end
	end)
end

return GuardNestService
