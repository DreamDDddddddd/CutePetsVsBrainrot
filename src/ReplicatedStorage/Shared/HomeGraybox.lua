--!strict
-- E-PLAY-BASELINE-01 / A-SAE-SKIN-01 visual gray-box.
-- One warm backyard: bowls and eggs in the south pen, nest-fort lip on the
-- existing base line, shell-colored lane running north to a broken entry ring.
-- Does not change pet z, leak z, spawn z, speeds, lane rules, or the steal-nest unlock.
-- Lane width 12 and the drawn bowls are a readability placement, not a new count.

local HomeGraybox = {}

-- North is -Z (combat camera looks this way). South is +Z (pen / camera side).
HomeGraybox.RING_Z = -34
HomeGraybox.LIP_Z = 46
HomeGraybox.LANE_WIDTH = 12
HomeGraybox.FORT_WALL_H = 3.4
HomeGraybox.DISPLAY_Z = 74
HomeGraybox.PEN_Z = 76
HomeGraybox.SPAWN_Z = 80
-- Entry camera looks north, so the right edge of the yard is +X.
-- Not the side-view hill label, and not the east Z5 point further up the lane.
HomeGraybox.INCUBATOR_X = 30
HomeGraybox.Z5_RESERVED = { x = 32, y = 0, z = -8 }
HomeGraybox.Z5_SPAWNED = false

-- Combat camera sits just south of the fort and looks north.
-- Low enough that a deploy stand fills the lower half of the frame, high enough
-- that the entry ring stays above the pets. Not a path-length change.
-- South of the yard, looking north. Pets on the courtyard pads sit in the
-- lower frame. These are not the art-file eye/look numbers (+Z is north there).
HomeGraybox.COMBAT_EYE_Y = 20
HomeGraybox.COMBAT_EYE_Z = 66
HomeGraybox.COMBAT_LOOK_Y = 2
HomeGraybox.COMBAT_LOOK_Z = 16
HomeGraybox.YARD_COUNT = 6
-- Right of the lane, in the south yard, in front of the entry spawn. Not a new camera.
HomeGraybox.STALL_X = 18
HomeGraybox.STALL_Z = 66

local DISPLAY_X = { S1 = -16, S2 = -8, S3 = 0, S4 = 8, S5 = 16 }

function HomeGraybox.displayX(slotId: string): number?
	return DISPLAY_X[slotId]
end

function HomeGraybox.spawnsZ5(): boolean
	return HomeGraybox.Z5_SPAWNED == true
end

-- Six courtyard pads, all south of the base lip. Display only.
-- Index order matches the fielded squad order; it does not change slot count.
function HomeGraybox.yardSlot(index: number): (number, number)
	local i = index
	if i < 1 then
		i = 1
	elseif i > HomeGraybox.YARD_COUNT then
		i = HomeGraybox.YARD_COUNT
	end
	local xs = { -6, -3.6, -1.2, 1.2, 3.6, 6 }
	local zs = { 51.0, 50.2, 49.6, 49.6, 50.2, 51.0 }
	return xs[i], zs[i]
end

