--!strict
-- Placeholder lobby HUD. Colored frames only — no paid asset ids.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local LevelPresentation = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LevelPresentation"))
local LobbyPolish = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LobbyPolish"))
local DisplaySlots = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DisplaySlots"))
local StateDiff = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StateDiff"))
local HatchVfx = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HatchVfx"))
local ShieldHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShieldHud"))
local FrontlineBoost = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FrontlineBoost"))
local BossReadable = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BossReadable"))
local LobbyZones = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LobbyZones"))
local TraitFuse = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TraitFuse"))
local HudSafe = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HudSafe"))
local EggOdds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EggOdds"))
local HomeGraybox = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HomeGraybox"))
local ValidationLevel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ValidationLevel"))
local RogueOffer = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RogueOffer"))
local CollectionFeedback = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CollectionFeedback"))
local ConfigFolder = ReplicatedStorage:WaitForChild("Config")
local EggPoolsCfg = require(ConfigFolder:WaitForChild("EggPools"))
local PetsCfg = require(ConfigFolder:WaitForChild("Pets"))
local RaritiesCfg = require(ConfigFolder:WaitForChild("Rarities"))
local QualitiesCfg = require(ConfigFolder:WaitForChild("Qualities"))
local SizeTiersCfg = require(ConfigFolder:WaitForChild("SizeTiers"))
local ElementsCfg = require(ConfigFolder:WaitForChild("Elements"))
local ValidationLevelsCfg = require(ConfigFolder:WaitForChild("ValidationLevels"))
local TweenService = game:GetService("TweenService")

local INK = Color3.fromRGB(28, 36, 48)
local PANEL = Color3.fromRGB(36, 48, 68)
local GOLD = Color3.fromRGB(232, 176, 74)
local CREAM = Color3.fromRGB(244, 239, 230)
local MINT = Color3.fromRGB(120, 196, 150)
local MUTED = Color3.fromRGB(168, 176, 188)

local selectedPet: string? = nil
local selectedGem: string? = nil
local state: any = nil
local stateRev: number? = nil
local lastHatchSeq = 0
local hatchReceiptsAdopted = false
local clientHint: string? = nil
local tipSession = CollectionFeedback.newSession()
local prevLobbyView: any = nil
local rogueSlot = RogueOffer.emptySlot()
local rogueClockToken = 0
local rogueClockRunning = false
local resetHatchUi: () -> () = function() end -- EG-09; real body set once the toast exists

local function corner(parent: Instance, radius: number)
	local ui = Instance.new("UICorner")
	ui.CornerRadius = UDim.new(0, radius)
	ui.Parent = parent
end

local function pad(parent: Instance, px: number)
	local ui = Instance.new("UIPadding")
	ui.PaddingTop = UDim.new(0, px)
	ui.PaddingBottom = UDim.new(0, px)
	ui.PaddingLeft = UDim.new(0, px)
	ui.PaddingRight = UDim.new(0, px)
	ui.Parent = parent
end

local gui = Instance.new("ScreenGui")
gui.Name = "CutePetsVsBrainrotHUD"
gui.ResetOnSpawn = false
-- P0 HUD safe-area: left-top system bar only; currency fully readable below inset (CoreUISafeInsets).
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local root = Instance.new("Frame")
root.Name = "Root"
root.BackgroundTransparency = 1
root.Size = UDim2.fromScale(1, 1)
root.Parent = gui

local top = Instance.new("Frame")
top.BackgroundColor3 = INK
top.BackgroundTransparency = 0.12
top.Size = UDim2.new(1, 0, 0, HudSafe.TOP_BAR_HEIGHT)
top.ZIndex = 15
top.Parent = root
local topText = Instance.new("TextLabel")
topText.BackgroundTransparency = 1
topText.Size = UDim2.new(0.4, -16, 1, 0)
topText.Position = UDim2.fromOffset(12, 0)
topText.Font = Enum.Font.GothamBold
topText.TextSize = 18
topText.TextXAlignment = Enum.TextXAlignment.Left
topText.TextColor3 = CREAM
topText.Text = "Cute Pets vs Brainrot"
topText.ZIndex = 16
topText.Parent = top
-- Currency stays inside the top bar (right of title), above drawers (ZIndex 5).
local currencyLabel = Instance.new("TextLabel")
currencyLabel.Name = "Currency"
currencyLabel.BackgroundTransparency = 1
currencyLabel.AnchorPoint = Vector2.new(1, 0)
currencyLabel.Position = UDim2.new(1, -12, 0, HudSafe.currencyTopOffsetY())
currencyLabel.Size = UDim2.new(0.6, -16, 1, 0)
currencyLabel.Font = Enum.Font.GothamBold
currencyLabel.TextSize = 16
currencyLabel.TextScaled = false
currencyLabel.TextXAlignment = Enum.TextXAlignment.Right
currencyLabel.TextColor3 = GOLD
currencyLabel.Text = ""
currencyLabel.ZIndex = 16
currencyLabel.Parent = top

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Position = UDim2.fromOffset(12, 52)
hint.Size = UDim2.new(1, -24, 0, 22)
hint.Font = Enum.Font.Gotham
hint.TextSize = 14
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.TextColor3 = GOLD
hint.Text = ""
hint.Parent = root

-- Screen strip stays off. Combat HP is a bar on the nest fort (HomeGraybox),
-- not a floating chip over the middle of the field. BL-LOBBY-01.
local hpBack = Instance.new("Frame")
hpBack.BackgroundColor3 = Color3.fromRGB(48, 32, 32)
hpBack.Position = UDim2.new(0.28, 0, 0, 78)
hpBack.Size = UDim2.new(0.44, 0, 0, 18)
hpBack.Visible = false
hpBack.Parent = root
corner(hpBack, 6)
local hpFill = Instance.new("Frame")
hpFill.BackgroundColor3 = Color3.fromRGB(196, 92, 78)
hpFill.Size = UDim2.fromScale(1, 1)
hpFill.Parent = hpBack
corner(hpFill, 6)
local hpLabel = Instance.new("TextLabel")
hpLabel.BackgroundTransparency = 1
hpLabel.Size = UDim2.fromScale(1, 1)
hpLabel.Font = Enum.Font.GothamBold
hpLabel.TextSize = 12
hpLabel.TextColor3 = CREAM
hpLabel.Text = ""
hpLabel.Parent = hpBack

local resultBanner = Instance.new("TextLabel")
resultBanner.Name = "ResultBanner"
resultBanner.AnchorPoint = Vector2.new(0.5, 1)
resultBanner.Position = UDim2.new(0.5, 0, 1, -20)
resultBanner.Size = UDim2.fromOffset(320, 84)
resultBanner.BackgroundColor3 = INK
resultBanner.BackgroundTransparency = 0.08
resultBanner.Font = Enum.Font.GothamBold
resultBanner.TextSize = 28
resultBanner.TextYAlignment = Enum.TextYAlignment.Top
resultBanner.TextColor3 = CREAM
resultBanner.TextWrapped = true
resultBanner.Text = ""
resultBanner.Visible = false
resultBanner.ZIndex = 24
resultBanner.Parent = root
corner(resultBanner, 10)
local resultExit = Instance.new("TextLabel")
resultExit.Name = "ResultExit"
resultExit.BackgroundTransparency = 1
resultExit.AnchorPoint = Vector2.new(0.5, 1)
resultExit.Position = UDim2.new(0.5, 0, 1, -10)
resultExit.Size = UDim2.new(1, -16, 0, 22)
resultExit.Font = Enum.Font.Gotham
resultExit.TextSize = 16
resultExit.TextColor3 = CREAM
resultExit.Text = ""
resultExit.ZIndex = 25
resultExit.Parent = resultBanner

-- BR-01 (VFX-11): top-center Boss warn. Does not cover hpBack / bottom nav / squad.
local bossWarnBanner = Instance.new("TextLabel")
bossWarnBanner.Name = "BossWarnBanner"
bossWarnBanner.AnchorPoint = Vector2.new(0.5, 0)
bossWarnBanner.Position = UDim2.new(0.5, 0, 0, HudSafe.TOP_BAR_HEIGHT + 52)
bossWarnBanner.Size = UDim2.fromOffset(320, 36)
bossWarnBanner.BackgroundColor3 = Color3.fromRGB(120, 40, 20)
bossWarnBanner.BackgroundTransparency = 0.15
bossWarnBanner.Font = Enum.Font.GothamBold
bossWarnBanner.TextSize = 18
bossWarnBanner.TextColor3 = GOLD
bossWarnBanner.TextStrokeTransparency = 0.4
bossWarnBanner.Visible = false
bossWarnBanner.ZIndex = 25
bossWarnBanner.Parent = root
corner(bossWarnBanner, 8)

local bossTelegraphBanner = Instance.new("TextLabel")
bossTelegraphBanner.Name = "BossTelegraphBanner"
bossTelegraphBanner.AnchorPoint = Vector2.new(0.5, 0)
bossTelegraphBanner.Position = UDim2.new(0.5, 0, 0, HudSafe.TOP_BAR_HEIGHT + 90)
bossTelegraphBanner.Size = UDim2.fromOffset(240, 30)
bossTelegraphBanner.BackgroundColor3 = Color3.fromRGB(150, 70, 20)
bossTelegraphBanner.BackgroundTransparency = 0.15
bossTelegraphBanner.Font = Enum.Font.GothamBold
bossTelegraphBanner.TextSize = 16
bossTelegraphBanner.TextColor3 = GOLD
bossTelegraphBanner.TextStrokeTransparency = 0.4
bossTelegraphBanner.Visible = false
bossTelegraphBanner.ZIndex = 25
bossTelegraphBanner.Parent = root
corner(bossTelegraphBanner, 8)

local drawShell = Instance.new("Frame")
drawShell.Name = "BossDrawShell"
drawShell.AnchorPoint = Vector2.new(0.5, 0)
drawShell.Position = UDim2.new(0.5, 0, 0, 52)
drawShell.Size = UDim2.fromOffset(360, 280)
drawShell.BackgroundColor3 = Color3.fromRGB(40, 30, 70)
drawShell.BackgroundTransparency = 0.1
drawShell.Visible = false
drawShell.ZIndex = 25
drawShell.Parent = root
corner(drawShell, 8)
local drawBody = Instance.new("TextLabel")
drawBody.Name = "Body"
drawBody.BackgroundTransparency = 1
drawBody.Size = UDim2.fromScale(1, 1)
drawBody.Font = Enum.Font.GothamBold
drawBody.TextSize = 16
drawBody.TextWrapped = true
drawBody.TextColor3 = GOLD
drawBody.ZIndex = 26
drawBody.Parent = drawShell
drawBody.Size = UDim2.new(1, 0, 0, 0)
drawBody.Visible = false -- legacy text hook; SkillPanel/LootGrid carry the content

-- E-BOSS-04: click-away pad (below content) closes the shell locally.
local localDismissedSeq: number? = nil
local lastDrawSeq = 0
local dismissPad = Instance.new("TextButton")
dismissPad.Name = "DismissPad"
dismissPad.BackgroundTransparency = 1
dismissPad.Text = ""
dismissPad.Size = UDim2.fromScale(1, 1)
dismissPad.ZIndex = 25
dismissPad.Parent = drawShell

