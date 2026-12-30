--!strict
-- DisplayBaseService: lobby display pedestals + combat scene lock.
-- Economy base upgrade stays in BaseService.lua (name collision resolved).
-- Headless (Lune): tryEnter/leave/sync/install are no-ops when Vector3 is nil.

local DisplayBaseService = {}

local owner: Player? = nil
local HEADLESS = (Vector3 == nil)
local dressHook: (() -> ())? = nil

function DisplayBaseService.setDressHook(hook: (() -> ())?)
	dressHook = hook
end

local function notifyDress()
	if dressHook ~= nil then
		dressHook()
	end
end

local ReplicatedStorage: any = nil
local Workspace: any = nil
local DisplaySlotsMod: any = nil
local SLOT_OFFSET: any = nil
local ELEMENT_COLOR: any = nil
local EMPTY_COLOR: any = nil

local function rs(): any
	if ReplicatedStorage == nil then
		ReplicatedStorage = game:GetService("ReplicatedStorage")
	end
	return ReplicatedStorage
end

local function workspaceService(): any
	if Workspace == nil then
		Workspace = game:GetService("Workspace")
	end
	return Workspace
end

local function slots(): any
	if DisplaySlotsMod == nil then
		if script ~= nil then
			DisplaySlotsMod = require(rs().Shared.DisplaySlots)
		else
			DisplaySlotsMod = require("../ReplicatedStorage/Shared/DisplaySlots")
		end
	end
	return DisplaySlotsMod
end

local SizeTiersMod: any = nil
local function sizeTiers(): any
	if SizeTiersMod == nil then
		if script ~= nil then
			SizeTiersMod = require(rs().Config.SizeTiers)
		else
			SizeTiersMod = require("../ReplicatedStorage/Config/SizeTiers")
		end
	end
	return SizeTiersMod
end

local LobbyPolishMod: any = nil
local function lobbyPolish(): any
	if LobbyPolishMod == nil then
		if script ~= nil then
			LobbyPolishMod = require(rs().Shared.LobbyPolish)
		else
			LobbyPolishMod = require("../ReplicatedStorage/Shared/LobbyPolish")
		end
	end
	return LobbyPolishMod
end

local HatchVfxMod: any = nil
local function hatchVfx(): any
	if HatchVfxMod == nil then
		if script ~= nil then
			HatchVfxMod = require(rs().Shared.HatchVfx)
		else
			HatchVfxMod = require("../ReplicatedStorage/Shared/HatchVfx")
		end
	end
	return HatchVfxMod
end

-- Last seen "instance:scale" per slot; a change triggers a short scale pop (visual only).
local lastKey: { [string]: string } = {}

local function popIfChanged(part: any, slotId: string, key: string, target: Vector3)
	local prev = lastKey[slotId]
	lastKey[slotId] = key
	if prev == nil or prev == key then
		return
	end
	local vfx = hatchVfx()
	local tweens = game:GetService("TweenService")
	part.Size = target * vfx.POP_PEAK
	tweens
		:Create(
			part,
			TweenInfo.new(vfx.POP_UP_SECONDS + vfx.POP_DOWN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Size = target }
		)
		:Play()
end

local function slotOffset(): any
	if SLOT_OFFSET == nil then
		SLOT_OFFSET = {
			S1 = Vector3.new(-16, 2.2, -22),
			S2 = Vector3.new(-8, 2.2, -22),
			S3 = Vector3.new(0, 2.2, -22),
			S4 = Vector3.new(8, 2.2, -22),
			S5 = Vector3.new(16, 2.2, -22),
		}
	end
	return SLOT_OFFSET
end

local function elementColor(): any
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
	return ELEMENT_COLOR
end

local function emptyColor(): any
	if EMPTY_COLOR == nil then
		local rgb = lobbyPolish().EMPTY_COLOR_RGB
		EMPTY_COLOR = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	end
	return EMPTY_COLOR
end

local function lobby(): any
	local found = workspaceService():FindFirstChild("Lobby")
	if found and found:IsA("Folder") then
		return found
	end
	local created = Instance.new("Folder")
	created.Name = "Lobby"
	created.Parent = workspaceService()
	return created
end

local function remember(part: any)
	if part:GetAttribute("LobbyTransparency") == nil then
		part:SetAttribute("LobbyTransparency", part.Transparency)
	end
end

local function applyShown(part: any, shown: boolean)
	remember(part)
	if shown then
		-- A fox overlay owns this host: keep the cube hidden so restore cannot flash the block.
		if part:GetAttribute("Pet02Cc0HostHidden") == true then
			part.Transparency = 1
		else
			local stored = part:GetAttribute("LobbyTransparency")
			part.Transparency = if type(stored) == "number" then stored else 0
		end
	else
		part.Transparency = 1
	end
	for _, child in part:GetDescendants() do
		if child:IsA("BillboardGui") or child:IsA("SurfaceGui") then
			child.Enabled = shown
		end
	end
end

