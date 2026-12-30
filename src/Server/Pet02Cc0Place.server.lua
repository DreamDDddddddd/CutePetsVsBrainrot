--!strict
-- Server marks pet_02 hosts and hides the cube. The client rebuilds the fox mesh
-- locally from ReplicatedStorage.Pet02Cc0, because runtime EditableMesh content
-- does not reliably replicate to clients.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DisplayBaseService = require(script.Parent.DisplayBaseService)
local petFolder = ReplicatedStorage:WaitForChild("Pet02Cc0")
local HostVis = require(petFolder:WaitForChild("HostVis"))
local PlaceMath = require(petFolder:WaitForChild("PlaceMath"))

local HOST_TAG = "Pet02Cc0Host"
local STATUE_NAME = "Statue_pet_02"
local activeHosts: { [any]: boolean } = {}

local function alignNameplate(host: any, scale: number)
	local board = host:FindFirstChild("SlotLabel")
	if board == nil then
		board = host:FindFirstChildOfClass("BillboardGui")
	end
	if board and board:IsA("BillboardGui") then
		board.StudsOffset = Vector3.new(0, PlaceMath.nameplateOffset(host.Position.Y, scale, PlaceMath.groundY()), 0)
	end
end

local function markHost(host: any, scale: number, yaw: number)
	HostVis.hideHost(host)
	host:SetAttribute("Pet02Cc0Active", true)
	host:SetAttribute("Pet02Cc0Scale", scale)
	host:SetAttribute("Pet02Cc0Yaw", yaw)
	host:SetAttribute("Pet02Cc0GroundY", PlaceMath.groundY())
	CollectionService:AddTag(host, HOST_TAG)
	alignNameplate(host, scale)
	activeHosts[host] = true
end

local function clearHost(host: any, restore: boolean)
	if host ~= nil then
		host:SetAttribute("Pet02Cc0Active", false)
		CollectionService:RemoveTag(host, HOST_TAG)
		if restore then
			HostVis.restoreHost(host)
		end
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
					clearHost(statue, false)
				end
				HostVis.hideHost(statue)
			else
				markHost(statue, 1, PlaceMath.lobbyYaw())
				seen[statue] = true
			end
		end

		for _, slotId in { "S1", "S2", "S3", "S4", "S5" } do
			local pad = lobby:FindFirstChild("Display_" .. slotId)
			if pad and pad:IsA("BasePart") then
				if HostVis.shouldShowDisplayFox(pad, inCombat) then
					local scale = PlaceMath.scaleFromHost("display", pad.Size.Y)
					markHost(pad, scale, PlaceMath.lobbyYaw())
					seen[pad] = true
				elseif activeHosts[pad] then
					clearHost(pad, not inCombat)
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
						local scale = PlaceMath.scaleFromHost("battle", body.Size.Y)
						markHost(body, scale, PlaceMath.combatYaw())
						seen[body] = true
					end
				end
			end
		end
	end

	for host, _ in activeHosts do
		if seen[host] ~= true then
			-- Combat dressing stays hidden by DisplayBaseService. Lobby restore only after the overlay ends.
			clearHost(host, host.Parent ~= nil and not inCombat)
		end
	end
end

DisplayBaseService.setDressHook(syncAll)
syncAll()

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.2 then
		return
	end
	acc = 0
	syncAll()
end)

print("[Pet02Cc0] host markers ready; client rebuilds the spark fox mesh after Play")
