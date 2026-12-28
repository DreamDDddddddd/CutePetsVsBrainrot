--!strict
-- Sample placement for pet_02 spark fox CC0 remix.
-- Runtime EditableMesh: the fox appears after Play, not in Edit-mode greybox.
-- Texture is applied on the client; the server does not create EditableImage.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DisplayBaseService = require(script.Parent.DisplayBaseService)
local meshData = require(ReplicatedStorage:WaitForChild("Pet02Cc0"):WaitForChild("Mesh"))
local BuildMesh = require(ReplicatedStorage:WaitForChild("Pet02Cc0"):WaitForChild("BuildMesh"))

local TAG = "Pet02Cc0"
local GROUND_Y = 0.5 -- Lobby.Floor top (center Y=0, height 1)
local STATUE_NAME = "Statue_pet_02"

local template: any = nil
local visuals: { [any]: any } = {}

local function hideHost(part: any)
	if part:GetAttribute("Pet02Cc0HostHidden") == true then
		return
	end
	part:SetAttribute("Pet02Cc0HostHidden", true)
	part:SetAttribute("LobbyTransparency", 1)
	part.Transparency = 1
end

local function destroyVisual(host: any)
	local visual = visuals[host]
	if visual then
		visual:Destroy()
		visuals[host] = nil
	end
end

local function ensureFox(host: any, x: number, groundY: number, z: number, yaw: number?)
	if template == nil then
		return
	end
	local visual = visuals[host]
	if visual == nil or visual.Parent == nil then
		visual = template:Clone()
		visual.Name = "Pet02Cc0Fox"
		visual:SetAttribute("Pet02Cc0", true)
		CollectionService:AddTag(visual, TAG)
		visual.Parent = host.Parent
		visuals[host] = visual
	end
	hideHost(host)
	BuildMesh.placeOnGround(visual, x, groundY, z, yaw)
	visual.Transparency = if host.Transparency >= 1 then 1 else 0
end

local function lobbyFolder(): any
	return Workspace:FindFirstChild("Lobby")
end

local function placeLobbyStatue()
	local lobby = lobbyFolder()
	if lobby == nil then
		return
	end
	local statue = lobby:FindFirstChild(STATUE_NAME)
	if statue == nil or not statue:IsA("BasePart") then
		return
	end
	if DisplayBaseService.inCombat() then
		destroyVisual(statue)
		hideHost(statue)
		return
	end
	-- Statue sits at z=-12; yaw 0 keeps the authored +X facing.
	ensureFox(statue, statue.Position.X, GROUND_Y, statue.Position.Z, 0)
end

local function syncDisplaySlots()
	local lobby = lobbyFolder()
	if lobby == nil then
		return
	end
	for _, slotId in { "S1", "S2", "S3", "S4", "S5" } do
		local pad = lobby:FindFirstChild("Display_" .. slotId)
		if pad and pad:IsA("BasePart") then
			local petId = pad:GetAttribute("PetId")
			if petId == "pet_02" and not DisplayBaseService.inCombat() and pad.Transparency < 1 then
				local groundY = pad.Position.Y - pad.Size.Y * 0.5
				ensureFox(pad, pad.Position.X, groundY, pad.Position.Z, 0)
			else
				destroyVisual(pad)
			end
		end
	end
end

local function syncCombatPets()
	local lobby = lobbyFolder()
	local roots = { Workspace }
	if lobby then
		table.insert(roots, lobby)
	end
	local seen: { [any]: boolean } = {}
	for _, root in roots do
		for _, child in root:GetChildren() do
			if child:IsA("Folder") and string.sub(child.Name, 1, 6) == "Match_" then
				for _, body in child:GetChildren() do
					if body:IsA("BasePart") and body.Name == "pet_02" then
						seen[body] = true
						local groundY = body.Position.Y - body.Size.Y * 0.5
						ensureFox(body, body.Position.X, groundY, body.Position.Z, 0)
					end
				end
			end
		end
	end
	for host, _ in visuals do
		if host.Name == "pet_02" and seen[host] ~= true then
			destroyVisual(host)
		end
	end
end

local function boot()
	local ok, err = pcall(function()
		local editableMesh = BuildMesh.createEditableMesh(AssetService, meshData)
		template = BuildMesh.createMeshPart(AssetService, editableMesh)
		template.Name = "Pet02Cc0Template"
		template.Parent = nil
		CollectionService:AddTag(template, TAG)
	end)
	if not ok then
		warn("[Pet02Cc0] mesh build failed; fox sample not placed. " .. tostring(err))
		return
	end
	print("[Pet02Cc0] spark fox CC0 mesh ready (runtime, Play). faces=" .. tostring(meshData.faceCount))

	placeLobbyStatue()
	syncDisplaySlots()
	syncCombatPets()

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		placeLobbyStatue()
		syncDisplaySlots()
		syncCombatPets()
		for host, visual in visuals do
			if host.Parent == nil then
				destroyVisual(host)
			elseif visual.Parent ~= host.Parent then
				visual.Parent = host.Parent
			end
		end
	end)
end

boot()
