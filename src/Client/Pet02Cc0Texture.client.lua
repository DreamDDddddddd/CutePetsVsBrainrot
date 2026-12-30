--!strict
-- Client rebuilds the spark fox mesh and albedo locally.
-- Server-created EditableMesh / EditableImage content does not reliably replicate.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
local hostGen: { [any]: number } = {}
local lastPose: { [any]: string } = {}

local function now(): number
	return os.clock()
end

local function report(message: string)
	warn("[Pet02Cc0] " .. message)
end

local function hostAlive(host: any, gen: number): boolean
	if host == nil or host.Parent == nil then
		return false
	end
	if hostGen[host] ~= gen then
		return false
	end
	if host:GetAttribute("Pet02Cc0Active") ~= true then
		return false
	end
	return CollectionService:HasTag(host, HOST_TAG)
end

local function ensureMesh(): any
	local gate = ClientAssets.beginMesh(assets, now())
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
		meshPart.Transparency = 1
		meshPart.Parent = nil
		return meshPart
	end)
	if not ok then
		ClientAssets.failMesh(assets, result, now())
		report("client mesh build failed: " .. tostring(result))
		return nil
	end
	ClientAssets.commitMesh(assets, result)
	baseSize = result.Size
	return result
end

local function ensureColorMap(): any
	local gate = ClientAssets.beginColor(assets, now())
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
		ClientAssets.failColor(assets, result, now())
		report("client albedo failed: " .. tostring(result))
		return nil
	end
	ClientAssets.commitColor(assets, result)
	return result
end

local function paint(visual: any): boolean
	local gate = ClientAssets.beginPaint(assets, visual, now())
	if gate == "ready" then
		return visual:FindFirstChild("Pet02Cc0Albedo") ~= nil
	end
	if gate ~= "start" then
		return false
	end
	if assets.color == nil then
		local imageWait = ensureColorMap()
		if imageWait == nil then
			-- Shared albedo wait/fail must not consume this visual's paint budget.
			ClientAssets.releasePaint(assets, visual)
			return false
		end
	end
	local ok, err = pcall(function()
		local image = assets.color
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
		ClientAssets.failPaint(assets, visual, err, now())
		report("client texture failed: " .. tostring(err))
		return false
	end
	ClientAssets.commitPaint(assets, visual)
	return true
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

local function poseKey(host: any): string
	return table.concat({
		tostring(host.Position.X),
		tostring(host.Position.Z),
		tostring(host:GetAttribute("Pet02Cc0Scale")),
		tostring(host:GetAttribute("Pet02Cc0Yaw")),
		tostring(host:GetAttribute("Pet02Cc0GroundY")),
	}, ":")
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
		groundY = PlaceMath.supportY(host.Position.X, host.Position.Z, false)
	end
	if baseSize ~= nil then
		visual.Size = baseSize * scale
	end
	local height = visual.Size.Y
	visual.CFrame = CFrame.new(host.Position.X, groundY + height * 0.5, host.Position.Z)
		* CFrame.Angles(0, math.rad(yaw), 0)
end

local function retargetHighlight(host: any, visual: any)
	local highlight = host:FindFirstChild("SizeSilhouette")
	if highlight and highlight:IsA("Highlight") then
		highlight.Adornee = visual
	end
end

local function destroyVisual(host: any)
	local visual = visuals[host]
	if visual then
		ClientAssets.releasePaint(assets, visual)
		visual:Destroy()
		visuals[host] = nil
	end
	lastPose[host] = nil
	hostGen[host] = (hostGen[host] or 0) + 1
end

local function syncHost(host: any)
	if host:GetAttribute("Pet02Cc0Active") ~= true or host.Parent == nil then
		destroyVisual(host)
		return
	end
	local gen = hostGen[host] or 0
	if hostGen[host] == nil then
		hostGen[host] = 0
		gen = 0
	end
	local mesh = ensureMesh()
	if mesh == nil or not hostAlive(host, gen) then
		return
	end
	local visual = visuals[host]
	if visual == nil or visual.Parent == nil then
		visual = mesh:Clone()
		visual.Name = "Pet02Cc0Fox"
		visual:SetAttribute("Pet02Cc0", true)
		visual.Transparency = 1
		placeVisual(visual, host)
		visual.Parent = visualFolder()
		visuals[host] = visual
		lastPose[host] = poseKey(host)
	elseif lastPose[host] ~= poseKey(host) then
		placeVisual(visual, host)
		lastPose[host] = poseKey(host)
	end
	if not hostAlive(host, gen) then
		destroyVisual(host)
		return
	end
	local painted = paint(visual)
	if not hostAlive(host, gen) then
		destroyVisual(host)
		return
	end
	if painted then
		visual.Transparency = 0
		retargetHighlight(host, visual)
	else
		visual.Transparency = 1
		task.delay(ClientAssets.COOLDOWN, function()
			if host.Parent ~= nil and host:GetAttribute("Pet02Cc0Active") == true then
				syncHost(host)
			end
		end)
	end
end

local function bindHost(host: any)
	if not host:IsA("BasePart") then
		return
	end
	host:GetAttributeChangedSignal("Pet02Cc0Active"):Connect(function()
		syncHost(host)
	end)
	host:GetAttributeChangedSignal("Pet02Cc0Scale"):Connect(function()
		syncHost(host)
	end)
	host:GetAttributeChangedSignal("Pet02Cc0Yaw"):Connect(function()
		syncHost(host)
	end)
	host:GetAttributeChangedSignal("Pet02Cc0GroundY"):Connect(function()
		syncHost(host)
	end)
	host:GetPropertyChangedSignal("Position"):Connect(function()
		syncHost(host)
	end)
	syncHost(host)
end

CollectionService:GetInstanceAddedSignal(HOST_TAG):Connect(bindHost)
CollectionService:GetInstanceRemovedSignal(HOST_TAG):Connect(destroyVisual)

for _, host in CollectionService:GetTagged(HOST_TAG) do
	bindHost(host)
end