local skillPanel = Instance.new("Frame")
skillPanel.Name = "SkillPanel"
skillPanel.BackgroundTransparency = 1
skillPanel.Position = UDim2.fromOffset(8, 8)
skillPanel.Size = UDim2.new(1, -16, 0, 80)
skillPanel.ZIndex = 26
skillPanel.Parent = drawShell
local skillBody = Instance.new("TextLabel")
skillBody.Name = "Body"
skillBody.BackgroundTransparency = 1
skillBody.Size = UDim2.fromScale(1, 1)
skillBody.Font = Enum.Font.GothamBold
skillBody.TextSize = 14
skillBody.TextWrapped = true
skillBody.TextYAlignment = Enum.TextYAlignment.Top
skillBody.TextColor3 = GOLD
skillBody.ZIndex = 27
skillBody.Parent = skillPanel

local lootGrid = Instance.new("Frame")
lootGrid.Name = "LootGrid"
lootGrid.BackgroundTransparency = 1
lootGrid.Position = UDim2.fromOffset(8, 96)
lootGrid.Size = UDim2.new(1, -16, 1, -104)
lootGrid.ZIndex = 26
lootGrid.Parent = drawShell
local lootTitle = Instance.new("TextLabel")
lootTitle.Name = "Title"
lootTitle.BackgroundTransparency = 1
lootTitle.Size = UDim2.new(1, 0, 0, 20)
lootTitle.Font = Enum.Font.GothamBold
lootTitle.TextSize = 14
lootTitle.Text = BossReadable.LOOT_TITLE
lootTitle.TextColor3 = GOLD
lootTitle.ZIndex = 27
lootTitle.Parent = lootGrid
local lootCellGuis: { any } = {}
do
	local cols, rows = BossReadable.LOOT_COLS, BossReadable.LOOT_ROWS
	local cw, ch = 104, 44
	for i = 1, cols * rows do
		local r, c = math.floor((i - 1) / cols), (i - 1) % cols
		local cell = Instance.new("TextLabel")
		cell.Name = "Cell" .. i
		cell.Position = UDim2.fromOffset(c * (cw + 4), 24 + r * (ch + 4))
		cell.Size = UDim2.fromOffset(cw, ch)
		cell.Font = Enum.Font.Gotham
		cell.TextSize = 14
		cell.TextColor3 = Color3.fromRGB(255, 255, 255)
		cell.Text = "空"
		cell.ZIndex = 27
		cell.Parent = lootGrid
		corner(cell, 6)
		lootCellGuis[i] = cell
	end
end
local lootGridApi: any = { Title = lootTitle, Cells = lootCellGuis }
local drawShellView: any = { SkillPanel = skillBody, LootGrid = lootGridApi }

dismissPad.MouseButton1Click:Connect(function()
	localDismissedSeq = lastDrawSeq
	drawShell.Visible = false
end)

-- E-FRONTLINE-BOOST-01 HUD: combat only, right edge above the bottom bar. Server owns all numbers.
local boostBtn = Instance.new("TextButton")
boostBtn.Name = "FrontlineBoostButton"
boostBtn.AnchorPoint = Vector2.new(1, 1)
boostBtn.Position = UDim2.new(1, -12, 1, -150)
boostBtn.Size = UDim2.fromOffset(120, 56)
boostBtn.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
boostBtn.Font = Enum.Font.GothamBold
boostBtn.TextSize = 15
boostBtn.TextColor3 = INK
boostBtn.Text = FrontlineBoost.UI_STRINGS.button
boostBtn.Visible = false
boostBtn.Parent = root
corner(boostBtn, 10)
local boostBarBack = Instance.new("Frame")
boostBarBack.Name = "ChargeBack"
boostBarBack.AnchorPoint = Vector2.new(0, 1)
boostBarBack.Position = UDim2.new(0, 6, 1, -4)
boostBarBack.Size = UDim2.new(1, -12, 0, 8)
boostBarBack.BackgroundColor3 = INK
boostBarBack.BackgroundTransparency = 0.4
boostBarBack.Parent = boostBtn
corner(boostBarBack, 4)
local boostBarFill = Instance.new("Frame")
boostBarFill.Name = "ChargeFill"
boostBarFill.Size = UDim2.fromScale(0, 1)
boostBarFill.BackgroundColor3 = Color3.fromRGB(120, 220, 120)
boostBarFill.Parent = boostBarBack
corner(boostBarFill, 4)
local boostNote = Instance.new("TextLabel")
boostNote.Name = "BoostNote"
boostNote.AnchorPoint = Vector2.new(1, 1)
boostNote.Position = UDim2.new(1, -12, 1, -210)
boostNote.Size = UDim2.fromOffset(160, 22)
boostNote.BackgroundTransparency = 1
boostNote.Font = Enum.Font.GothamBold
boostNote.TextSize = 14
boostNote.TextColor3 = Color3.fromRGB(255, 255, 255)
boostNote.TextStrokeTransparency = 0.4
boostNote.Text = ""
boostNote.Visible = false
boostNote.Parent = root
local boostNoteUntil = 0
local function showBoostNote(text: string)
	boostNote.Text = text
	boostNote.Visible = true
	boostNoteUntil = os.clock() + 1.5
	task.delay(1.6, function()
		if os.clock() >= boostNoteUntil then
			boostNote.Visible = false
		end
	end)
end

boostBtn.MouseButton1Click:Connect(function()
	local boost = if state ~= nil and state.match ~= nil then state.match.boost else nil
	if boost == nil then
		return
	end
	if (boost.boostMult or 1) > 1 then
		showBoostNote(FrontlineBoost.message("on_cooldown"))
	elseif (boost.boostCharge or 0) < 1 then
		showBoostNote(FrontlineBoost.message("not_ready"))
	else
		local remote = remotes:FindFirstChild("RequestFrontlineBoost")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer()
		end
	end
end)
task.spawn(function()
	local result = remotes:WaitForChild("FrontlineBoostResult")
	if result:IsA("RemoteEvent") then
		result.OnClientEvent:Connect(function(payload)
			if type(payload) == "table" and payload.ok ~= true and type(payload.reason) == "string" then
				showBoostNote(FrontlineBoost.message(payload.reason))
			end
		end)
	end
end)

-- SH-12/13 shield strip: text only (VFX-07/08 stay in the world). Below hpBack, left side.
local shieldStrip = Instance.new("Frame")
shieldStrip.Name = "ShieldHudStrip"
shieldStrip.BackgroundColor3 = INK
shieldStrip.BackgroundTransparency = 0.35
shieldStrip.Position = UDim2.new(0, 12, 0, 104)
shieldStrip.Size = UDim2.fromOffset(160, 72)
shieldStrip.Visible = false
shieldStrip.Parent = root
corner(shieldStrip, 6)
local shieldList = Instance.new("UIListLayout")
shieldList.FillDirection = Enum.FillDirection.Vertical
shieldList.SortOrder = Enum.SortOrder.LayoutOrder
shieldList.Parent = shieldStrip
for order, name in { "ReduceLabel", "InvulnLabel", "CoverLabel" } do
	local l = Instance.new("TextLabel")
	l.Name = name
	l.LayoutOrder = order
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -8, 0, if name == "CoverLabel" then 30 else 20)
	l.Font = Enum.Font.GothamBold
	l.TextSize = 13
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = CREAM
	l.Text = ""
	l.Parent = shieldStrip
end

local logLabel = Instance.new("TextLabel")
logLabel.BackgroundColor3 = INK
logLabel.BackgroundTransparency = 0.08
-- Keep log above bottom nav/CTA so IdleHang 底栏与「开始防守」不被盖住（S5）
logLabel.Position = UDim2.new(0, 12, 1, -168)
logLabel.Size = UDim2.new(0.55, -16, 0, 56)
logLabel.ZIndex = 2
logLabel.Font = Enum.Font.Gotham
logLabel.TextSize = 14
logLabel.TextXAlignment = Enum.TextXAlignment.Left
logLabel.TextYAlignment = Enum.TextYAlignment.Top
logLabel.TextColor3 = CREAM
logLabel.TextWrapped = true
logLabel.Text = ""
logLabel.Parent = root
corner(logLabel, 8)
pad(logLabel, 8)

local modal = Instance.new("Frame")
modal.BackgroundColor3 = INK
modal.BackgroundTransparency = 0.05
-- Three small cards along the bottom so the lane stays visible (JD-06).
modal.AnchorPoint = Vector2.new(0.5, 1)
modal.Position = UDim2.new(0.5, 0, 1, -12)
modal.Size = UDim2.new(0.72, 0, 0, 78)
modal.BackgroundTransparency = 1
modal.Visible = false
modal.ZIndex = 30
modal.Parent = root
corner(modal, 12)
local modalTitle = Instance.new("TextLabel")
modalTitle.BackgroundTransparency = 1
modalTitle.Size = UDim2.new(1, 0, 0, 36)
modalTitle.Font = Enum.Font.GothamBold
modalTitle.TextSize = 18
modalTitle.TextColor3 = GOLD
modalTitle.Visible = false
modalTitle.Text = "本局三选一"
modalTitle.Parent = modal
local modalClock = Instance.new("TextLabel")
modalClock.BackgroundTransparency = 1
modalClock.Position = UDim2.fromOffset(0, 0)
modalClock.Size = UDim2.new(1, 0, 0, 18)
modalClock.TextXAlignment = Enum.TextXAlignment.Center
modalClock.Font = Enum.Font.Gotham
modalClock.TextSize = 14
modalClock.TextWrapped = true
modalClock.TextXAlignment = Enum.TextXAlignment.Left
modalClock.TextYAlignment = Enum.TextYAlignment.Top
modalClock.TextColor3 = CREAM
modalClock.Text = ""
modalClock.Parent = modal
local modalList = Instance.new("Frame")
modalList.BackgroundTransparency = 1
modalList.Position = UDim2.fromOffset(0, 22)
modalList.Size = UDim2.new(1, 0, 0, 52)
modalList.Parent = modal
local modalLayout = Instance.new("UIListLayout")
modalLayout.FillDirection = Enum.FillDirection.Horizontal
modalLayout.Padding = UDim.new(0, 8)
modalLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
modalLayout.Parent = modalList

