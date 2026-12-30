--!strict
-- Client rebuilds the spark fox mesh and albedo locally.
-- Server-created EditableMesh / EditableImage content does not reliably replicate.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local folder = ReplicatedStorage:WaitForChild("Pet02Cc0")
local meshData = require(folder:WaitForChild("Mesh"))
local albedo = require(folder:WaitForChild("Albedo"))
local AlbedoRle = require(folder:WaitForChild("AlbedoRle"))
local BuildMesh = require(folder:WaitForChild("BuildMesh"))
local PlaceMath = require(folder:WaitForChild("PlaceMath"))
local ClientAssets = require(folder:WaitForChild("ClientAssets"))

local HOST_TAG = "Pet02Cc0Host"
local assets = ClientAssets.new()
local baseSize: Vector3? = nil
local visuals: { [any]: any } = {}
local lastError: string? = nil

local function report(message: string)
	lastError = message
	warn("[Pet02Cc0] " .. message)
end

local function ensureMesh(): any
	local gate = ClientAssets.beginMesh(assets)
	if gate == "ready" then
		return assets.mesh
	end
	if gate ~= "start" then
		return nil
	end
	local ok, result = pcall(function()
		local editableMesh = BuildMesh.createEditableMesh(AssetService, meshData)
		local meshPart = BuildMesh.createMeshPart(AssetService, editableMesh)
		meshPart.Name = "Pet02Cc0ClientTemplate"
		meshPart.Parent = nil
		return meshPart
	end)
	if not ok then
		ClientAssets.failMesh(assets, result)
		report("client mesh build failed: " .. tostring(result))
		return nil
	end
	ClientAssets.commitMesh(assets, result)
	baseSize = result.Size
	return result
end

local function ensureColorMap(): any
	local gate = ClientAssets.beginColor(assets)
	if gate == "ready" then
		return assets.color
	end
	if gate ~= "start" then
		return nil
	end
	local ok, result = pcall(function()
		local pixels = AlbedoRle.decode(albedo)
		local image = AssetService:CreateEditableImage({
			Size = Vector2.new(albedo.width, albedo.height),
		})
		if image == nil then
			error("CreateEditableImage failed")
		end
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(albedo.width, albedo.height), pixels)
		return image
	end)
	if not ok then
		ClientAssets.failColor(assets, result)
		report("client albedo failed: " .. tostring(result))
		return nil
	end
	ClientAssets.commitColor(assets, result)
	return result
end

local function paint(visual: any, key: string)
	local gate = ClientAssets.beginPaint(assets, key)
	if gate ~= "start" then
		return
	end
	local ok, err = pcall(function()
		local image = ensureColorMap()
		if image == nil then
			error(assets.colorError or "albedo not ready")
		end
		local appearance = AssetService:CreateSurfaceAppearanceAsync({
			ColorMap = Content.fromObject(image),
		})
		appearance.Name = "Pet02Cc0Albedo"
		appearance.Parent = visual
		visual.Color = Color3.new(1, 1, 1)
	end)
	if not ok then
		ClientAssets.failPaint(assets, key, err)
		report("client texture failed: " .. tostring(err))
		return
	end
	ClientAssets.commitPaint(assets, key)
end

local function visualFolder(): Folder
	local found = Workspace:FindFirstChild("Pet02Cc0ClientVisuals")
	if found and found:IsA("Folder") then
		return found
	end
	local created = Instance.new("Folder")
	created.Name = "Pet02Cc0ClientVisuals"
	created.Parent = Workspace
	return created
end

local function placeVisual(visual: any, host: any)
	local scale = host:GetAttribute("Pet02Cc0Scale")
	if type(scale) ~= "number" then
		scale = 1
	end
	local yaw = host:GetAttribute("Pet02Cc0Yaw")
	if type(yaw) ~= "number" then
		yaw = PlaceMath.lobbyYaw()
	end
	local groundY = host:GetAttribute("Pet02Cc0GroundY")
	if type(groundY) ~= "number" then
		groundY = PlaceMath.groundY()
	end
	if baseSize ~= nil then
		visual.Size = baseSize * scale
	end
	local height = visual.Size.Y
	visual.CFrame = CFrame.new(host.Position.X, groundY + height * 0.5, host.Position.Z)
		* CFrame.Angles(0, math.rad(yaw), 0)
	visual.Transparency = 0
end

local function destroyVisual(host: any)
	local visual = visuals[host]
	if visual then
		visual:Destroy()
		visuals[host] = nil
	end
end

local function syncHost(host: any)
	if host:GetAttribute("Pet02Cc0Active") ~= true then
		destroyVisual(host)
		return
	end
	local mesh = ensureMesh()
	if mesh == nil then
		return
	end
	local visual = visuals[host]
	if visual == nil or visual.Parent == nil then
		visual = mesh:Clone()
		visual.Name = "Pet02Cc0Fox"
		visual:SetAttribute("Pet02Cc0", true)
		visual.Parent = visualFolder()
		visuals[host] = visual
	end
	paint(visual, tostring(host:GetFullName()))
	placeVisual(visual, host)
end

local function syncAll()
	local seen: { [any]: boolean } = {}
	for _, host in CollectionService:GetTagged(HOST_TAG) do
		if host:IsA("BasePart") then
			seen[host] = true
			syncHost(host)
		end
	end
	for host, _ in visuals do
		if seen[host] ~= true or host.Parent == nil then
			destroyVisual(host)
		end
	end
end

CollectionService:GetInstanceAddedSignal(HOST_TAG):Connect(function(host)
	if host:IsA("BasePart") then
		syncHost(host)
	end
end)
CollectionService:GetInstanceRemovedSignal(HOST_TAG):Connect(destroyVisual)

RunService.RenderStepped:Connect(syncAll)
syncAll()

if lastError ~= nil then
	report("last client asset error: " .. lastError)
end
