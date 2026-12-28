--!strict
-- Client-only albedo. Server-created EditableImage does not replicate and shows checkerboard.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local folder = ReplicatedStorage:WaitForChild("Pet02Cc0")
local albedo = require(folder:WaitForChild("Albedo"))
local AlbedoRle = require(folder:WaitForChild("AlbedoRle"))

local TAG = "Pet02Cc0"
local colorMap: any = nil

local function ensureColorMap(): any
	if colorMap ~= nil then
		return colorMap
	end
	local pixels = AlbedoRle.decode(albedo)
	colorMap = AssetService:CreateEditableImage({
		Size = Vector2.new(albedo.width, albedo.height),
	})
	if colorMap == nil then
		error("[Pet02Cc0] CreateEditableImage failed")
	end
	colorMap:WritePixelsBuffer(Vector2.zero, Vector2.new(albedo.width, albedo.height), pixels)
	return colorMap
end

local function paint(inst: Instance)
	if not inst:IsA("MeshPart") then
		return
	end
	if inst:GetAttribute("Pet02Cc0Painted") == true then
		return
	end
	local ok, err = pcall(function()
		local image = ensureColorMap()
		local appearance = AssetService:CreateSurfaceAppearanceAsync({
			ColorMap = Content.fromObject(image),
		})
		appearance.Name = "Pet02Cc0Albedo"
		appearance.Parent = inst
		inst:SetAttribute("Pet02Cc0Painted", true)
		inst.Color = Color3.new(1, 1, 1)
	end)
	if not ok then
		warn("[Pet02Cc0] client texture failed: " .. tostring(err))
	end
end

for _, inst in CollectionService:GetTagged(TAG) do
	paint(inst)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(paint)

-- MeshParts can replicate a moment before the tag.
Workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("MeshPart") and inst:GetAttribute("Pet02Cc0") == true then
		paint(inst)
	end
end)
for _, inst in Workspace:GetDescendants() do
	if inst:IsA("MeshPart") and inst:GetAttribute("Pet02Cc0") == true then
		paint(inst)
	end
end