-- Counter plaque only: up to three quality lines. Not the full odds table.
function HomeGraybox.qualitySummary(rows: { any }): string
	local parts = {}
	local limit = math.min(3, #rows)
	for i = 1, limit do
		local row = rows[i]
		if type(row) == "table" and type(row.name) == "string" and type(row.pctText) == "string" then
			table.insert(parts, row.name .. " " .. row.pctText)
		end
	end
	if #parts == 0 then
		return "日常蛋"
	end
	return table.concat(parts, " · ")
end

-- Pure check used by the offline test. `anchors` are the live lane numbers.
function HomeGraybox.audit(anchors: {
	spawnZ: number,
	petZ: number,
	lineZ: number,
	laneX: number,
}): { string }
	local problems = {}
	if not (HomeGraybox.RING_Z < anchors.spawnZ) then
		table.insert(problems, "entry ring is not north of the enemy spawn")
	end
	if HomeGraybox.LIP_Z ~= anchors.lineZ then
		table.insert(problems, "fort lip z does not match the base line")
	end
	if not (anchors.spawnZ < anchors.petZ and anchors.petZ < anchors.lineZ) then
		table.insert(problems, "spawn < pet < base line order changed")
	end
	if HomeGraybox.INCUBATOR_X <= 0 then
		table.insert(problems, "incubator bowls are not on the entry's right edge")
	end
	if HomeGraybox.DISPLAY_Z <= anchors.lineZ then
		table.insert(problems, "display nests are not south of the fort")
	end
	if HomeGraybox.COMBAT_EYE_Z <= anchors.lineZ then
		table.insert(problems, "combat camera is not south of the base")
	end
	if HomeGraybox.COMBAT_LOOK_Z >= anchors.lineZ then
		table.insert(problems, "combat camera does not look north up the lane")
	end
	if math.abs(anchors.laneX) > HomeGraybox.LANE_WIDTH / 2 then
		table.insert(problems, "enemy column sits outside the visible lane")
	end
	if HomeGraybox.spawnsZ5() then
		table.insert(problems, "Z5 nest was spawned")
	end
	if HomeGraybox.YARD_COUNT ~= 6 then
		table.insert(problems, "yard pad count is not the existing 6 slots")
	end
	for slot = 1, HomeGraybox.YARD_COUNT do
		local _, slotZ = HomeGraybox.yardSlot(slot)
		if slotZ <= HomeGraybox.LIP_Z then
			table.insert(problems, "yard pad is not south of the base lip")
		end
	end
	if HomeGraybox.STALL_X <= HomeGraybox.LANE_WIDTH / 2 then
		table.insert(problems, "egg stall sits on the lane")
	end
	if HomeGraybox.STALL_Z <= HomeGraybox.LIP_Z or HomeGraybox.STALL_Z >= HomeGraybox.SPAWN_Z then
		table.insert(problems, "egg stall is outside the entry view of the yard")
	end
	return problems
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Filled on first engine call. Lune has no Color3, and audit must still load.
local SHELL: Color3 = nil :: any
local WOOD: Color3 = nil :: any
local BERM: Color3 = nil :: any
local CREAM: Color3 = nil :: any
local EGG: Color3 = nil :: any
local EGG_DIM: Color3 = nil :: any
local BOWL: Color3 = nil :: any
local BOWL_EMPTY: Color3 = nil :: any
local RING: Color3 = nil :: any

local function ensureColors()
	if SHELL ~= nil or Color3 == nil then
		return
	end
	SHELL = rgb(198, 168, 118)
	WOOD = rgb(138, 96, 62)
	BERM = rgb(78, 132, 70)
	CREAM = rgb(214, 196, 156)
	EGG = rgb(244, 236, 214)
	EGG_DIM = rgb(186, 176, 160)
	BOWL = rgb(168, 122, 78)
	BOWL_EMPTY = rgb(96, 78, 62)
	RING = rgb(86, 96, 88)
end

local function mk(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?
): Part
	local block = Instance.new("Part")
	block.Name = name
	block.Anchored = true
	block.CanCollide = false
	block.CastShadow = false
	block.Size = size
	block.CFrame = cf
	block.Color = color
	block.Material = material or Enum.Material.SmoothPlastic
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		block.Shape = shape
	end
	block.Parent = parent
	return block
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- Cream pad top is the bearing under the display row. Incubator nests sit off that pad.
local function supportY(x: number, z: number): number
	local onPad = math.abs(x) <= 26 and math.abs(z - HomeGraybox.PEN_Z) <= 17
	return if onPad then 0.84 else 0.55
end

local function uprightDisc(parent: Instance, name: string, diameter: number, height: number, x: number, y: number, z: number, color: Color3): Part
	return mk(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		at(x, y, z) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.PartType.Cylinder,
		Enum.Material.SmoothPlastic
	)
end

-- One bowl is 18 ordinary parts: foot, floor, eight walls, eight rim segments.
local function bowl(parent: Instance, name: string, x: number, z: number, diameter: number, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local y0 = supportY(x, z)
	local incubating = diameter > 6.5
	local footD = if incubating then 3.00 else 2.60
	local footH = if incubating then 0.40 else 0.35
	local baseD = if incubating then 6.33 else 5.45
	local baseH = if incubating then 0.45 else 0.40
	local wall = if incubating then Vector3.new(2.590, 1.20, 0.60) else Vector3.new(2.230, 1.05, 0.55)
	local rim = if incubating then Vector3.new(2.755, 0.35, 0.55) else Vector3.new(2.373, 0.30, 0.48)
	local wallR = if incubating then 2.826 else 2.417
	local rimR = if incubating then 3.051 else 2.624
	local wallY = y0 + if incubating then 1.45 else 1.275
	local rimY = y0 + if incubating then 2.225 else 1.95
	local foot = uprightDisc(model, name .. "_Foot", footD, footH, x, y0 + footH / 2, z, color)
	local base = uprightDisc(model, name .. "_Base", baseD, baseH, x, y0 + (if incubating then 0.625 else 0.55), z, color)
	model.PrimaryPart = base
	foot.Name = name .. "_Foot"
	for k = 0, 7 do
		local theta = math.rad(22.5 + 45 * k)
		local rx = math.cos(theta)
		local rz = math.sin(theta)
		local tx = -math.sin(theta)
		local tz = math.cos(theta)
		local tangent = Vector3.new(tx, 0, tz)
		local radial = Vector3.new(rx, 0, rz)
		local up = Vector3.new(0, 1, 0)
		mk(model, name .. "_Wall" .. tostring(k), wall, CFrame.fromMatrix(Vector3.new(x + rx * wallR, wallY, z + rz * wallR), tangent, up, radial), color)
		mk(model, name .. "_Rim" .. tostring(k), rim, CFrame.fromMatrix(Vector3.new(x + rx * rimR, rimY, z + rz * rimR), tangent, up, radial), color)
	end
	return model
end

local function egg(parent: Instance, name: string, x: number, y: number, z: number, scale: number, color: Color3)
	local part = mk(parent, name, Vector3.new(1.7, 2.3, 1.7) * scale, at(x, y, z), color, Enum.PartType.Block)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function starterQualityLine(): string
	if game == nil then
		return "日常蛋"
	end
	local ok, line = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local EggOdds = require(rs:WaitForChild("Shared"):WaitForChild("EggOdds"))
		local config = rs:WaitForChild("Config")
		local view = EggOdds.view({
			eggPools = require(config:WaitForChild("EggPools")),
			pets = require(config:WaitForChild("Pets")),
			rarities = require(config:WaitForChild("Rarities")),
			qualities = require(config:WaitForChild("Qualities")),
			sizeTiers = require(config:WaitForChild("SizeTiers")),
		}, "starter", 0, 0)
		return HomeGraybox.qualitySummary(view.qualityRows)
	end)
	if ok and type(line) == "string" and line ~= "" then
		return line
	end
	return "日常蛋"
end

function HomeGraybox.install()
	if Vector3 == nil or Instance == nil or Color3 == nil then
		return
	end
	ensureColors()
	local Workspace = game:GetService("Workspace")
	local lobby = Workspace:FindFirstChild("Lobby")
	if lobby == nil or not lobby:IsA("Folder") then
		local created = Instance.new("Folder")
		created.Name = "Lobby"
		created.Parent = Workspace
		lobby = created
	end
	local previous = lobby:FindFirstChild("HomeGraybox")
	if previous then
		previous:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "HomeGraybox"
	folder.Parent = lobby

	local ringZ = HomeGraybox.RING_Z
	local lipZ = HomeGraybox.LIP_Z
	local laneZ0 = ringZ
	local laneZ1 = lipZ - 1.2
	local laneLen = laneZ1 - laneZ0
	local laneCenterZ = (laneZ0 + laneZ1) / 2
	local laneY = 0.78

	mk(
		folder,
		"HomeLane",
		Vector3.new(HomeGraybox.LANE_WIDTH, 0.28, laneLen),
		at(0, laneY, laneCenterZ),
		SHELL,
		nil,
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		mk(
			folder,
			if side < 0 then "HomeLaneEdgeW" else "HomeLaneEdgeE",
			Vector3.new(0.55, 0.42, laneLen),
			at(side * (HomeGraybox.LANE_WIDTH / 2 + 0.35), laneY + 0.08, laneCenterZ),
			WOOD
		)
	end

	-- Broken shell ring at the north end. Open in the middle; no egg inside.
	local postH = 7
	mk(folder, "HomeRingW", Vector3.new(1.5, postH, 1.5), at(-6.2, 0.5 + postH / 2, ringZ), RING)
	mk(folder, "HomeRingE", Vector3.new(1.5, postH, 1.5), at(6.2, 0.5 + postH / 2, ringZ), RING)
	mk(folder, "HomeRingLintel", Vector3.new(14.2, 1.3, 1.6), at(0, 0.5 + postH + 0.4, ringZ), RING)
	mk(folder, "HomeRingChipW", Vector3.new(1.6, 1.2, 1.4), at(-3.6, 0.5 + postH + 1.2, ringZ), RING)
	mk(folder, "HomeRingChipE", Vector3.new(1.6, 1.2, 1.4), at(3.6, 0.5 + postH + 1.2, ringZ), RING)

	-- U-shaped grass berm. North lip is the visible base line (same z as judgment).
	local lip = mk(folder, "HomeLip", Vector3.new(18, 0.9, 2.4), at(0, 0.95, lipZ), WOOD, nil, Enum.Material.Wood)
	lip:SetAttribute("HomeR", 138)
	lip:SetAttribute("HomeG", 96)
	lip:SetAttribute("HomeB", 62)
	local wallH = HomeGraybox.FORT_WALL_H
	for _, side in { -1, 1 } do
		local xSign = side
		mk(
			folder,
			if side < 0 then "HomeBermOuterW" else "HomeBermOuterE",
			Vector3.new(4.2, 1.3, 16),
			at(xSign * 13.2, 0.5 + 0.65, 53),
			BERM,
			nil,
			Enum.Material.Grass
		)
		mk(
			folder,
			if side < 0 then "HomeBermMidW" else "HomeBermMidE",
			Vector3.new(3.2, 2.3, 14),
			at(xSign * 11.1, 0.5 + 1.15, 53),
			BERM,
			nil,
			Enum.Material.Grass
		)
		mk(
			folder,
			if side < 0 then "HomeBermInnerW" else "HomeBermInnerE",
			Vector3.new(2.4, wallH, 12),
			at(xSign * 9.2, 0.5 + wallH / 2, 53.5),
			BERM,
			nil,
			Enum.Material.Grass
		)
	end
	mk(folder, "HomeBermSouth", Vector3.new(20, 2.1, 3.4), at(0, 0.5 + 1.05, 61), BERM, nil, Enum.Material.Grass)
	-- Deck the camera looks down on, so the fort reads as a nest and not a flat line.
	mk(folder, "HomeFortDeck", Vector3.new(16, 0.35, 12), at(0, 1.15, 53), rgb(168, 140, 96), nil, Enum.Material.Wood)
	-- Dirt apron so the horseshoe reads as sitting on the lawn, not in the air.
	mk(folder, "HomeFortApron", Vector3.new(32, 0.22, 24), at(0, 0.58, 53), rgb(166, 124, 78), nil, Enum.Material.Ground)
	-- Six low nest pads inside the yard (south of the lip). Empty until a pet is fielded.
	for slot = 1, HomeGraybox.YARD_COUNT do
		local padX, padZ = HomeGraybox.yardSlot(slot)
		local pad = mk(
			folder,
			"HomeYardPad_" .. tostring(slot),
			Vector3.new(0.32, 3.1, 3.1),
			at(padX, 0.86, padZ) * CFrame.Angles(0, 0, math.rad(90)),
			WOOD,
			Enum.PartType.Cylinder,
			Enum.Material.Wood
		)
		pad.Name = "HomeYardPad_" .. tostring(slot)
	end
	-- Short post on the south berm. The words sit on the fort, not on a far hill.
	local fortLabel = mk(folder, "HomeFortLabel", Vector3.new(0.28, 1.5, 0.28), at(0, 3.5, 60.2), WOOD)
	local fortBoard = Instance.new("BillboardGui")
	fortBoard.Name = "FortName"
	fortBoard.Size = UDim2.fromOffset(120, 28)
	fortBoard.StudsOffset = Vector3.new(0, 0.9, 0)
	fortBoard.AlwaysOnTop = false
	fortBoard.Parent = fortLabel
	local fortText = Instance.new("TextLabel")
	fortText.BackgroundTransparency = 1
	fortText.Size = UDim2.fromScale(1, 1)
	fortText.Font = Enum.Font.GothamBold
	fortText.TextScaled = true
	fortText.TextColor3 = rgb(244, 239, 230)
	fortText.TextStrokeTransparency = 0.35
	fortText.Text = "巢堡基地"
	fortText.Parent = fortBoard
	-- Low mounds on the far sides, bottoms on the lawn. Not the fort.
	mk(folder, "HomeSideMoundW", Vector3.new(16, 2.2, 12), at(-48, 1.6, 16), BERM, nil, Enum.Material.Grass)
	mk(folder, "HomeSideMoundE", Vector3.new(18, 2.0, 14), at(52, 1.5, -8), BERM, nil, Enum.Material.Grass)

	-- South pen: cream pad, fence posts, display bowls, loose world eggs.
	mk(folder, "HomePenPad", Vector3.new(52, 0.28, 34), at(0, 0.7, HomeGraybox.PEN_Z), CREAM)
	local posts = {
		{ -24, 64 },
		{ 24, 64 },
		{ -24, 90 },
		{ 24, 90 },
		{ -8, 92 },
		{ 8, 92 },
	}
	for index, spot in posts do
		local px, pz = spot[1], spot[2]
		mk(
			folder,
			"HomeFence_" .. tostring(index),
			Vector3.new(1.1, 2.4, 1.1),
			at(px, 1.7, pz) * CFrame.Angles(0, 0, math.rad(90)),
			WOOD,
			Enum.PartType.Cylinder,
			Enum.Material.Wood
		)
	end
	for slotId, x in DISPLAY_X do
		bowl(folder, "HomeBowl_" .. slotId, x, HomeGraybox.DISPLAY_Z, 6.2, BOWL)
	end
	egg(folder, "HomeWorldEggA", -8, 2.15, 67, 1.15, EGG)
	egg(folder, "HomeWorldEggB", 11, 2.05, 69, 0.95, EGG)
	egg(folder, "HomeWorldEggC", 2, 1.9, 64, 0.8, EGG_DIM)

	-- Two incubator bowls on the entry's right edge. Labels start at 空; the client fills state.
	local nestZ = { 70, 80 }
	local nestColor = { BOWL, BOWL_EMPTY }
	for slot = 1, 2 do
		local nest = bowl(folder, "HomeIncubator_" .. tostring(slot), HomeGraybox.INCUBATOR_X, nestZ[slot], 7.2, nestColor[slot])
		local floorY = supportY(HomeGraybox.INCUBATOR_X, nestZ[slot]) + 0.85
		local eggScale = 1.15
		local held = egg(
			folder,
			"HomeIncubatorEgg_" .. tostring(slot),
			HomeGraybox.INCUBATOR_X,
			floorY + (2.3 * eggScale) / 2,
			nestZ[slot],
			eggScale,
			EGG
		)
		held.Transparency = 1
		local anchor = nest.PrimaryPart or nest:FindFirstChildWhichIsA("BasePart")
		local board = Instance.new("BillboardGui")
		board.Name = "HomeIncubatorState"
		board.Size = UDim2.fromOffset(96, 28)
		board.StudsOffset = Vector3.new(0, 3.2, 0)
		board.AlwaysOnTop = false
		board.Parent = anchor
		local text = Instance.new("TextLabel")
		text.Name = "Text"
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBold
		text.TextScaled = true
		text.TextColor3 = rgb(244, 239, 230)
		text.TextStrokeTransparency = 0.4
		text.Text = "空"
		text.Parent = board
	end

	-- Low wooden egg stall, opening toward the south entry. Same yard, not a second pen.
	local stallX = HomeGraybox.STALL_X
	local stallZ = HomeGraybox.STALL_Z
	local topY = 2.40
	local footY = supportY(stallX, stallZ)
	local legTop = topY - 0.30
	local legH = legTop - footY
	local top = mk(folder, "HomeEggStall", Vector3.new(6.40, 0.30, 2.40), at(stallX, topY - 0.15, stallZ), WOOD, nil, Enum.Material.Wood)
	for _, sx in { -3, 3 } do
		for _, sz in { -1, 1 } do
			mk(
				folder,
				"HomeEggStallLeg",
				Vector3.new(0.40, legH, 0.40),
				at(stallX + sx, (legTop + footY) / 2, stallZ + sz),
				WOOD,
				nil,
				Enum.Material.Wood
			)
		end
	end
	mk(folder, "HomeEggStallApron", Vector3.new(6.00, 0.90, 0.16), at(stallX, topY - 0.70, stallZ + 1.12), WOOD, nil, Enum.Material.Wood)
	mk(folder, "HomeEggStallBack", Vector3.new(6.4, 1.15, 0.35), at(stallX, 2.55, stallZ - 1.15), WOOD, nil, Enum.Material.Wood)
	mk(
		folder,
		"HomeEggStallSeat",
		Vector3.new(0.45, 1.7, 1.7),
		at(stallX, 2.55, stallZ) * CFrame.Angles(0, 0, math.rad(90)),
		rgb(186, 140, 86),
		Enum.PartType.Cylinder,
		Enum.Material.Wood
	)
	egg(folder, "HomeEggStallEgg", stallX, 3.15, stallZ, 0.85, EGG)
	local sign = mk(folder, "HomeEggStallSign", Vector3.new(4.6, 0.9, 0.2), at(stallX, 1.7, stallZ + 1.25), rgb(92, 64, 42), nil, Enum.Material.Wood)
	local signGui = Instance.new("SurfaceGui")
	signGui.Name = "StallSummary"
	signGui.Face = Enum.NormalId.Back
	signGui.CanvasSize = Vector2.new(280, 64)
	signGui.Parent = sign
	local signText = Instance.new("TextLabel")
	signText.Name = "Text"
	signText.BackgroundTransparency = 1
	signText.Size = UDim2.fromScale(1, 1)
	signText.Font = Enum.Font.GothamBold
	signText.TextScaled = true
	signText.TextColor3 = rgb(244, 236, 214)
	signText.Text = starterQualityLine()
	signText.Parent = signGui
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HomeEggStallPrompt"
	prompt.ActionText = "抽蛋"
	prompt.ObjectText = "日常蛋"
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = top
end

-- Readable stand-in on a courtyard pad. Does not move combat coordinates.
function HomeGraybox.yardFigure(parent: Instance, index: number, color: Color3, displayName: string)
	if Vector3 == nil or Instance == nil or Color3 == nil then
		return nil
	end
	ensureColors()
	local padX, padZ = HomeGraybox.yardSlot(index)
	local body = mk(parent, "YardPet_" .. tostring(index), Vector3.new(2.4, 3.1, 2.2), at(padX, 2.6, padZ), color)
	body.CFrame = CFrame.lookAt(body.Position, body.Position + Vector3.new(0, 0, -1))
	local nose = mk(
		parent,
		"YardPetNose_" .. tostring(index),
		Vector3.new(0.45, 0.4, 0.55),
		at(padX, 3.15, padZ - 1.25),
		color
	)
	nose.CFrame = CFrame.lookAt(nose.Position, nose.Position + Vector3.new(0, 0, -1))
	local board = Instance.new("BillboardGui")
	board.Name = "YardPetName"
	board.Size = UDim2.fromOffset(140, 36)
	board.StudsOffset = Vector3.new(0, 2.3, 0)
	board.AlwaysOnTop = true
	board.Parent = body
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = rgb(244, 239, 230)
	text.TextStrokeTransparency = 0.35
	text.Text = displayName
	text.Parent = board
	return body
end

function HomeGraybox.attachHpBar(parent: Instance, lineZ: number): any
	if Vector3 == nil or Instance == nil or Color3 == nil then
		return nil
	end
	ensureColors()
	local width = 12
	local back = mk(parent, "FortHpBack", Vector3.new(width + 0.4, 0.55, 1.15), at(0, 2.55, lineZ + 0.15), rgb(48, 32, 32))
	local bar = mk(parent, "FortHpBar", Vector3.new(width, 0.4, 1.05), at(0, 2.58, lineZ + 0.15), rgb(196, 72, 64))
	local board = Instance.new("BillboardGui")
	board.Name = "FortHpText"
	board.Size = UDim2.fromOffset(200, 36)
	board.StudsOffset = Vector3.new(0, 2.4, 0)
	board.AlwaysOnTop = true
	board.Parent = back
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = rgb(244, 239, 230)
	text.TextStrokeTransparency = 0.4
	text.Text = "基地"
	text.Parent = board
	local lip = nil
	local lobby = game:GetService("Workspace"):FindFirstChild("Lobby")
	local box = lobby and lobby:FindFirstChild("HomeGraybox")
	if box then
		lip = box:FindFirstChild("HomeLip")
	end
	return { bar = bar, back = back, label = text, lip = lip, fullWidth = width }
end

function HomeGraybox.setHpBar(anchor: any, hp: number, maxHp: number, wave: number)
	if type(anchor) ~= "table" or anchor.bar == nil then
		return
	end
	local frac = 0
	if type(maxHp) == "number" and maxHp > 0 and type(hp) == "number" then
		frac = math.clamp(hp / maxHp, 0, 1)
	end
	local w = math.max(0.15, anchor.fullWidth * frac)
	local bar = anchor.bar
	bar.Size = Vector3.new(w, bar.Size.Y, bar.Size.Z)
	if anchor.label ~= nil then
		anchor.label.Text = string.format("第 %d 波  基地 %d/%d", wave, math.floor(hp), math.floor(maxHp))
	end
end

function HomeGraybox.flashLip(anchor: any)
	if type(anchor) ~= "table" then
		return
	end
	local lip = anchor.lip
	if lip == nil or lip.Parent == nil then
		return
	end
	local r = lip:GetAttribute("HomeR")
	local g = lip:GetAttribute("HomeG")
	local b = lip:GetAttribute("HomeB")
	lip.Color = rgb(214, 92, 74)
	task.delay(0.12, function()
		if lip.Parent ~= nil and type(r) == "number" and type(g) == "number" and type(b) == "number" then
			lip.Color = rgb(r, g, b)
		end
	end)
end

return HomeGraybox