-- UX-02: non-modal, closable light tip. Sits under the hint, above combat HP
-- / below the currency bar. ZIndex below the start CTA and nav so it cannot
-- intercept 开战 / 抽蛋 / 背包. Session dismiss only (see CollectionFeedback).
local lobbyTip = Instance.new("Frame")
lobbyTip.Name = "LobbyLightTip"
lobbyTip.AnchorPoint = Vector2.new(0.5, 0)
lobbyTip.Position = UDim2.new(0.5, 0, 0, 78)
lobbyTip.Size = UDim2.fromOffset(420, 0)
lobbyTip.AutomaticSize = Enum.AutomaticSize.Y
lobbyTip.BackgroundColor3 = PANEL
lobbyTip.BackgroundTransparency = 0.08
lobbyTip.Visible = false
lobbyTip.ZIndex = 12
lobbyTip.Parent = root
corner(lobbyTip, 10)
pad(lobbyTip, 8)
local lobbyTipText = Instance.new("TextLabel")
lobbyTipText.BackgroundTransparency = 1
lobbyTipText.Size = UDim2.new(1, -36, 0, 0)
lobbyTipText.AutomaticSize = Enum.AutomaticSize.Y
lobbyTipText.Font = Enum.Font.Gotham
lobbyTipText.TextSize = 14
lobbyTipText.TextWrapped = true
lobbyTipText.TextXAlignment = Enum.TextXAlignment.Left
lobbyTipText.TextColor3 = CREAM
lobbyTipText.Text = ""
lobbyTipText.ZIndex = 12
lobbyTipText.Parent = lobbyTip
local lobbyTipClose = Instance.new("TextButton")
lobbyTipClose.AnchorPoint = Vector2.new(1, 0)
lobbyTipClose.Position = UDim2.new(1, 0, 0, 0)
lobbyTipClose.Size = UDim2.fromOffset(28, 24)
lobbyTipClose.BackgroundTransparency = 1
lobbyTipClose.Font = Enum.Font.GothamBold
lobbyTipClose.TextSize = 18
lobbyTipClose.Text = "×"
lobbyTipClose.TextColor3 = MUTED
lobbyTipClose.ZIndex = 13
lobbyTipClose.Parent = lobbyTip

local function applyLobbyTip()
	local tip = if tipSession ~= nil then tipSession.current else nil
	if tip ~= nil and CollectionFeedback.containsPowerClaim(tip.text) then
		tipSession.current = nil
		tip = nil
	end
	if tip == nil then
		lobbyTip.Visible = false
		lobbyTipText.Text = ""
		return
	end
	lobbyTip.Visible = true
	lobbyTipText.Text = tip.text
end

local function applyRogueClock()
	if state == nil then
		modal.Visible = false
		modalClock.Text = ""
		return rogueSlot
	end
	rogueSlot = RogueOffer.reduce(rogueSlot, state.match, RogueOffer.platformUnix())
	modal.Visible = rogueSlot.visible
	modalClock.Text = rogueSlot.caption or ""
	return rogueSlot
end

local function startRogueClock()
	if rogueClockRunning then
		return
	end
	rogueClockRunning = true
	rogueClockToken += 1
	local token = rogueClockToken
	task.spawn(function()
		while token == rogueClockToken do
			applyRogueClock()
			if rogueSlot.visible ~= true then
				break
			end
			task.wait(0.25)
		end
		if token == rogueClockToken then
			rogueClockRunning = false
		end
	end)
end

lobbyTipClose.MouseButton1Click:Connect(function()
	if tipSession ~= nil then
		CollectionFeedback.dismiss(tipSession, state)
		applyLobbyTip()
	end
end)

local function button(parent: Instance, text: string, order: number, color: Color3, callback: () -> ())
	local widget = Instance.new("TextButton")
	widget.LayoutOrder = order
	widget.Size = UDim2.new(1, 0, 0, 36)
	widget.BackgroundColor3 = color
	widget.AutoButtonColor = true
	widget.Font = Enum.Font.GothamBold
	widget.TextSize = 15
	widget.TextColor3 = INK
	widget.Text = text
	widget.Parent = parent
	corner(widget, 8)
	widget.MouseButton1Click:Connect(callback)
	return widget
end

local function selectedId(): string?
	return selectedPet
end

local function fire(remoteName: string, payload: any, extra: any?)
	local remote = remotes:FindFirstChild(remoteName)
	if remote and remote:IsA("RemoteEvent") then
		if extra ~= nil then
			remote:FireServer(payload, extra)
		else
			remote:FireServer(payload)
		end
	end
end

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

-- Panel state machine: IdleHang (openPanel == nil) / Panel(X) / Combat (see syncUi).
local openPanel: string? = nil
local drawers: { [string]: Frame } = {}
local navButtons: { [string]: TextButton } = {}

local function label(
	parent: Instance,
	text: string,
	sortOrder: number,
	color: Color3,
	height: number,
	size: number
): TextLabel
	local widget = Instance.new("TextLabel")
	widget.LayoutOrder = sortOrder
	widget.BackgroundTransparency = 1
	widget.Size = UDim2.new(1, 0, 0, height)
	widget.Font = Enum.Font.GothamBold
	widget.TextSize = size
	widget.TextWrapped = true
	widget.TextXAlignment = Enum.TextXAlignment.Left
	widget.TextColor3 = color
	widget.Text = text
	widget.Parent = parent
	return widget
end

local function host(parent: Instance, sortOrder: number): Frame
	local frame = Instance.new("Frame")
	frame.LayoutOrder = sortOrder
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return frame
end

local syncUi: () -> ()

-- Right-side drawer (36% width); returns its scrolling body. Header has a close button.
local function makeDrawer(name: string, title: string): ScrollingFrame
	local drawer = Instance.new("Frame")
	drawer.Name = "Drawer" .. name
	drawer.BackgroundColor3 = PANEL
	drawer.BackgroundTransparency = 0.08
	drawer.AnchorPoint = Vector2.new(1, 0)
	drawer.Position = UDim2.new(1, -12, 0, 104)
	drawer.Size = UDim2.new(HudSafe.DRAWER_WIDTH_SCALE, 0, 1, -268)
	drawer.Visible = false
	drawer.ZIndex = 5
	drawer.Parent = root
	corner(drawer, 10)
	-- Width is Scale-locked at HudSafe.DRAWER_WIDTH_SCALE; MaxSize only caps ultra-wide screens.
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(720, math.huge)
	sizeLimit.Parent = drawer
	label(drawer, title, 1, GOLD, 40, 18).Position = UDim2.fromOffset(12, 0)
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 0)
	close.Size = UDim2.fromOffset(64, HudSafe.MIN_TOUCH_PX)
	close.BackgroundColor3 = CREAM
	close.Font = Enum.Font.GothamBold
	close.TextSize = 14
	close.TextColor3 = INK
	close.Text = "关闭"
	close.Parent = drawer
	corner(close, 8)
	close.MouseButton1Click:Connect(function()
		resetHatchUi()
		openPanel = nil
		syncUi()
	end)
	local body = Instance.new("ScrollingFrame")
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Position = UDim2.fromOffset(0, HudSafe.MIN_TOUCH_PX)
	body.Size = UDim2.new(1, 0, 1, -HudSafe.MIN_TOUCH_PX)
	body.ScrollBarThickness = 6
	body.CanvasSize = UDim2.fromOffset(0, 0)
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.Parent = drawer
	pad(body, 8)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body
	drawers[name] = drawer
	return body
end

local eggBody = makeDrawer("egg", "抽蛋")
local petsBody = makeDrawer("pets", "宠物")
local fuseBody = makeDrawer("fuse", "融合")
local moreBody = makeDrawer("more", "更多")

-- Main CTA: always above drawers, hidden only in Combat.
local startButton = button(root, "开始防守", 1, GOLD, function()
	fire("StartMatch", {})
end)
startButton.AnchorPoint = Vector2.new(1, 1)
startButton.Position = UDim2.new(1, -12, 1, -90)
startButton.Size = UDim2.fromOffset(200, 56)
startButton.TextSize = 22
startButton.ZIndex = 20

-- Single soft CTA pulse (startButton only); cancelled in combat via syncUi.
local ctaPulse: Tween? = nil
local function setCtaPulse(on: boolean)
	if on and ctaPulse == nil then
		local tween = TweenService:Create(
			startButton,
			TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ BackgroundTransparency = LobbyPolish.CTA_PULSE_TRANSPARENCY }
		)
		ctaPulse = tween
		tween:Play()
	elseif not on and ctaPulse ~= nil then
		ctaPulse:Cancel()
		ctaPulse = nil
		startButton.BackgroundTransparency = 0
	end
end

local navBar = Instance.new("Frame")
navBar.BackgroundTransparency = 1
navBar.AnchorPoint = Vector2.new(0, 1)
navBar.Position = UDim2.new(0, 12, 1, -90)
navBar.Size = UDim2.new(1, -236, 0, 56)
navBar.ZIndex = 20
navBar.Parent = root
local navLimit = Instance.new("UISizeConstraint")
navLimit.MaxSize = Vector2.new(480, 56)
navLimit.Parent = navBar
local navLayout = Instance.new("UIListLayout")
navLayout.FillDirection = Enum.FillDirection.Horizontal
navLayout.Padding = UDim.new(0, 6)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.Parent = navBar
for index, entry in LobbyZones.NAV_ITEMS do
	local name = entry[1]
	local nav = button(navBar, entry[2], index, CREAM, function()
		openPanel = if openPanel == name then nil else name
		syncUi()
	end)
	nav.Size = UDim2.new(0.25, -5, 1, 0)
	navButtons[name] = nav
end

local function inCombat(): boolean
	if state ~= nil and state.sceneMode == "combat" then
		return true
	end
	local match = if state ~= nil then state.match else nil
	return match ~= nil
		and (match.active == true or match.status == "victory" or match.status == "defeat" or match.status == "rogue")
end

local function closeAllPanels()
	openPanel = nil
end

-- UX-02: defined after inCombat so the combat check is a real upvalue, not a global.
local function observeLobbyTips(prevView: any, nextView: any, consumed: any)
	CollectionFeedback.observe(tipSession, prevView, nextView, {
		hatchSuccessConsumed = consumed,
		inCombat = inCombat(),
	})
	applyLobbyTip()
end

local slotButtons: { [string]: TextButton } = {}
do
	local orderSlots = 50
	for _, slotId in DisplaySlots.IDS do
		slotButtons[slotId] = button(petsBody, slotId .. "  空", orderSlots, CREAM, function()
			local id = selectedId()
			if id == nil or state == nil or state.sceneMode == "combat" then
				return
			end
			local occupied = nil
			if state.displaySlots then
				for _, slot in state.displaySlots do
					if slot.id == slotId then
						occupied = slot.instanceId
					end
				end
			end
			if occupied == id then
				fire("SetDisplaySlot", { slot = slotId })
			else
				fire("SetDisplaySlot", { slot = slotId, instanceId = id })
			end
		end)
		orderSlots += 1
	end
end

syncUi = function()
	local combat = inCombat()
	if combat then
		closeAllPanels()
	end
	startButton.Visible = LobbyZones.ctaVisible(combat, openPanel)
	setCtaPulse(not combat and openPanel == nil)
	navBar.Visible = not combat
	for name, drawer in drawers do
		drawer.Visible = not combat and openPanel == name
	end
	for name, nav in navButtons do
		nav.BackgroundColor3 = if openPanel == name then GOLD else CREAM
	end
	if Workspace ~= nil then
		local lobby = Workspace:FindFirstChild("Lobby")
		local box = lobby and lobby:FindFirstChild("HomeGraybox")
		local stallPrompt = box and box:FindFirstChild("HomeEggStallPrompt", true)
		if stallPrompt ~= nil and stallPrompt:IsA("ProximityPrompt") then
			stallPrompt.Enabled = not combat
		end
	end
