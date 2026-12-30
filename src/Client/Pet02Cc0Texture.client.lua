--!strict
-- Client rebuilds the spark fox mesh and albedo locally.
-- Shared mesh/color use a waiter queue. Visual ownership is instance + generation.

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
local hostConns: { [any]: { RBXScriptConnection } } = {}
local schedulerArmed = false

local function now(): number
	return os.clock()
end

local function report(message: string)
	warn("[Pet02Cc0] " .. message)
end

local function inWorkspace(host: any): boolean
	return host ~= nil and host:IsDescendantOf(Workspace) == true
end

local function hostAlive(host: any, gen: number): boolean
	if not inWorkspace(host) then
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

local function owns(host: any, visual: any, gen: number): boolean
	return hostAlive(host, gen) and visuals[host] == visual and hostGen[host] == gen
end

local syncHost: (any) -> ()
local unbindHost: (any) -> ()

local function hostBound(host: any): boolean
	return host ~= nil
		and hostConns[host] ~= nil
		and inWorkspace(host)
		and CollectionService:HasTag(host, HOST_TAG)
end

local function wakeWaiters(waiters: { any })
	for _, host in waiters do
		local bound = host ~= nil and hostConns[host] ~= nil
		local tagged = host ~= nil and CollectionService:HasTag(host, HOST_TAG)
		local inTree = inWorkspace(host)
		if ClientAssets.shouldWakeHost(bound, tagged, inTree) then
			syncHost(host)
		end
	end
end

local function armScheduler()
	if schedulerArmed then
		return
	end
	schedulerArmed = true
	task.delay(ClientAssets.COOLDOWN, function()
		schedulerArmed = false
		for host in hostConns do
			if not inWorkspace(host) then
				unbindHost(host)
			elseif host:GetAttribute("Pet02Cc0Active") == true then
				local visual = visuals[host]
				if visual == nil or visual.Transparency >= 1 then
					syncHost(host)
				end
			end
		end
	end)
end

local function destroyOwned(visual: any)
	if visual == nil then
		return
	end
	ClientAssets.dropLive(assets, visual)
	pcall(function()
		visual:Destroy()
	end)
end

local function ensureMesh(waiter: any): any
	local gate = ClientAssets.beginMesh(assets, now())
	if gate == "ready" then
		return assets.mesh
	end
	if gate == "wait" or gate == "exhausted" then
		if waiter ~= nil then
			ClientAssets.waitMesh(assets, waiter)
		end
		armScheduler()
		return nil
	end
	local created: any = nil
	local ok, result = pcall(function()
		local editableMesh = BuildMesh.createEditableMesh(AssetService, meshData)
		created = BuildMesh.createMeshPart(AssetService, editableMesh)
		created.Name = "Pet02Cc0ClientTemplate"
		created.Transparency = 1
		created.Parent = nil
		return created
	end)
	local waiters = ClientAssets.takeMeshWaiters(assets)
	if not ok then
		if created ~= nil then
			pcall(function()
				created:Destroy()
			end)
		end
		ClientAssets.failMesh(assets, result, now())
		report("client mesh build failed: " .. tostring(result))
		armScheduler()
		wakeWaiters(waiters)
		return nil
	end
	ClientAssets.commitMesh(assets, result)
	baseSize = result.Size
	wakeWaiters(waiters)
	return result
end

local function ensureColorMap(waiter: any): any
	local gate = ClientAssets.beginColor(assets, now())
	if gate == "ready" then
		return assets.color
	end
	if gate == "wait" or gate == "exhausted" then
		if waiter ~= nil then
			ClientAssets.waitColor(assets, waiter)
		end
		armScheduler()
		return nil
	end
	local image: any = nil
	local ok, result = pcall(function()
		local pixels = AlbedoRle.decode(albedo)
		image = AssetService:CreateEditableImage({
			Size = Vector2.new(albedo.width, albedo.height),
		})
		if image == nil then
			error("CreateEditableImage failed")
		end
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(albedo.width, albedo.height), pixels)
		return image
	end)
	local waiters = ClientAssets.takeColorWaiters(assets)
	if not ok then
		if image ~= nil then
			pcall(function()
				image:Destroy()
			end)
		end
		ClientAssets.failColor(assets, result, now())
		report("client albedo failed: " .. tostring(result))
		armScheduler()
		wakeWaiters(waiters)
		return nil
	end
	ClientAssets.commitColor(assets, result)
	wakeWaiters(waiters)
	return result
end

local function paint(host: any, visual: any, gen: number): boolean
	if not owns(host, visual, gen) or not ClientAssets.isLive(assets, visual) then
		return false
	end
	local gate = ClientAssets.beginPaint(assets, visual, now())
	if gate == "ready" then
		return visual:FindFirstChild("Pet02Cc0Albedo") ~= nil
	end
	if gate ~= "start" then
		armScheduler()
		return false
	end
	if assets.color == nil then
		local imageWait = ensureColorMap(host)
		if imageWait == nil then
			ClientAssets.releasePaint(assets, visual)
			ClientAssets.markLive(assets, visual)
			return false
		end
	end
	local appearance: any = nil
	local ok, err = pcall(function()
		local image = assets.color
		if image == nil then
			error(assets.colorError or "albedo not ready")
		end
		appearance = AssetService:CreateSurfaceAppearanceAsync({
			ColorMap = Content.fromObject(image),
		})
	end)
	if not owns(host, visual, gen) or not ClientAssets.isLive(assets, visual) then
		if appearance ~= nil then
			pcall(function()
				appearance:Destroy()
			end)
		end
		return false
	end
	if not ok then
		if appearance ~= nil then
			pcall(function()
				appearance:Destroy()
			end)
		end
		ClientAssets.failPaint(assets, visual, err, now())
		report("client texture failed: " .. tostring(err))
		armScheduler()
		return false
	end
	appearance.Name = "Pet02Cc0Albedo"
	appearance.Parent = visual
	visual.Color = Color3.new(1, 1, 1)
	if not ClientAssets.commitPaint(assets, visual) then
		pcall(function()
			appearance:Destroy()
		end)
		return false
	end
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
	local x = host.Position.X
	local z = host.Position.Z
	if groundY >= PlaceMath.SPAWN_TOP_Y - 1e-3 and math.abs(yaw - PlaceMath.combatYaw()) < 1e-3 then
		x = PlaceMath.combatVisualX(host.Position.X, scale)
	end
	visual.CFrame = CFrame.new(x, groundY + height * 0.5, z) * CFrame.Angles(0, math.rad(yaw), 0)
