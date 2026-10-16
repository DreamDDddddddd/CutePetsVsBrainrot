--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ValidateConfig = require(ReplicatedStorage.Shared.ValidateConfig)
local RoguePicker = require(ReplicatedStorage.Shared.RoguePicker)
local bundle = require(script.Parent.ConfigBundle)
local ProfileService = require(script.Parent.ProfileService)
local MarketplaceStub = require(script.Parent.MarketplaceStub)
local Analytics = require(script.Parent.Analytics)
local Net = require(script.Parent.Net)
local WaveRunner = require(script.Parent.WaveRunner)

local report = ValidateConfig.check(bundle)
if not report.ok then
	error("[CutePetsVsBrainrot] config invalid\n" .. table.concat(report.errors, "\n"))
end

local playable = 0
for _, pet in bundle.pets.list do
	if pet.enabled == true and pet.reserved ~= true then
		playable += 1
	end
end
print(string.format(
	"[CutePetsVsBrainrot] config ok — %d pet slots, %d playable, map_01 x%d",
	#bundle.pets.list,
	playable,
	#bundle.waves.byId.map_01.waves
))

ProfileService.start(bundle)

local deps = {
	bundle = bundle,
	profiles = ProfileService,
	analytics = Analytics.track,
	pickRogue = RoguePicker.pick,
	push = function(_player) end,
}

local push = Net.attach(deps)

MarketplaceStub.attach({
	products = bundle.products,
	flags = bundle.flags,
	getProfile = ProfileService.get,
	push = push,
	analytics = Analytics.track,
})

local function dressSign()
	local lobby = Workspace:FindFirstChild("Lobby")
	local sign = lobby and lobby:FindFirstChild("Sign")
	if sign == nil or not sign:IsA("BasePart") then
		return
	end
	if sign:FindFirstChild("Title_Front") then
		return
	end
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Title_" .. face.Name
		gui.Face = face
		gui.CanvasSize = Vector2.new(800, 320)
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.fromRGB(244, 239, 230)
		label.TextScaled = true
		label.Text = "Cute Pets vs Brainrot"
		label.Parent = gui
	end
end

dressSign()

local function onPlayer(player: Player)
	local profile = ProfileService.load(player)
	MarketplaceStub.syncOwnership(player, profile, {
		products = bundle.products,
		flags = bundle.flags,
		push = push,
	})
	push(player)
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	WaveRunner.stop(player)
	ProfileService.save(player)
	ProfileService.forget(player)
end)

game:BindToClose(function()
	ProfileService.saveAll()
	task.wait(1)
end)
