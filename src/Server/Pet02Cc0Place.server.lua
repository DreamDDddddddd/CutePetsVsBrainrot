--!strict
-- Server marks pet_02 hosts and hides the cube. The client rebuilds the fox mesh
-- locally from ReplicatedStorage.Pet02Cc0, because runtime EditableMesh content
-- does not reliably replicate to clients.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DisplayBaseService = require(script.Parent.DisplayBaseService)
local petFolder = ReplicatedStorage:WaitForChild("Pet02Cc0")
local HostVis = require(petFolder:WaitForChild("HostVis"))
local PlaceMath = require(petFolder:WaitForChild("PlaceMath"))

local HOST_TAG = "Pet02Cc0Host"
local STATUE_NAME = "Statue_pet_02"
local activeHosts: { [any]: boolean } = {}

local function hostScale(host: any, kind: string): number
	local stored = host:GetAttribute("PetScale")
	if type(stored) == "number" and stored > 0 then
		return stored
	end
	return PlaceMath.scaleFromHost(kind, host.Size.Y)
end

local function findBoard(host: any): any
	local board = host:FindFirstChild("SlotLabel")
	if board == nil then
		board = host:FindFirstChildOfClass("BillboardGui")
	end
	if board and board:IsA("BillboardGui") then
		return board
	end
	return nil
end

local function alignNameplate(host: any, scale: number, groundY: number)
	local board = findBoard(host)
	if board == nil then
		return
	end
	if host:GetAttribute("Pet02Cc0NameSaved") ~= true then
		host:SetAttribute("Pet02Cc0NameSaved", true)
		local studs = board.StudsOffset
		local world = board.StudsOffsetWorldSpace
		host:SetAttribute("Pet02Cc0StudsX", studs.X)
		host:SetAttribute("Pet02Cc0StudsY", studs.Y)
		host:SetAttribute("Pet02Cc0StudsZ", studs.Z)
		host:SetAttribute("Pet02Cc0WorldX", world.X)
		host:SetAttribute("Pet02Cc0WorldY", world.Y)
		host:SetAttribute("Pet02Cc0WorldZ", world.Z)
	end
	local offset = PlaceMath.nameplateOffset(host.Position.Y, scale, groundY)
	board.StudsOffset = Vector3.zero
	board.StudsOffsetWorldSpace = Vector3.new(0, offset, 0)
end

local function restoreNameplate(host: any)
	if host:GetAttribute("Pet02Cc0NameSaved") ~= true then
		return
	end
	local board = findBoard(host)
	if board ~= nil then
		board.StudsOffset = Vector3.new(
			host:GetAttribute("Pet02Cc0StudsX") or 0,
			host:GetAttribute("Pet02Cc0StudsY") or 0,
			host:GetAttribute("Pet02Cc0StudsZ") or 0
		)
		board.StudsOffsetWorldSpace = Vector3.new(
			host:GetAttribute("Pet02Cc0WorldX") or 0,
			host:GetAttribute("Pet02Cc0WorldY") or 0,
			host:GetAttribute("Pet02Cc0WorldZ") or 0
		)
	end
	host:SetAttribute("Pet02Cc0NameSaved", false)
end

local function markHost(host: any, scale: number, yaw: number, groundY: number)
	HostVis.hideHost(host)
	host:SetAttribute("Pet02Cc0Active", true)
	host:SetAttribute("Pet02Cc0Scale", scale)
	host:SetAttribute("Pet02Cc0Yaw", yaw)
	host:SetAttribute("Pet02Cc0GroundY", groundY)
	CollectionService:AddTag(host, HOST_TAG)
	alignNameplate(host, scale, groundY)
	if host:GetAttribute("Pet02Cc0ChildHook") ~= true then
		host:SetAttribute("Pet02Cc0ChildHook", true)
		host.ChildAdded:Connect(function()
			if host:GetAttribute("Pet02Cc0Active") == true then
				local scaleNow = host:GetAttribute("Pet02Cc0Scale")
				local groundNow = host:GetAttribute("Pet02Cc0GroundY")
				if type(scaleNow) == "number" and type(groundNow) == "number" then
					alignNameplate(host, scaleNow, groundNow)
				end
			end
		end)
	end
	activeHosts[host] = true
end

local function clearHost(host: any, inCombat: boolean)
	if host ~= nil and host.Parent ~= nil then
		CollectionService:RemoveTag(host, HOST_TAG)
		HostVis.releaseHost(host, inCombat)
		restoreNameplate(host)
	elseif host ~= nil then
		host:SetAttribute("Pet02Cc0Active", false)
		host:SetAttribute("Pet02Cc0HostHidden", false)
	end
	activeHosts[host] = nil
end

local function lobbyFolder(): any
	return Workspace:FindFirstChild("Lobby")
end

local function syncAll()
	local lobby = lobbyFolder()
	local inCombat = DisplayBaseService.inCombat()
	local seen: { [any]: boolean } = {}

	if lobby then
		local statue = lobby:FindFirstChild(STATUE_NAME)
		if statue and statue:IsA("BasePart") then
			if inCombat then
				if activeHosts[statue] then
					clearHost(statue, true)
				end
				HostVis.hideHost(statue)
			else
				markHost(
					statue,
					1,
					PlaceMath.lobbyYaw(),
					PlaceMath.supportY(statue.Position.X, statue.Position.Z, false)
				)
				seen[statue] = true
			end
		end

		for _, slotId in { "S1", "S2", "S3", "S4", "S5" } do
			local pad = lobby:FindFirstChild("Display_" .. slotId)
			if pad and pad:IsA("BasePart") then
				if HostVis.shouldShowDisplayFox(pad, inCombat) then
					local scale = hostScale(pad, "display")
					markHost(
						pad,
						scale,
						PlaceMath.lobbyYaw(),
						PlaceMath.supportY(pad.Position.X, pad.Position.Z, false)
					)
					seen[pad] = true
				elseif activeHosts[pad] or pad:GetAttribute("Pet02Cc0HostHidden") == true then
					clearHost(pad, inCombat)
				end
			end
		end
	end

	local roots = { Workspace }
	if lobby then
		table.insert(roots, lobby)
	end
	for _, root in roots do
		for _, child in root:GetChildren() do
			if child:IsA("Folder") and string.sub(child.Name, 1, 6) == "Match_" then
				for _, body in child:GetChildren() do
					if body:IsA("BasePart") and body.Name == "pet_02" then
						local scale = hostScale(body, "battle")
						markHost(
							body,
							scale,
							PlaceMath.combatYaw(),
							PlaceMath.supportY(body.Position.X, body.Position.Z, true)
						)
						seen[body] = true
					end
				end
			end
		end
	end

	for host, _ in activeHosts do
		if seen[host] ~= true then
			clearHost(host, inCombat)
		end
	end
end

local function onDescendant(inst: Instance)
	if inst:IsA("BasePart") and inst.Name == "pet_02" then
		-- Hide the combat cube in the same frame it appears, before the next poll.
		HostVis.hideHost(inst)
		syncAll()
	end
end

DisplayBaseService.setDressHook(syncAll)
Workspace.DescendantAdded:Connect(onDescendant)
syncAll()

print("[Pet02Cc0] host markers ready; client rebuilds the spark fox mesh after Play")