end

-- Egg drawer (E-GACHA-SHOW-01: odds table + size pity bar before hatch)
local busyToken = 0
local selectedEggPool = "starter"
local eggOddsBundle = {
	eggPools = EggPoolsCfg,
	pets = PetsCfg,
	rarities = RaritiesCfg,
	qualities = QualitiesCfg,
	sizeTiers = SizeTiersCfg,
}
local eggDetailsOpen = false
local eggPoolHost = host(eggBody, nextOrder())
local eggPreviewHost = host(eggBody, nextOrder())
local eggOddsHost = host(eggBody, nextOrder())
-- Pinned footer: hatch cost and 「？」 stay on screen while the preview scrolls.
local eggPin = Instance.new("Frame")
eggPin.Name = "EggPin"
eggPin.AnchorPoint = Vector2.new(0, 1)
eggPin.Position = UDim2.new(0, 8, 1, -8)
eggPin.Size = UDim2.new(1, -16, 0, 92)
eggPin.BackgroundTransparency = 1
eggPin.ZIndex = 8
eggPin.Parent = drawers.egg
eggBody.Size = UDim2.new(1, 0, 1, -(HudSafe.MIN_TOUCH_PX + 108))
local eggHatchButton = button(eggBody, "抽日常蛋（10 蛋币）", nextOrder(), MINT, function()
	local pool = EggPoolsCfg.byId[selectedEggPool] or EggPoolsCfg.byId.starter
	local cost = if pool.cost then pool.cost.amount else 10
	-- EG-07: instant tip before remote when tokens obviously short.
	if state ~= nil and type(state.eggTokens) == "number" and state.eggTokens < cost then
		HatchVfx.noteBlocked("not_enough_tokens")
		clientHint = "蛋币不够"
		hint.Text = clientHint
		return
	end
	if not HatchVfx.tryBegin() then
		clientHint = "抽蛋太快了，请稍候"
		hint.Text = clientHint
		return
	end
	clientHint = nil
	-- lastRequestId is presentation correlation only; the server must not
	-- use it to decide rewards or prices.
	fire("HatchEgg", selectedEggPool, HatchVfx.lastRequestId)
	local token = busyToken
	-- GS2-12 recut: busy stays held while the request is pending (released by reply, fail or the EG-08
	-- timeout below). On success the toast/skip window (showHatchToast) owns the busy release.
	-- EG-08: no success/fail reply in time -> hint + release, no lid/reveal.
	task.delay(HatchVfx.FAIL_TIMEOUT_SECONDS, function()
		if busyToken == token then
			busyToken += 1
			local line = HatchVfx.failTimeout()
			if line ~= nil then
				clientHint = line
				hint.Text = line
			end
		end
	end)
end)