end

local function retargetHighlight(host: any, visual: any)
	local highlight = host:FindFirstChild("SizeSilhouette")
	if highlight and highlight:IsA("Highlight") then
		highlight.Adornee = visual
	end
end

local function destroyVisual(host: any)
	local visual = visuals[host]
	visuals[host] = nil
	lastPose[host] = nil
	ClientAssets.dropWaiter(assets, host)
	if visual then
		destroyOwned(visual)
	end
	hostGen[host] = (hostGen[host] or 0) + 1
end

syncHost = function(host: any)
	if not hostBound(host) then
		return
	end
	if host:GetAttribute("Pet02Cc0Active") ~= true or not inWorkspace(host) then
		destroyVisual(host)
		return
	end
	if hostGen[host] == nil then
		hostGen[host] = 0
	end
	local gen = hostGen[host]
	local mesh = ensureMesh(host)
	if mesh == nil or not hostAlive(host, gen) then
		return
	end
	local visual = visuals[host]
	if visual ~= nil and visual.Parent == nil then
		destroyOwned(visual)
		visuals[host] = nil
		visual = nil
	end
	if visual == nil then
		visual = mesh:Clone()
		visual.Name = "Pet02Cc0Fox"
		visual:SetAttribute("Pet02Cc0", true)
		visual.Transparency = 1
		placeVisual(visual, host)
		visual.Parent = visualFolder()
		visuals[host] = visual
		ClientAssets.markLive(assets, visual)
		lastPose[host] = poseKey(host)
	elseif lastPose[host] ~= poseKey(host) then
		placeVisual(visual, host)
		lastPose[host] = poseKey(host)
	end
	if not owns(host, visual, gen) then
		if visuals[host] == visual then
			destroyVisual(host)
		else
			destroyOwned(visual)
		end
		return
	end
	local painted = paint(host, visual, gen)
	if not owns(host, visual, gen) then
		if visuals[host] == visual then
			destroyVisual(host)
		else
			destroyOwned(visual)
		end
		return
	end
	if painted then
		visual.Transparency = 0
		retargetHighlight(host, visual)
	else
		visual.Transparency = 1
		armScheduler()
	end
end

unbindHost = function(host: any)
	local conns = hostConns[host]
	if conns then
		for _, conn in conns do
			conn:Disconnect()
		end
	end
	hostConns[host] = nil
	destroyVisual(host)
	hostGen[host] = nil
	lastPose[host] = nil
	ClientAssets.dropWaiter(assets, host)
end

local function bindHost(host: any)
	if not inWorkspace(host) or not CollectionService:HasTag(host, HOST_TAG) then
		return
	end
	if not host:IsA("BasePart") then
		return
	end
	if hostConns[host] ~= nil then
		syncHost(host)
		return
	end
	local conns: { RBXScriptConnection } = {}
	table.insert(
		conns,
		host:GetAttributeChangedSignal("Pet02Cc0Active"):Connect(function()
			syncHost(host)
		end)
	)
	table.insert(
		conns,
		host:GetAttributeChangedSignal("Pet02Cc0Scale"):Connect(function()
			syncHost(host)
		end)
	)
	table.insert(
		conns,
		host:GetAttributeChangedSignal("Pet02Cc0Yaw"):Connect(function()
			syncHost(host)
		end)
	)
	table.insert(
		conns,
		host:GetAttributeChangedSignal("Pet02Cc0GroundY"):Connect(function()
			syncHost(host)
		end)
	)
	table.insert(
		conns,
		host:GetPropertyChangedSignal("Position"):Connect(function()
			syncHost(host)
		end)
	)
	table.insert(
		conns,
		host.ChildAdded:Connect(function(child)
			local visual = visuals[host]
			if visual ~= nil and child.Name == "SizeSilhouette" and child:IsA("Highlight") then
				child.Adornee = visual
			end
		end)
	)
	table.insert(
		conns,
		host.Destroying:Connect(function()
			unbindHost(host)
		end)
	)
	table.insert(
		conns,
		host.AncestryChanged:Connect(function()
			if not inWorkspace(host) then
				unbindHost(host)
			end
		end)
	)
	hostConns[host] = conns
	syncHost(host)
end

CollectionService:GetInstanceAddedSignal(HOST_TAG):Connect(bindHost)
CollectionService:GetInstanceRemovedSignal(HOST_TAG):Connect(unbindHost)
Workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("BasePart") and CollectionService:HasTag(inst, HOST_TAG) then
		bindHost(inst)
	end
end)

for _, host in CollectionService:GetTagged(HOST_TAG) do
	if inWorkspace(host) and CollectionService:HasTag(host, HOST_TAG) then
		bindHost(host)
	end
end
