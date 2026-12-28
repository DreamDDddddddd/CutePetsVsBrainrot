--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ValidateConfig = require(ReplicatedStorage.Shared.ValidateConfig)
local RoguePicker = require(ReplicatedStorage.Shared.RoguePicker)
local bundle = require(script.Parent.ConfigBundle)
local ProfileService = require(script.Parent.ProfileService)
local MarketplaceStub = require(script.Parent.MarketplaceStub)
local PaidRandomPolicy = require(script.Parent.PaidRandomPolicy)
local Analytics = require(script.Parent.Analytics)
local Net = require(script.Parent.Net)
local WaveRunner = require(script.Parent.WaveRunner)
local DisplayBaseService = require(script.Parent.DisplayBaseService)
local GuardNestService = require(script.Parent.GuardNestService)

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
print(
	string.format(
		"[CutePetsVsBrainrot] config ok — %d pet slots, %d playable, map_01 x%d",
		#bundle.pets.list,
		playable,
		#bundle.waves.byId.map_01.waves
	)
)

ProfileService.start(bundle)

local deps: any
local policy = PaidRandomPolicy.new({
	onChange = function(player)
		deps.push(player)
	end,
})

deps = {
	policy = policy,
	bundle = bundle,
	profiles = ProfileService,
	analytics = Analytics.track,
	pickRogue = RoguePicker.pick,
	push = function(_player) end,
}

local push = Net.attach(deps)

GuardNestService.install({
	flags = bundle.flags,
	profiles = ProfileService,
	isInCombat = function(player)
		return WaveRunner.isActive(player)
	end,
	anyCombat = function()
		return DisplayBaseService.inCombat()
	end,
	onDrop = function(player)
		deps.onEggDropped(player)
	end,
})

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
		-- TextScaled filled the 22x8 stud Sign and read as a giant world overlay.
		label.TextScaled = false
		label.TextSize = 56
		label.TextWrapped = true
		label.Text = "Cute Pets vs Brainrot"
		label.Parent = gui
	end
end

dressSign()
DisplayBaseService.install()

local function onPlayer(player: Player)
	policy:request(player)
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
	policy:forget(player)
	WaveRunner.stop(player)
	ProfileService.save(player)
	ProfileService.forget(player)
end)

game:BindToClose(function()
	ProfileService.saveAll()
	task.wait(1)
end)