local function clearHost(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function eggLine(parent: Frame, text: string, sortOrder: number, color: Color3, height: number?)
	label(parent, text, sortOrder, color, height or 22, 13)
end

-- Same pity inputs for the egg drawer and the pets-drawer 出率来源 (GS2-07/08).
local function oddsPityInputs(): (number, number)
	local pityPulls = 0
	local sizePulls = 0
	if state ~= nil then
		if state.pity ~= nil and type(state.pity.pulls) == "number" then
			pityPulls = state.pity.pulls
		end
		if state.sizePity ~= nil and type(state.sizePity.pulls) == "number" then
			sizePulls = state.sizePity.pulls
		end
	end
	return pityPulls, sizePulls
end

local RARITY_ZH = {
	Common = "普通",
	Rare = "稀有",
	Epic = "史诗",
	Legendary = "传说",
	Mythic = "神话",
}

local function elementTint(elementId: string?): Color3
	local row = if type(elementId) == "string" then ElementsCfg.byId[elementId] else nil
	if row ~= nil and type(row.color) == "table" then
		return Color3.new(row.color[1], row.color[2], row.color[3])
	end
	return CREAM
end

local function refreshEggOdds()
	clearHost(eggPoolHost)
	clearHost(eggPreviewHost)
	clearHost(eggOddsHost)
	local pityPulls, sizePulls = oddsPityInputs()
	local orderN = 0
	local function bump(): number
		orderN += 1
		return orderN
	end
	for _, poolInfo in EggOdds.poolList(EggPoolsCfg) do
		local id = poolInfo.id
		local selected = id == selectedEggPool
		local btn = button(eggPoolHost, poolInfo.name, bump(), if selected then GOLD else CREAM, function()
			selectedEggPool = id
			refreshEggOdds()
		end)
		btn.Size = UDim2.new(1, 0, 0, 36)
	end
	local view = EggOdds.view(eggOddsBundle, selectedEggPool, pityPulls, sizePulls)
	eggHatchButton.Text = string.format("抽%s（%d 蛋币）", view.poolName, view.cost)
	-- Default main view is the prize list from the same pool. Rates stay behind 「？」.
	eggPreviewHost.Visible = not eggDetailsOpen
	eggOddsHost.Visible = eggDetailsOpen
	if not eggDetailsOpen then
		eggLine(eggPreviewHost, "能抽到这些", bump(), GOLD, 22)
		for _, row in view.petRows do
			local pet = PetsCfg.byId[row.id]
			local card = Instance.new("Frame")
			card.LayoutOrder = bump()
			card.Size = UDim2.new(1, 0, 0, 58)
			card.BackgroundColor3 = Color3.fromRGB(24, 32, 44)
			card.Parent = eggPreviewHost
			corner(card, 8)
			local chip = Instance.new("Frame")
			chip.Position = UDim2.fromOffset(8, 11)
			chip.Size = UDim2.fromOffset(36, 36)
			chip.BackgroundColor3 = elementTint(if pet then pet.element_default else nil)
			chip.Parent = card
			corner(chip, 8)
			local name = Instance.new("TextLabel")
			name.BackgroundTransparency = 1
			name.Position = UDim2.fromOffset(52, 6)
			name.Size = UDim2.new(1, -60, 0, 22)
			name.Font = Enum.Font.GothamBold
			name.TextSize = 16
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.TextColor3 = CREAM
			name.Text = if pet then pet.display_name else row.name
			name.Parent = card
			local sub = Instance.new("TextLabel")
			sub.BackgroundTransparency = 1
			sub.Position = UDim2.fromOffset(52, 30)
			sub.Size = UDim2.new(1, -60, 0, 18)
			sub.Font = Enum.Font.Gotham
			sub.TextSize = 13
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.TextColor3 = MUTED
			local rarityId = if pet then pet.rarity else ""
			local rarity = RARITY_ZH[rarityId] or rarityId
			local elementRow = if pet then ElementsCfg.byId[pet.element_default] else nil
			local elementName = if elementRow then elementRow.display_name else ""
			sub.Text = rarity .. "  ·  " .. elementName
			sub.Parent = card
		end
	else
		eggLine(eggOddsHost, EggOdds.DETAILS_TITLE, bump(), GOLD, 22)
		local body = label(eggOddsHost, view.detailsBody, bump(), CREAM, 72, 12)
		body.TextWrapped = true
		eggLine(eggOddsHost, view.sizeBar, bump(), GOLD, 24)
		if view.sizeNote ~= nil then
			eggLine(eggOddsHost, view.sizeNote, bump(), MUTED, 20)
		end
		if view.dynamicNote ~= nil then
			eggLine(eggOddsHost, view.dynamicNote, bump(), MINT, 20)
		end
		eggLine(eggOddsHost, "— " .. EggOdds.COL_RARITY .. " —", bump(), MUTED, 20)
		for _, row in view.rarityRows do
			eggLine(eggOddsHost, row.line, bump(), CREAM, 20)
		end
		eggLine(eggOddsHost, "— 品质 —", bump(), MUTED, 20)
		for _, row in view.qualityRows do
			eggLine(eggOddsHost, row.line, bump(), CREAM, 20)
		end
		eggLine(eggOddsHost, "— " .. EggOdds.COL_SIZE .. " —", bump(), MUTED, 20)
		for _, row in view.sizeRows do
			eggLine(eggOddsHost, row.line, bump(), CREAM, 20)
		end
		eggLine(eggOddsHost, view.sumNote, bump(), MUTED, 20)
		eggLine(eggOddsHost, "— " .. EggOdds.COL_PET .. " —", bump(), MUTED, 20)
		for _, row in view.petRows do
			eggLine(eggOddsHost, row.line, bump(), CREAM, 20)
		end
	end
end

refreshEggOdds()

eggHatchButton.Parent = eggPin
eggHatchButton.AnchorPoint = Vector2.new(0, 1)
eggHatchButton.Position = UDim2.fromScale(0, 1)
eggHatchButton.Size = UDim2.new(1, 0, 0, 44)
eggHatchButton.ZIndex = 9
local eggAskButton = button(eggPin, "？", 1, CREAM, function()
	eggDetailsOpen = not eggDetailsOpen
	refreshEggOdds()
end)
eggAskButton.Size = UDim2.fromOffset(44, 36)
eggAskButton.Position = UDim2.fromOffset(0, 0)
eggAskButton.ZIndex = 9

-- Pets drawer. Squad stays pinned above the scroll so the collection cannot cover it.
local squadBar = Instance.new("Frame")
squadBar.Name = "SquadBar"
squadBar.BackgroundTransparency = 1
squadBar.Position = UDim2.fromOffset(8, HudSafe.MIN_TOUCH_PX)
squadBar.Size = UDim2.new(1, -16, 0, 86)
squadBar.ZIndex = 6
squadBar.Parent = drawers.pets
local squadTitle = label(squadBar, "出战槽 0/6", 0, GOLD, 18, 13)
local squadRow = Instance.new("Frame")
squadRow.Name = "SquadRow"
squadRow.BackgroundTransparency = 1
squadRow.Position = UDim2.fromOffset(0, 22)
squadRow.Size = UDim2.new(1, 0, 0, 58)
squadRow.Parent = squadBar
local squadLayout = Instance.new("UIListLayout")
squadLayout.FillDirection = Enum.FillDirection.Horizontal
squadLayout.Padding = UDim.new(0, 4)
squadLayout.SortOrder = Enum.SortOrder.LayoutOrder
squadLayout.Parent = squadRow
petsBody.Position = UDim2.fromOffset(0, HudSafe.MIN_TOUCH_PX + 86)
petsBody.Size = UDim2.new(1, 0, 1, -(HudSafe.MIN_TOUCH_PX + 86))

local levelAction = "idle"
local fireCombine: () -> ()
local petPreview = host(petsBody, 1)
local levelCostLabel = label(petsBody, "", 2, GOLD, 22, 14)
local levelButton = button(petsBody, "升级选中的宠物", 3, CREAM, function()
	if levelAction == "need" then
		clientHint = "需要4只同种"
		hint.Text = clientHint
		return
	end
	if levelAction == "short" or levelAction == "idle" then
		return
	end
	if levelAction == "exit" then
		fireCombine()
		return
	end
	local id = selectedId()
	if id then
		fire("LevelPet", { instanceId = id })
	end
end)
local petsFrame = host(petsBody, 4)
-- GS2-07/08: 出率来源 for the selected pet. Rows come from EggOdds.codex (which calls EggOdds.view).
local petCodexHost = host(petsBody, 5)
local petCodexOpen = false
local function refreshPetCodex()
	clearHost(petCodexHost)
	if state == nil or selectedPet == nil then
		return
	end
	local petId: string? = nil
	for _, pet in state.pets do
		if pet.instanceId == selectedPet then
			petId = pet.petId
		end
	end
	if petId == nil then
		return
	end
	local toggle = button(
		petCodexHost,
		if petCodexOpen then "收起出率来源" else EggOdds.CODEX_TITLE,
		1,
		CREAM,
		function()
			petCodexOpen = not petCodexOpen
			refreshPetCodex()
		end
	)
	toggle.Size = UDim2.new(1, 0, 0, 36)
	if not petCodexOpen then
		return
	end
	local pityPulls, sizePulls = oddsPityInputs()
	local codex = EggOdds.codex(eggOddsBundle, petId, pityPulls, sizePulls)
	for index, line in codex.lines do
		eggLine(petCodexHost, line, index + 1, if index <= #codex.header then MUTED else CREAM, 20)
	end
end
local function combineIds(selected): { string }
	local ids = {}
	if state == nil then
		return ids
	end
	for _, pet in state.pets do
		local band = if selected.quality == "Gold"
			then pet.quality == "Gold"
			else (pet.quality == "Normal" or pet.quality == "Shiny")
		if pet.petId == selected.petId and pet.element == selected.element and band then
			table.insert(ids, pet.instanceId)
			if #ids >= 4 then
				break
			end
		end
	end
	return ids
end
fireCombine = function()
	if state == nil or selectedPet == nil then
		return
	end
	local selected = nil
	for _, pet in state.pets do
		if pet.instanceId == selectedPet then
			selected = pet
		end
	end
	if selected == nil then
		return
	end
	local ids = combineIds(selected)
	if #ids < 4 then
		clientHint = "需要4只同种"
		hint.Text = clientHint
		return
	end
	fire("CombinePets", { ids = ids })
end

-- Fuse drawer: two tabs, two frames. 特点融合 (path B) never shares a control with 4合1 (path A).
local render: () -> () -- forward: body assigned below, after the drawers
local fuseTab = "trait"
local fuseMaterial: string? = nil
local fuseConfirming = false
local fusePetSeen: string? = nil
local fuseTabButtons: { [string]: TextButton } = {}
local fuseTabBar = Instance.new("Frame")
fuseTabBar.LayoutOrder = 1
fuseTabBar.BackgroundTransparency = 1
fuseTabBar.Size = UDim2.new(1, 0, 0, 36)
fuseTabBar.Parent = fuseBody
local fuseTabRow = Instance.new("UIListLayout")
fuseTabRow.FillDirection = Enum.FillDirection.Horizontal
fuseTabRow.Padding = UDim.new(0, 6)
fuseTabRow.SortOrder = Enum.SortOrder.LayoutOrder
fuseTabRow.Parent = fuseTabBar
local traitFrame = host(fuseBody, 3)
local combineFrame = host(fuseBody, 2)
fuseTabBar.Visible = false

local function resetFuseFlow()
	fuseMaterial = nil
	fuseConfirming = false
end

local function setFuseTab(tab: string)
	if fuseTab ~= tab then
		resetFuseFlow() -- crossing paths always restarts the flow (TT-12)
	end
	fuseTab = tab
	-- Both paths stay on screen. Tabs no longer hide the other confirm button.
	traitFrame.Visible = true
	combineFrame.Visible = true
	for id, widget in fuseTabButtons do
		widget.BackgroundColor3 = if id == tab then GOLD else CREAM
	end
end

for index, entry in TraitFuse.TABS do
	local widget = button(fuseTabBar, entry[2], index, CREAM, function()
		setFuseTab(entry[1])
		render()
	end)
	widget.Size = UDim2.new(0.5, -3, 0, 36)
	fuseTabButtons[entry[1]] = widget
end

label(traitFrame, "特点融合", 0, GOLD, 22, 16)
local traitSelected = label(traitFrame, "", 1, MUTED, 20, 13)
local traitOptions = host(traitFrame, 2)
local traitCompare = label(traitFrame, "", 3, GOLD, 20, 14)
local traitBlocked = label(traitFrame, "", 4, MUTED, 18, 13)
local traitOpenButton = button(traitFrame, "确认特点融合", 5, CREAM, function()
	if fuseMaterial ~= nil then
		fuseConfirming = true
		render()
	end
end)
local traitConfirmCard = host(traitFrame, 6)
local traitBranch = label(traitConfirmCard, "", 1, CREAM, 20, 14)
local traitPay = label(traitConfirmCard, "", 2, CREAM, 20, 14)
local traitWarn = label(traitConfirmCard, "", 3, GOLD, 20, 14)
button(traitConfirmCard, "确定融合", 4, MINT, function()
	local id = selectedId()
	if id and fuseMaterial and fuseConfirming then
		fuseConfirming = false
		fire("FusePet", { instanceId = id, materialId = fuseMaterial })
		fuseMaterial = nil
	end
end)
button(traitConfirmCard, "取消", 5, CREAM, function()
	fuseConfirming = false
	render()
end)
button(traitFrame, "拆掉融合", 7, CREAM, function()
	local id = selectedId()
	if id then
		resetFuseFlow()
		fire("UnfusePet", { instanceId = id })
	end
end)

button(combineFrame, "四只合成金宠", 4, CREAM, fireCombine)
local combinePreview = label(combineFrame, "任意等级可合 · 产出等级=材料最高", 3, MUTED, 40, 13)
local combineSlots = host(combineFrame, 1)
label(combineFrame, "4合1", 0, GOLD, 22, 16)
setFuseTab("trait")

-- More drawer
local moreSelected = label(moreBody, "", 1, MUTED, 20, 13)
local baseButton = button(moreBody, "升级基地", 2, CREAM, function()
	fire("BaseUpgrade", nil)
end)
button(moreBody, "镶上选中的宝石", 3, MINT, function()
	if selectedPet and selectedGem then
		fire("SocketGem", { instanceId = selectedPet, gemInstanceId = selectedGem })
	end
end)
button(moreBody, "卸下选中的宝石", 4, CREAM, function()
	if selectedPet and selectedGem then
		fire("UnsocketGem", { instanceId = selectedPet, gemInstanceId = selectedGem })
	end
end)
label(moreBody, "宝石合成", 5, GOLD, 22, 14)
local craftHost = host(moreBody, 6)
-- Studio debug: only shown when server reports state.studio, and only inside 更多.
local studioHost = host(moreBody, 7)
studioHost.Visible = false
button(studioHost, "工作室：领取 VIP", 1, GOLD, function()
	fire("DevGrantVip", {})
end)
button(studioHost, "工作室：发 4 只满级火花狐", 2, GOLD, function()
	fire("DevGrantPractice", {})
end)

-- E-VALID-LV-01 gray-box: validation level list from registry (VT-02/11/12 shell).
label(moreBody, "验证关（灰盒）", 8, GOLD, 22, 14)
local validHost = host(moreBody, 9)
local validHintLabel = label(moreBody, "", 10, MUTED, 36, 12)
do
	local bundleLite = { validationLevels = ValidationLevelsCfg, flags = nil }
	local entries = ValidationLevel.lobbyEntries(bundleLite, nil, nil)
	for i, entry in entries do
		local title = entry.displayName
		if entry.pvpVariant then
			title = title .. " · Kids/SafeZone"
		end
		local levelId = entry.id
		button(validHost, title, i, CREAM, function()
			validHintLabel.Text = entry.cardHint or ""
			if entry.safeZoneHint then
				validHintLabel.Text = (entry.cardHint or "") .. " · " .. entry.safeZoneHint
			end
			fire("StartMatch", { level_id = levelId })
		end)
	end
	if #entries == 0 then
		label(validHost, "（无验证关）", 1, MUTED, 20, 12)
	end
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function rowButton(parent: Instance, text: string, selected: boolean, sortOrder: number, callback: () -> ())
	local widget = Instance.new("TextButton")
	widget.LayoutOrder = sortOrder
	widget.Size = UDim2.new(1, -4, 0, 44)
	widget.BackgroundColor3 = if selected then Color3.fromRGB(64, 78, 58) else Color3.fromRGB(24, 30, 42)
	widget.AutoButtonColor = true
	widget.Font = Enum.Font.Gotham
	widget.TextSize = 14
	widget.TextXAlignment = Enum.TextXAlignment.Left
	widget.TextColor3 = CREAM
	widget.TextWrapped = true
	widget.Text = text
	widget.Parent = parent
	corner(widget, 8)
	local rowPad = Instance.new("UIPadding")
	rowPad.PaddingLeft = UDim.new(0, 8)
	rowPad.PaddingRight = UDim.new(0, 8)
	rowPad.Parent = widget
	widget.MouseButton1Click:Connect(callback)
end

local function applyCamera()
	local camera = Workspace.CurrentCamera
	if camera == nil or state == nil then
		return
	end
	local match = state.match
	local keep = match
		and match.focus
		and (match.active == true or match.status == "victory" or match.status == "defeat" or match.status == "rogue")
	if keep then
		local focus = match.focus
		camera.CameraType = Enum.CameraType.Scriptable
		-- South of the fort, looking north: ring at the top, lip at the bottom.
		camera.CFrame = CFrame.lookAt(
			Vector3.new(focus[1], focus[2] + HomeGraybox.COMBAT_EYE_Y, focus[3] + HomeGraybox.COMBAT_EYE_Z),
			Vector3.new(focus[1], focus[2] + HomeGraybox.COMBAT_LOOK_Y, focus[3] + HomeGraybox.COMBAT_LOOK_Z)
		)
	elseif camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- M1 greybox: incubator slots + nest actions. Display only; the server decides everything.
-- Left-middle strip, hidden in Combat, never covers the start CTA (bottom-right).
local EMPTY_SLOT = Color3.fromRGB(60, 66, 80)
local FULL_SLOT = Color3.fromRGB(250, 236, 170)
local READY_SLOT = Color3.fromRGB(150, 230, 160)
local incStrip = Instance.new("Frame")
incStrip.Name = "IncubatorStrip"
incStrip.AnchorPoint = Vector2.new(0, 0.5)
incStrip.Position = UDim2.new(0, 12, 0.5, 0)
incStrip.Size = UDim2.fromOffset(190, 0)
incStrip.AutomaticSize = Enum.AutomaticSize.Y
incStrip.BackgroundColor3 = INK
incStrip.BackgroundTransparency = 0.15
incStrip.ZIndex = 4
incStrip.Visible = false
incStrip.Parent = root
corner(incStrip, 10)
pad(incStrip, 8)
do
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = incStrip
end
local incTitle = label(incStrip, "孵化位", 1, CREAM, 18, 14)
local incSlotLabels: { TextLabel } = {}
local incClaimButtons: { TextButton } = {}
local incPutButtons: { TextButton } = {}
for i = 1, 2 do
	local row = Instance.new("TextLabel")
	row.LayoutOrder = 10 + i * 3
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundColor3 = EMPTY_SLOT
	row.Font = Enum.Font.GothamBold
	row.TextSize = 14
	row.TextColor3 = CREAM
	row.Text = ""
	row.Parent = incStrip
	corner(row, 8)
	incSlotLabels[i] = row
	local claim = button(incStrip, "领取 " .. i, 11 + i * 3, MINT, function()
		fire("ClaimEgg", i)
	end)
	claim.Size = UDim2.new(1, 0, 0, 44)
	incClaimButtons[i] = claim
	local put = button(incStrip, "放入孵化位 " .. i, 12 + i * 3, GOLD, function()
		fire("IncubateEgg", i)
	end)
	put.Size = UDim2.new(1, 0, 0, 44)
	incPutButtons[i] = put
end
local stealBtn = button(incStrip, "偷守卫巢的蛋", 30, GOLD, function()
	fire("StealGuardEgg", nil)
end)
stealBtn.Size = UDim2.new(1, 0, 0, 44)
-- M3 one-shot skippable guide for the freshly unlocked nest. Sits in the left strip: never covers the CTA.
local guideLabel = label(incStrip, "守卫巢出现了：靠近偷蛋，带回围栏孵化。", 28, GOLD, 40, 13)
local guideSkip = button(incStrip, "知道了", 29, CREAM, function()
	fire("DismissStealGuide", nil)
end)
guideSkip.Size = UDim2.new(1, 0, 0, 36)
local pickBtn = button(incStrip, "捡起掉落的蛋", 31, GOLD, function()
	fire("PickupGroundEgg", nil)
end)
pickBtn.Size = UDim2.new(1, 0, 0, 44)
-- M2: opt-in toggles + trip button. Hidden unless the server says PVP is live (off / Kids -> all gone).
local pvpAllowBtn = button(incStrip, "", 32, MUTED, function()
	local pv = state and state.pvp or {}
	fire("SetPvpOptIn", { which = "allow_be_stolen", value = not (pv.allowBeStolen == true) })
end)
pvpAllowBtn.Size = UDim2.new(1, 0, 0, 36)
local pvpPartBtn = button(incStrip, "", 33, MUTED, function()
	local pv = state and state.pvp or {}
	fire("SetPvpOptIn", { which = "participate", value = not (pv.participate == true) })
end)
pvpPartBtn.Size = UDim2.new(1, 0, 0, 36)
local tripBtn = button(incStrip, "绊倒", 34, GOLD, function()
	-- display hint only: nearest other player; the server re-checks everything
	local me = game:GetService("Players").LocalPlayer
	local myRoot = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
	if myRoot == nil then
		return
	end
	local best, bestD = nil, math.huge
	for _, other in game:GetService("Players"):GetPlayers() do
		local r = other ~= me and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if r then
			local d = (r.Position - myRoot.Position).Magnitude
			if d < bestD then
				best, bestD = other, d
			end
		end
	end
	if best then
		fire("TripCarryEgg", best.UserId)
	end
end)
tripBtn.Size = UDim2.new(1, 0, 0, 44)
local recvAt = os.clock()
local recvIn: { [number]: number } = {}

-- The stall uses the same egg drawer. It does not open a second panel.
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name ~= "HomeEggStallPrompt" or inCombat() then
		return
	end
	openPanel = "egg"
	syncUi()
end)

local function applyWorldNests(inc: any)
	local lobby = Workspace:FindFirstChild("Lobby")
	local box = lobby and lobby:FindFirstChild("HomeGraybox")
	if box == nil then
		return
	end
	for i = 1, 2 do
		local slot = inc and inc.slots and inc.slots[i]
		local nest = box:FindFirstChild("HomeIncubator_" .. tostring(i))
		local board = nest and nest:FindFirstChild("HomeIncubatorState", true)
		local text = board and board:FindFirstChild("Text")
		local held = box:FindFirstChild("HomeIncubatorEgg_" .. tostring(i))
		local occupied = slot ~= nil and slot.state ~= "empty"
		if text ~= nil and text:IsA("TextLabel") then
			if not occupied then
				text.Text = "空"
			elseif slot.state == "ready" then
				text.Text = "Ready"
			else
				text.Text = "孵化中 " .. tostring(slot.readyIn) .. "s"
			end
		end
		if held ~= nil and held:IsA("BasePart") then
			held.Transparency = if occupied then 0 else 1
		end
	end
end

local function renderIncubator()
	local inc = state and state.incubator
	local combat = inCombat()
	if state == nil or inc == nil or combat then
		incStrip.Visible = false
		return
	end
	local nest = state.guardNest or {}
	local carrying = state.carryingEgg == true
	local showInc = inc.enabled == true
	local showNest = nest.visible == true
	local pv = state.pvp or {}
	local showPvp = LobbyZones.pvpKeysVisible(pv, combat)
	local showGuide = LobbyZones.guideVisible(nest, combat)
	guideLabel.Visible = showGuide
	guideSkip.Visible = showGuide
	incStrip.Visible = showInc or showNest or showPvp or showGuide
	pvpAllowBtn.Visible = showPvp
	pvpPartBtn.Visible = showPvp
	pvpAllowBtn.Text = if pv.allowBeStolen == true then "允许被绊倒掉蛋：开" else "允许被绊倒掉蛋：关"
	pvpPartBtn.Text = if pv.participate == true then "参与绊倒：开" else "参与绊倒：关"
	tripBtn.Visible = showPvp and pv.canTrip == true and (pv.cdLeft or 0) == 0
	incTitle.Visible = showInc
	incTitle.Text = "孵化位"
	recvAt = os.clock()
	for i = 1, 2 do
		local slot = inc.slots and inc.slots[i]
		local row = incSlotLabels[i]
		row.Visible = showInc
		incClaimButtons[i].Visible = showInc and slot ~= nil and slot.state == "ready"
		incPutButtons[i].Visible = showInc and carrying and slot ~= nil and slot.state == "empty"
		if slot == nil or slot.state == "empty" then
			row.Text = "槽" .. i .. "  空"
			row.BackgroundColor3 = EMPTY_SLOT
			row.TextColor3 = MUTED
			recvIn[i] = nil
		elseif slot.state == "ready" then
			row.Text = "槽" .. i .. "  Ready!"
			row.BackgroundColor3 = READY_SLOT
			row.TextColor3 = INK
			recvIn[i] = nil
		else
			row.BackgroundColor3 = FULL_SLOT
			row.TextColor3 = INK
			recvIn[i] = slot.readyIn
			row.Text = "槽" .. i .. "  孵化中 " .. tostring(slot.readyIn) .. "s"
		end
	end
	stealBtn.Visible = showNest and not carrying and nest.nestHasEgg == true
	pickBtn.Visible = showNest and nest.groundEgg == true and not carrying
	if pv.enabled == true and pv.participate == true and nest.groundAnyone == true then
		pickBtn.Visible = showNest and not carrying
	end
	-- BL-LOBBY-02: one focus. A drawer collapses the incubator strip to a single line.
	if openPanel ~= nil then
		for i = 1, 2 do
			incSlotLabels[i].Visible = false
			incClaimButtons[i].Visible = false
			incPutButtons[i].Visible = false
		end
		stealBtn.Visible = false
		guideLabel.Visible = false
		guideSkip.Visible = false
		pickBtn.Visible = false
		pvpAllowBtn.Visible = false
		pvpPartBtn.Visible = false
		tripBtn.Visible = false
	end
	applyWorldNests(inc)
end

-- Countdown text is display only; Ready/claim is decided by the server.
task.spawn(function()
	while true do
		task.wait(1)
		for i = 1, 2 do
			local left = recvIn[i]
			if left ~= nil and incStrip.Visible then
				local shown = math.max(0, left - math.floor(os.clock() - recvAt))
				incSlotLabels[i].Text = "槽" .. i .. "  孵化中 " .. tostring(shown) .. "s"
				local lobby = Workspace:FindFirstChild("Lobby")
				local box = lobby and lobby:FindFirstChild("HomeGraybox")
				local nest = box and box:FindFirstChild("HomeIncubator_" .. tostring(i))
				local board = nest and nest:FindFirstChild("HomeIncubatorState", true)
				local text = board and board:FindFirstChild("Text")
				if text ~= nil and text:IsA("TextLabel") then
					text.Text = "孵化中 " .. tostring(shown) .. "s"
				end
			end
		end
	end
end)

render = function()
	if state == nil then
		return
	end
	local vip = if state.vip then "  ·  VIP" else ""
	currencyLabel.Text =
		HudSafe.formatTopCurrency(state.coins, state.eggTokens, state.pity.pulls, state.pity.ceiling, vip)
	refreshEggOdds()
	refreshPetCodex()
	hint.Text = if clientHint ~= nil then clientHint else (state.hint or "")
	do
		local m = state.match
		if clientHint == nil and m and m.status == "defeat" and type(m.failHint) == "string" and m.failHint ~= "" then
			hint.Text = m.failHint
		end
		if
			clientHint == nil
			and m
			and m.status ~= "defeat"
			and type(m.cardHint) == "string"
			and m.cardHint ~= ""
			and m.active == true
		then
			-- keep combat tip light; cardHint is also on the gray-box label
		end
	end
	if clientHint == nil and openPanel == nil and not inCombat() and hint.Text == "" then
		hint.Text = LobbyPolish.ctaHintIdle()
	end
	studioHost.Visible = state.studio == true

	local match = state.match
	local combat = inCombat()
	local maxHp = state.baseMax or (match and match.baseMax) or 0
	local hp = state.baseHp or (match and match.baseHp) or maxHp
	-- BL-LOBBY-01: never leave the combat strip over the yard. Numbers sit on the fort.
	hpBack.Visible = false
	if maxHp > 0 then
		hpFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
		if combat and match then
			hpLabel.Text =
				string.format("第 %s 波   基地 %s/%s", tostring(match.wave), tostring(hp), tostring(maxHp))
		else
			hpLabel.Text =
				string.format("基地 %s/%s  出战 %s", tostring(hp), tostring(maxHp), tostring(state.squadCount or 0))
		end
	end
	local ended = combat and match ~= nil and (match.status == "victory" or match.status == "defeat")
	resultBanner.Visible = ended == true
	if match ~= nil and match.status == "victory" then
		resultBanner.Text = "本局胜利"
		resultExit.Text = "正在回大厅"
	elseif match ~= nil and match.status == "defeat" then
		resultBanner.Text = "本局失败"
		resultExit.Text = "正在回大厅"
	else
		resultBanner.Text = ""
		resultExit.Text = ""
	end

	local shield = if match ~= nil then match.shield else nil
	if combat and shield ~= nil and shield.visible == true then
		ShieldHud.applyToGui(shieldStrip, shield)
	else
		shieldStrip.Visible = false
	end

	-- E-FRONTLINE-BOOST-01: button only while in combat AND server pushed boost state (flag on).
	local boost = if match ~= nil then match.boost else nil
	if combat and boost ~= nil then
		boostBtn.Visible = true
		boostBarFill.Size = UDim2.fromScale(math.clamp(boost.boostCharge or 0, 0, 1), 1)
		local remain = (boost.boostActiveEndsAt or 0) - os.time()
		if (boost.boostMult or 1) > 1 and remain > 0 then
			boostBtn.Text = FrontlineBoost.UI_STRINGS.active
		elseif (boost.boostCharge or 0) >= 1 then
			boostBtn.Text = FrontlineBoost.UI_STRINGS.ready
		else
			boostBtn.Text = FrontlineBoost.UI_STRINGS.button
		end
	else
		boostBtn.Visible = false
		boostNote.Visible = false
	end

	-- BR-01/02: Boss warn banner (combat only; cleared when match.bossWarn nil)
	local warn = if match ~= nil then match.bossWarn else nil
	if combat and warn ~= nil then
		BossReadable.applyWarnBanner(bossWarnBanner, warn)
	else
		bossWarnBanner.Visible = false
	end

	-- BR-04/05: skill name banner during telegraph (below warn banner, non-blocking)
	local tele = if match ~= nil then match.bossTelegraph else nil
	if combat and tele ~= nil then
		BossReadable.applyTelegraphBanner(bossTelegraphBanner, tele)
	else
		bossTelegraphBanner.Visible = false
	end

	-- BR-09/10: draw shell (state machine on server; grant alone also shows it)
	local drawPub = if match ~= nil then match.drawShell else nil
	if drawPub == nil and match ~= nil and match.bossSkillGrant ~= nil then
		drawPub = BossReadable.buildDrawPublic(
			{ { displayName = table.concat(match.bossSkillGrant.names or {}, "、") } },
			match.drawUiState or "Showing"
		)
		if drawPub.drawUiState == "Hidden" then
			drawPub = nil
		end
	end
	-- BR-11: no match / Hidden / non-combat => shell forced off even if stale grant lingers
	if match == nil or match.drawUiState == "Hidden" or not combat then
		drawPub = nil
	end
	local seq = if drawPub ~= nil and drawPub.drawSeq ~= nil then drawPub.drawSeq else lastDrawSeq
	if seq ~= lastDrawSeq then
		lastDrawSeq = seq
		localDismissedSeq = nil -- new draw may open again
	end
	if combat and drawPub ~= nil and localDismissedSeq ~= lastDrawSeq then
		-- applyDrawShell fills SkillPanel/LootGrid through the plain-table view
		BossReadable.applyDrawShell(drawShellView, drawBody, drawPub)
		drawShell.Visible = drawShellView.Visible
	else
		BossReadable.applyDrawShell(drawShell, drawBody, nil)
		drawShell.Visible = false
	end

	local selected = nil
	if selectedPet ~= nil then
		for _, pet in state.pets do
			if pet.instanceId == selectedPet then
				selected = pet
			end
		end
	end
	local control =
		LevelPresentation.upgradeControl(selected, state.coins, LevelPresentation.sameKindCount(state.pets, selected))
	levelAction = control.action
	levelButton.Text = control.text
	if control.action == "level" and selected ~= nil and type(selected.nextLevelCost) == "number" then
		levelButton.Text = string.format("升级 %d", selected.nextLevelCost)
	end
	levelButton.Active = control.enabled
	levelButton.AutoButtonColor = control.enabled
	levelButton.BackgroundColor3 = if control.enabled then CREAM else MUTED
	clearHost(petPreview)
	if selected ~= nil then
		local template = PetsCfg.byId[selected.petId]
		local chip = Instance.new("Frame")
		chip.LayoutOrder = 1
		chip.Size = UDim2.new(1, 0, 0, 28)
		chip.BackgroundColor3 = elementTint(selected.element)
		chip.Parent = petPreview
		corner(chip, 6)
		local chipText = Instance.new("TextLabel")
		chipText.BackgroundTransparency = 1
		chipText.Size = UDim2.fromScale(1, 1)
		chipText.Font = Enum.Font.GothamBold
		chipText.TextSize = 16
		chipText.TextColor3 = INK
		chipText.Text = selected.displayName
		chipText.Parent = chip
		local rarityId = if template then template.rarity else (selected.rarity or "")
		local skill = if template then template.skill_placeholder else ""
		local fielded = type(state.squad) == "table" and state.squad[selected.instanceId] == true
		eggLine(
			petPreview,
			string.format(
				"%s · %s · %s · %s",
				RARITY_ZH[rarityId] or rarityId,
				selected.elementName or "",
				LevelPresentation.levelText(selected.level, selected.maxLevel),
				if fielded then "上场中" else "未上场"
			),
			2,
			CREAM,
			36
		)
		if type(skill) == "string" and skill ~= "" then
			eggLine(petPreview, skill, 3, MUTED, 22)
		end
		if type(selected.nextLevelCost) == "number" then
			levelCostLabel.Text = string.format("当前升级费用 %d 金币", selected.nextLevelCost)
		else
			levelCostLabel.Text = "已满级"
		end
	else
		eggLine(petPreview, "点一只宠物，看颜色、名字和费用", 1, MUTED, 36)
		levelCostLabel.Text = ""
	end

	local quote = state.baseUpgradeQuote
	if quote ~= nil and quote.lockedReason ~= nil then
		baseButton.Text = "基地已满级"
	elseif quote ~= nil then
		baseButton.Text = string.format(
			"升级基地 Lv%d（%d 金币%s）",
			quote.targetLevel,
			quote.payPrice,
			if quote.usingDiscount then "，首次优惠" else ""
		)
	end

	local selectedText = if selected ~= nil
		then "选中：" .. selected.displayName
		else "未选宠物（在「宠物」里点选）"
	if fusePetSeen ~= selectedPet then
		fusePetSeen = selectedPet
		resetFuseFlow() -- new pet = new flow; an open confirm card never carries over
	end
	local fuseView = TraitFuse.view(state, selectedPet, fuseMaterial, fuseConfirming)
	if fuseMaterial ~= nil and fuseView.compare == nil then
		resetFuseFlow() -- pick no longer valid (pet/material changed): close any confirm card
		fuseView = TraitFuse.view(state, selectedPet, nil, false)
	end
	fuseConfirming = fuseView.confirmOpen
	traitSelected.Text = fuseView.petText
	clear(traitOptions)
	for index, option in fuseView.options do
		rowButton(traitOptions, option.text, option.selected, index, function()
			if option.enabled then
				fuseMaterial = option.materialId
				fuseConfirming = false
				render()
			end
		end)
	end
	traitCompare.Text = fuseView.compare or ""
	traitBlocked.Text = fuseView.blocked or ""
	traitOpenButton.Visible = fuseView.canOpenConfirm and not fuseView.confirmOpen
	traitConfirmCard.Visible = fuseView.confirmOpen
	traitBranch.Text = if fuseView.branchText ~= nil then fuseView.branchText .. " · " .. fuseView.costText else ""
	traitPay.Text = fuseView.payText or ""
	traitWarn.Text = fuseView.warning or ""
	traitWarn.Visible = fuseView.warning ~= nil
	clearHost(combineSlots)
	local previewText = "任意等级可合 · 产出等级=材料最高"
	local materialPets = {}
	if selected ~= nil then
		local ids = combineIds(selected)
		local top = 0
		local topName = selected.displayName
		for _, pet in state.pets do
			if table.find(ids, pet.instanceId) then
				table.insert(materialPets, pet)
				if pet.level >= top then
					top = pet.level
					topName = pet.displayName
				end
			end
		end
		if #materialPets >= 4 then
			previewText = string.format("金 · %s  Lv %d\n任意等级可合 · 产出等级=材料最高", topName, top)
		end
	end
	for slot = 1, 4 do
		local pet = materialPets[slot]
		local chip = Instance.new("TextButton")
		chip.LayoutOrder = slot
		chip.Size = UDim2.new(1, 0, 0, 32)
		chip.AutoButtonColor = pet ~= nil
		chip.Font = Enum.Font.GothamBold
		chip.TextSize = 13
		chip.TextXAlignment = Enum.TextXAlignment.Left
		chip.TextColor3 = if pet ~= nil then INK else MUTED
		chip.BackgroundColor3 = if pet ~= nil then elementTint(pet.element) else Color3.fromRGB(36, 42, 52)
		chip.Text = if pet ~= nil
			then string.format("  %s  Lv %d", pet.displayName, pet.level)
			else "  空"
		chip.Parent = combineSlots
		corner(chip, 6)
		if pet ~= nil then
			chip.MouseButton1Click:Connect(function()
				selectedPet = pet.instanceId
				render()
			end)
		end
	end
	combinePreview.Text = previewText
	moreSelected.Text = selectedText

	for _, child in squadRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local fieldedPets = {}
	for _, pet in state.pets do
		if type(state.squad) == "table" and state.squad[pet.instanceId] == true then
			table.insert(fieldedPets, pet)
			if #fieldedPets >= 6 then
				break
			end
		end
	end
	squadTitle.Text = string.format("出战槽 %d/6", #fieldedPets)
	for slot = 1, 6 do
		local pet = fieldedPets[slot]
		local chip = Instance.new("TextButton")
		chip.LayoutOrder = slot
		chip.Size = UDim2.new(1 / 6, -4, 1, 0)
		chip.AutoButtonColor = pet ~= nil
		chip.Font = Enum.Font.GothamBold
		chip.TextSize = 11
		chip.TextWrapped = true
		chip.TextColor3 = if pet ~= nil then INK else MUTED
		chip.BackgroundColor3 = if pet ~= nil then elementTint(pet.element) else Color3.fromRGB(36, 42, 52)
		chip.Text = if pet ~= nil then pet.displayName else "空位"
		chip.Parent = squadRow
		corner(chip, 6)
		if pet ~= nil then
			chip.MouseButton1Click:Connect(function()
				selectedPet = pet.instanceId
				render()
			end)
		end
	end

	clear(petsFrame)
	local petTitle = Instance.new("TextLabel")
	petTitle.LayoutOrder = 1
	petTitle.BackgroundTransparency = 1
	petTitle.Size = UDim2.new(1, 0, 0, 20)
	petTitle.Font = Enum.Font.GothamBold
	petTitle.TextSize = 14
	petTitle.TextXAlignment = Enum.TextXAlignment.Left
	petTitle.TextColor3 = GOLD
	petTitle.Text = "收藏"
	petTitle.Parent = petsFrame
	local function formationLine(text: string, lineOrder: number)
		local line = Instance.new("TextLabel")
		line.LayoutOrder = lineOrder
		line.BackgroundTransparency = 1
		line.Size = UDim2.new(1, 0, 0, 36)
		line.Font = Enum.Font.GothamBold
		line.TextSize = 14
		line.TextWrapped = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextYAlignment = Enum.TextYAlignment.Top
		line.TextColor3 = GOLD
		line.Text = text
		line.Parent = petsFrame
	end
	if type(state.fieldAlert) == "string" and state.fieldAlert ~= "" then
		formationLine(state.fieldAlert, 2)
	end
	if type(state.squadNotice) == "string" and state.squadNotice ~= "" and state.squadNotice ~= state.fieldAlert then
		formationLine(state.squadNotice, 3)
	end
	local fighting = match ~= nil and match.active == true
	for index, pet in state.pets do
		local fusion = if pet.fusionName then "  融合" .. pet.fusionName else ""
		local fielded = type(state.squad) == "table" and state.squad[pet.instanceId] == true
		local onField = if fielded then "  上场中" else ""
		local text = string.format(
			"%s  %s·%s  %s%s%s",
			pet.displayName,
			pet.qualityName,
			pet.elementName,
			LevelPresentation.levelText(pet.level, pet.maxLevel),
			fusion,
			onField
		)
		rowButton(petsFrame, text, pet.instanceId == selectedPet, index * 2 + 10, function()
			selectedPet = pet.instanceId
			render()
		end)
		if not fielded and not fighting then
			rowButton(petsFrame, "上阵", false, index * 2 + 11, function()
				fire("FieldPet", { instanceId = pet.instanceId })
			end)
		end
	end

	clear(craftHost)
	for _, option in state.craft do
		local afford = if option.affordable then "" else "（胚料不够）"
		button(
			craftHost,
			option.displayName .. "  " .. option.cost .. afford .. "  " .. (option.desc or ""),
			10,
			if option.affordable then MINT else MUTED,
			function()
				fire("CraftGem", { gemId = option.gemId })
			end
		)
	end

	local gemTitle = Instance.new("TextLabel")
	gemTitle.LayoutOrder = 20
	gemTitle.BackgroundTransparency = 1
	gemTitle.Size = UDim2.new(1, 0, 0, 20)
	gemTitle.Font = Enum.Font.GothamBold
	gemTitle.TextSize = 14
	gemTitle.TextXAlignment = Enum.TextXAlignment.Left
	gemTitle.TextColor3 = GOLD
	gemTitle.Text = "背包宝石 / 素材"
	gemTitle.Parent = craftHost
	for index, gem in state.gems do
		rowButton(
			craftHost,
			gem.displayName .. "  [" .. gem.slot .. "]  " .. (gem.desc or ""),
			gem.instanceId == selectedGem,
			30 + index,
			function()
				selectedGem = gem.instanceId
				render()
			end
		)
	end
	for index, stack in state.materials do
		local tag = if stack.tag then "  " .. stack.tag else ""
		local labelText = Instance.new("TextLabel")
		labelText.LayoutOrder = 60 + index
		labelText.BackgroundTransparency = 1
		labelText.Size = UDim2.new(1, 0, 0, 18)
		labelText.Font = Enum.Font.Gotham
		labelText.TextSize = 13
		labelText.TextXAlignment = Enum.TextXAlignment.Left
		labelText.TextColor3 = MUTED
		labelText.Text = string.format("%s ×%d%s", stack.displayName, stack.count, tag)
		labelText.Parent = craftHost
	end

	local lines = {}
	for _, line in state.log do
		table.insert(lines, line)
	end
	logLabel.Text = table.concat(lines, "\n")

	clear(modalList)
	local offer = match and match.rogueOffer
	-- UX-01: visibility and the countdown come from the server offer deadline
	-- (RogueOffer.reduce); a stale/late offer never revives an earlier clock.
	applyRogueClock()
	if rogueSlot.visible == true and offer and offer.cards then
		local pickOfferId = offer.offerId
		for _, card in offer.cards do
			local cardBtn = button(modalList, card.displayName .. "  " .. card.detail, 1, GOLD, function()
				fire("PickRogueCard", { cardId = card.id, offerId = pickOfferId })
			end)
			cardBtn.Size = UDim2.new(1 / 3, -6, 1, 0)
			cardBtn.TextWrapped = true
			cardBtn.TextSize = 13
		end
		startRogueClock()
	end
	syncUi()
	renderIncubator()
	applyCamera()
end

local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(0.5, 0.5)
toast.Position = UDim2.fromScale(0.5, 0.32)
toast.Size = UDim2.fromOffset(280, 0)
toast.AutomaticSize = Enum.AutomaticSize.Y
toast.BackgroundColor3 = INK
toast.BackgroundTransparency = 0.1
toast.TextColor3 = GOLD
toast.Font = Enum.Font.GothamBold
toast.TextSize = 24
toast.TextWrapped = true
toast.Visible = false
toast.ZIndex = 20
toast.Parent = gui
corner(toast, 12)
pad(toast, 10)
local toastToken = 0

-- E-GACHA-SHOW-03 / GS2-12: skip button under the toast. Presentation only: no HatchEgg fire, and it
-- never touches the egg drawer, so the odds table + 说明 button stay put.
local skipHatchButton = Instance.new("TextButton")
skipHatchButton.AnchorPoint = Vector2.new(0.5, 0)
skipHatchButton.Position = UDim2.fromScale(0.5, 0.4)
skipHatchButton.Size = UDim2.fromOffset(120, 36)
skipHatchButton.BackgroundColor3 = CREAM
skipHatchButton.Font = Enum.Font.GothamBold
skipHatchButton.TextSize = 15
skipHatchButton.TextColor3 = INK
skipHatchButton.Text = "跳过动画"
skipHatchButton.Visible = false
skipHatchButton.ZIndex = 21
skipHatchButton.Parent = gui
corner(skipHatchButton, 8)
skipHatchButton.MouseButton1Click:Connect(function()
	if HatchVfx.skip() then
		busyToken += 1 -- cancel the EG-08 timeout of this hatch
		toastToken += 1 -- cancel the toast/busy window timer so it cannot end a later hatch
		toast.Visible = false
		skipHatchButton.Visible = false
	end
end)

resetHatchUi = function()
	toast.Visible = false
	skipHatchButton.Visible = false
	toastToken += 1
	busyToken += 1
	HatchVfx.clear()
end

local function showHatchToast(line: string)
	toastToken += 1
	local token = toastToken
	toast.Text = line
	HatchVfx.emit("hatch_toast", { tierText = HatchVfx.parseLogLine(line), line = line })
	toast.Visible = true
	skipHatchButton.Visible = true
	toast.Size = UDim2.fromOffset(240, 0)
	TweenService:Create(
		toast,
		TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(300, 0) }
	):Play()
	task.delay(HatchVfx.TOAST_SECONDS, function()
		if toastToken == token then
			toast.Visible = false
			skipHatchButton.Visible = false
			-- GS2-12 recut: busy ends with the toast/skip window, same clock and token.
			if HatchVfx.busy and not HatchVfx.pending then
				HatchVfx.endBusy()
			end
		end
	end)
end

remotes:WaitForChild("StatePush").OnClientEvent:Connect(function(payload)
	local view
	if payload.full == true then
		-- E-HATCH-LATE-01: a stale full must not rewind a newer view or re-present.
		if
			stateRev ~= nil
			and type(payload.rev) == "number"
			and type(stateRev) == "number"
			and payload.rev < stateRev
		then
			return
		end
		view = payload.view
		stateRev = payload.rev
	elseif payload.full == false then
		if state == nil or stateRev == nil or payload.rev ~= stateRev + 1 then
			stateRev = nil
			remotes:WaitForChild("RequestState"):FireServer()
			return
		end
		view = StateDiff.apply(state, payload.patch)
		stateRev = payload.rev
	else
		view = payload -- legacy bare view
	end
	local receipts = if type(view) == "table" then view.hatchReceipts else nil
	local useReceipts = type(receipts) == "table"
	local prevLog = if state ~= nil then state.log else nil
	local fresh = if (not useReceipts) and prevLog ~= nil then HatchVfx.newHatchLine(prevLog, view.log) else nil
	local failLine = if (not useReceipts) and prevLog ~= nil then HatchVfx.newFailLine(prevLog, view.log) else nil
	-- UX-02: light-tip observation runs on every adopted view. Guarded so the
	-- extracted-StatePush test fixtures (no tip session) keep working.
	local prevView = state
	local function observeTips(consumed: any)
		if type(observeLobbyTips) == "function" then
			observeLobbyTips(prevView, view, if prevView ~= nil then consumed else nil)
		end
	end
	state = view
	if useReceipts then
		-- QPP-02: consume every new seq, not only the last log line.
		-- QPP-03: seq is result order, not request identity. A receipt is
		-- claimed only when requestId matches a client cycle. Unmatched
		-- history (including first-full baselines) advances lastHatchSeq
		-- and must not FIFO-claim a leftover abandoned cycle. The first
		-- snapshot may also contain an in-flight result and must present it.
		local incoming = {}
		for _, receipt in receipts do
			if type(receipt) == "table" and type(receipt.seq) == "number" and receipt.seq > lastHatchSeq then
				table.insert(incoming, receipt)
			end
		end
		table.sort(incoming, function(a, b)
			return a.seq < b.seq
		end)
		hatchReceiptsAdopted = true
		local consumedSuccess = {}
		for _, receipt in incoming do
			lastHatchSeq = receipt.seq
			local requestId = receipt.requestId
			local claim = "none"
			if type(requestId) == "string" and requestId ~= "" then
				claim = HatchVfx.claimResult(requestId)
			end
			local line = receipt.line
			local isFail = receipt.kind == "fail" or HatchVfx.isFailLine(line)
			if isFail then
				if claim == "present" then
					HatchVfx.noteBlocked(line)
					HatchVfx.resolveFail()
					busyToken += 1
					HatchVfx.endBusy()
					clientHint = line
				end
			elseif claim == "present" then
				HatchVfx.openLid(nil, nil)
				HatchVfx.reveal(nil, nil)
				busyToken += 1
				showHatchToast(line)
				HatchVfx.finishCycle()
			end
			if not isFail then
				table.insert(consumedSuccess, { seq = receipt.seq, requestId = requestId })
			end
		end
		observeTips(consumedSuccess)
		render()
		return
	end
	if failLine ~= nil then
		-- EG-06/07/08: readable tip, no lid/reveal/toast, release the lock right away.
		-- E-HATCH-LATE-01: only the still-pending cycle may be released; an abandoned
		-- cycle's late fail is absorbed so a newer request keeps its busy window.
		if HatchVfx.claimResult() == "present" then
			HatchVfx.noteBlocked(failLine)
			HatchVfx.resolveFail()
			busyToken += 1
			HatchVfx.endBusy()
			clientHint = failLine
		end
	end
	-- The tip describes the authoritative state change, so it does not depend on
	-- whether the toast cycle was still pending (abandoned late success included).
	observeTips(if fresh ~= nil then true else nil)
	render()
	if failLine ~= nil then
		return
	end
	if fresh ~= nil then
		-- E-HATCH-LATE-01: present only if this success belongs to a still-pending
		-- cycle. Abandoned (close / timeout) late success keeps authoritative state
		-- already applied above, and must not show a dead skip or end a newer cycle.
		if HatchVfx.claimResult() == "present" then
			HatchVfx.openLid(nil, nil)
			HatchVfx.reveal(nil, nil)
			busyToken += 1 -- reply arrived: cancel the EG-08 timeout
			showHatchToast(fresh)
			HatchVfx.finishCycle() -- EG-05: reclaim fx; busy held until toast window ends or a valid skip
		end
	end
end)

remotes:WaitForChild("RequestState"):FireServer()