local function ensureLabel(part: any): any
	local board = part:FindFirstChild("SlotLabel")
	if board == nil or not board:IsA("BillboardGui") then
		local created = Instance.new("BillboardGui")
		created.Name = "SlotLabel"
		created.Size = UDim2.fromOffset(140, 32)
		created.StudsOffset = Vector3.new(0, 2.6, 0)
		created.AlwaysOnTop = true
		created.Parent = part
		board = created
	end
	local textLabel = board:FindFirstChild("Text")
	if textLabel and textLabel:IsA("TextLabel") then
		return textLabel
	end
	local created = Instance.new("TextLabel")
	created.Name = "Text"
	created.BackgroundTransparency = 1
	created.Size = UDim2.fromScale(1, 1)
	created.Font = Enum.Font.GothamBold
	created.TextScaled = true
	created.TextStrokeTransparency = 0.2
	created.TextColor3 = Color3.fromRGB(244, 239, 230)
	created.Parent = board
	return created
end

local function pedestal(slotId: string): any
	local parent = lobby()
	local name = "Display_" .. slotId
	local found = parent:FindFirstChild(name)
	if found and found:IsA("BasePart") then
		return found
	end
	local block = Instance.new("Part")
	block.Name = name
	block.Anchored = true
	block.CanCollide = false
	block.Material = Enum.Material.SmoothPlastic
	block.Size = Vector3.new(3, 3.2, 3)
	block.Position = slotOffset()[slotId]
	block.Color = emptyColor()
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	block.Parent = parent
	return block
end

local function dressingParts(): { any }
	local parts: { any } = {}
	local parent = lobby()
	for _, name in { "Sign", "PillarL", "PillarR" } do
		local inst = parent:FindFirstChild(name)
		if inst and inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
	end
	for _, child in parent:GetChildren() do
		if child:IsA("BasePart") then
			local prefixStatue = string.sub(child.Name, 1, 7) == "Statue_"
			local prefixDisplay = string.sub(child.Name, 1, 8) == "Display_"
			if prefixStatue or prefixDisplay then
				table.insert(parts, child)
			end
		end
	end
	return parts
end

function DisplayBaseService.install()
	if HEADLESS then
		return
	end
	for _, slotId in slots().IDS do
		local part = pedestal(slotId)
		ensureLabel(part).Text = lobbyPolish().emptySlotLabel(slotId)
	end
end

function DisplayBaseService.inCombat(): boolean
	return owner ~= nil
end

function DisplayBaseService.tryEnter(player: Player): boolean
	if HEADLESS then
		if owner ~= nil and owner ~= player then
			return false
		end
		owner = player
		return true
	end
	if owner ~= nil and owner ~= player then
		return false
	end
	owner = player
	for _, part in dressingParts() do
		applyShown(part, false)
	end
	notifyDress()
	return true
end

function DisplayBaseService.leave(player: Player)
	if owner == player then
		owner = nil
	end
	if HEADLESS then
		return
	end
	for _, part in dressingParts() do
		applyShown(part, true)
	end
	notifyDress()
end

function DisplayBaseService.sync(profile: any, bundle: any)
	if HEADLESS then
		return
	end
	if owner ~= nil then
		return
	end
	slots().sanitize(profile)
	local byId: { [string]: any } = {}
	for _, pet in profile.pets do
		byId[pet.instance_id] = pet
	end
	for _, slotId in slots().IDS do
		local part = pedestal(slotId)
		local textLabel = ensureLabel(part)
		applyShown(part, true)
		local instanceId = profile.display_slots[slotId]
		local pet = if type(instanceId) == "string" then byId[instanceId] else nil
		local tiers = sizeTiers()
		local basePos = slotOffset()[slotId]
		if pet then
			part:SetAttribute("PetId", pet.pet_id)
			local template = bundle.pets.byId[pet.pet_id]
			local scale = tiers.scaleOf(pet.size_tier, "display")
			part:SetAttribute("PetScale", scale)
			local sx, sy, sz = tiers.displaySize(scale)
			local target = Vector3.new(sx, sy, sz)
			part.Size = target
			part.Position = Vector3.new(basePos.X, tiers.centerY(scale), basePos.Z)
			local board = part:FindFirstChild("SlotLabel")
			if board and board:IsA("BillboardGui") then
				board.StudsOffset = Vector3.new(0, tiers.nameplateStuds(scale), 0)
			end
			popIfChanged(part, slotId, pet.instance_id .. ":" .. tostring(scale), target)
			part.Color = elementColor()[pet.element_mutation] or emptyColor()
			textLabel.Text = lobbyPolish().occupiedSlotLabel(if template then template.display_name else nil, slotId)
			textLabel.TextStrokeTransparency = 0.2
			textLabel.TextTransparency = 0
			part.Material = Enum.Material.SmoothPlastic
		else
			part:SetAttribute("PetId", "")
			local scale = 1.0
			local sx, sy, sz = tiers.displaySize(scale)
			part.Size = Vector3.new(sx, sy, sz)
			part.Position = Vector3.new(basePos.X, tiers.centerY(scale), basePos.Z)
			local board = part:FindFirstChild("SlotLabel")
			if board and board:IsA("BillboardGui") then
				board.StudsOffset = Vector3.new(0, tiers.nameplateStuds(scale), 0)
			end
			lastKey[slotId] = ""
			part.Color = emptyColor()
			part.Material = Enum.Material.Concrete
			textLabel.Text = lobbyPolish().emptySlotLabel(slotId)
			textLabel.TextStrokeTransparency = 0.5
			textLabel.TextTransparency = 0.25
		end
	end
	notifyDress()
end

return DisplayBaseService
