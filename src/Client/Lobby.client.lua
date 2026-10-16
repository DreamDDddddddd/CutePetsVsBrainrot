--!strict
-- Placeholder lobby HUD. Colored frames only — no paid asset ids.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local INK = Color3.fromRGB(28, 36, 48)
local PANEL = Color3.fromRGB(36, 48, 68)
local GOLD = Color3.fromRGB(232, 176, 74)
local CREAM = Color3.fromRGB(244, 239, 230)
local MINT = Color3.fromRGB(120, 196, 150)
local MUTED = Color3.fromRGB(168, 176, 188)

local selectedPet: string? = nil
local selectedGem: string? = nil
local state: any = nil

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
gui.IgnoreGuiInset = true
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
top.Size = UDim2.new(1, 0, 0, 52)
top.Parent = root
local topText = Instance.new("TextLabel")
topText.BackgroundTransparency = 1
topText.Size = UDim2.new(1, -16, 1, 0)
topText.Position = UDim2.fromOffset(12, 0)
topText.Font = Enum.Font.GothamBold
topText.TextSize = 18
topText.TextXAlignment = Enum.TextXAlignment.Left
topText.TextColor3 = CREAM
topText.Text = "Cute Pets vs Brainrot"
topText.Parent = top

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

local petsFrame = Instance.new("ScrollingFrame")
petsFrame.BackgroundColor3 = PANEL
petsFrame.BackgroundTransparency = 0.08
petsFrame.Position = UDim2.fromOffset(12, 104)
petsFrame.Size = UDim2.new(0.46, -16, 1, -188)
petsFrame.ScrollBarThickness = 6
petsFrame.CanvasSize = UDim2.fromOffset(0, 0)
petsFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
petsFrame.Parent = root
corner(petsFrame, 10)
pad(petsFrame, 8)
local petLayout = Instance.new("UIListLayout")
petLayout.Padding = UDim.new(0, 6)
petLayout.SortOrder = Enum.SortOrder.LayoutOrder
petLayout.Parent = petsFrame

local side = Instance.new("ScrollingFrame")
side.BackgroundColor3 = PANEL
side.BackgroundTransparency = 0.08
side.Position = UDim2.new(0.46, 4, 0, 104)
side.Size = UDim2.new(0.54, -16, 1, -188)
side.ScrollBarThickness = 6
side.CanvasSize = UDim2.fromOffset(0, 0)
side.AutomaticCanvasSize = Enum.AutomaticSize.Y
side.Parent = root
corner(side, 10)
pad(side, 8)
local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, 6)
sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
sideLayout.Parent = side

local logLabel = Instance.new("TextLabel")
logLabel.BackgroundColor3 = INK
logLabel.BackgroundTransparency = 0.08
logLabel.Position = UDim2.new(0, 12, 1, -76)
logLabel.Size = UDim2.new(1, -24, 0, 64)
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
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.45)
modal.Size = UDim2.fromOffset(420, 220)
modal.Visible = false
modal.Parent = root
corner(modal, 12)
local modalTitle = Instance.new("TextLabel")
modalTitle.BackgroundTransparency = 1
modalTitle.Size = UDim2.new(1, 0, 0, 36)
modalTitle.Font = Enum.Font.GothamBold
modalTitle.TextSize = 18
modalTitle.TextColor3 = GOLD
modalTitle.Text = "本局三选一"
modalTitle.Parent = modal
local modalList = Instance.new("Frame")
modalList.BackgroundTransparency = 1
modalList.Position = UDim2.fromOffset(12, 42)
modalList.Size = UDim2.new(1, -24, 1, -54)
modalList.Parent = modal
local modalLayout = Instance.new("UIListLayout")
modalLayout.Padding = UDim.new(0, 8)
modalLayout.Parent = modalList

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

local function fire(remoteName: string, payload: any)
	local remote = remotes:FindFirstChild(remoteName)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(payload)
	end
end

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

button(side, "开始防守", nextOrder(), GOLD, function()
	fire("StartMatch", {})
end)
button(side, "抽日常蛋（10 蛋币）", nextOrder(), MINT, function()
	fire("HatchEgg", "starter")
end)
button(side, "升级选中的宠物", nextOrder(), CREAM, function()
	local id = selectedId()
	if id then
		fire("LevelPet", { instanceId = id })
	end
end)
button(side, "四只满级合成金", nextOrder(), CREAM, function()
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
	local ids = {}
	for _, pet in state.pets do
		local band = if selected.quality == "Gold" then pet.quality == "Gold" else (pet.quality == "Normal" or pet.quality == "Shiny")
		if pet.petId == selected.petId and pet.element == selected.element and pet.level >= pet.maxLevel and band then
			table.insert(ids, pet.instanceId)
			if #ids >= 4 then
				break
			end
		end
	end
	fire("CombinePets", { ids = ids })
end)
button(side, "用素材融合", nextOrder(), CREAM, function()
	local id = selectedId()
	if id then
		fire("FusePet", { instanceId = id })
	end
end)
button(side, "拆掉融合", nextOrder(), CREAM, function()
	local id = selectedId()
	if id then
		fire("UnfusePet", { instanceId = id })
	end
end)
button(side, "镶上选中的宝石", nextOrder(), MINT, function()
	if selectedPet and selectedGem then
		fire("SocketGem", { instanceId = selectedPet, gemInstanceId = selectedGem })
	end
end)
button(side, "卸下选中的宝石", nextOrder(), CREAM, function()
	if selectedPet and selectedGem then
		fire("UnsocketGem", { instanceId = selectedPet, gemInstanceId = selectedGem })
	end
end)

local craftHeader = Instance.new("TextLabel")
craftHeader.LayoutOrder = nextOrder()
craftHeader.BackgroundTransparency = 1
craftHeader.Size = UDim2.new(1, 0, 0, 22)
craftHeader.Font = Enum.Font.GothamBold
craftHeader.TextSize = 14
craftHeader.TextXAlignment = Enum.TextXAlignment.Left
craftHeader.TextColor3 = GOLD
craftHeader.Text = "宝石合成"
craftHeader.Parent = side

local craftHost = Instance.new("Frame")
craftHost.LayoutOrder = nextOrder()
craftHost.BackgroundTransparency = 1
craftHost.Size = UDim2.new(1, 0, 0, 0)
craftHost.AutomaticSize = Enum.AutomaticSize.Y
craftHost.Parent = side
local craftLayout = Instance.new("UIListLayout")
craftLayout.Padding = UDim.new(0, 6)
craftLayout.Parent = craftHost

local studioHost = Instance.new("Frame")
studioHost.LayoutOrder = nextOrder()
studioHost.BackgroundTransparency = 1
studioHost.Size = UDim2.new(1, 0, 0, 0)
studioHost.AutomaticSize = Enum.AutomaticSize.Y
studioHost.Visible = false
studioHost.Parent = side
local studioLayout = Instance.new("UIListLayout")
studioLayout.Padding = UDim.new(0, 6)
studioLayout.Parent = studioHost
button(studioHost, "工作室：领取 VIP", 1, GOLD, function()
	fire("DevGrantVip", {})
end)
button(studioHost, "工作室：发 4 只满级火花狐", 2, GOLD, function()
	fire("DevGrantPractice", {})
end)

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function rowButton(parent: Instance, text: string, selected: boolean, order: number, callback: () -> ())
	local widget = Instance.new("TextButton")
	widget.LayoutOrder = order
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
	local keep = match and match.focus and (match.active == true or match.status == "victory" or match.status == "defeat" or match.status == "rogue")
	if keep then
		local focus = match.focus
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(
			Vector3.new(focus[1], focus[2] + 52, focus[3] + 38),
			Vector3.new(focus[1], focus[2] + 2, focus[3])
		)
	elseif camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function render()
	if state == nil then
		return
	end
	local vip = if state.vip then "  ·  VIP" else ""
	topText.Text = string.format("Cute Pets vs Brainrot    金币 %d    蛋币 %d    保底 %d/%d%s", state.coins, state.eggTokens, state.pity.pulls, state.pity.ceiling, vip)
	hint.Text = state.hint or ""
	studioHost.Visible = state.studio == true

	local match = state.match
	if match and (match.active or match.status == "victory" or match.status == "defeat") then
		hpBack.Visible = true
		local ratio = 0
		if match.baseMax and match.baseMax > 0 then
			ratio = math.clamp(match.baseHp / match.baseMax, 0, 1)
		end
		hpFill.Size = UDim2.fromScale(ratio, 1)
		hpLabel.Text = string.format("第 %s 波   基地 %s", tostring(match.wave), tostring(match.baseHp))
	else
		hpBack.Visible = false
	end

	clear(petsFrame)
	local petTitle = Instance.new("TextLabel")
	petTitle.BackgroundTransparency = 1
	petTitle.Size = UDim2.new(1, 0, 0, 20)
	petTitle.Font = Enum.Font.GothamBold
	petTitle.TextSize = 14
	petTitle.TextXAlignment = Enum.TextXAlignment.Left
	petTitle.TextColor3 = GOLD
	petTitle.Text = "宠物（点选取）"
	petTitle.Parent = petsFrame
	for index, pet in state.pets do
		local fusion = if pet.fusionName then "  融合" .. pet.fusionName else ""
		local text = string.format("%s  %s·%s  Lv%d/%d%s", pet.displayName, pet.qualityName, pet.elementName, pet.level, pet.maxLevel, fusion)
		rowButton(petsFrame, text, pet.instanceId == selectedPet, index, function()
			selectedPet = pet.instanceId
			render()
		end)
	end

	clear(craftHost)
	for _, option in state.craft do
		local afford = if option.affordable then "" else "（胚料不够）"
		button(craftHost, option.displayName .. "  " .. option.cost .. afford, 10, if option.affordable then MINT else MUTED, function()
			fire("CraftGem", { gemId = option.gemId })
		end)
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
		rowButton(craftHost, gem.displayName .. "  [" .. gem.slot .. "]", gem.instanceId == selectedGem, 30 + index, function()
			selectedGem = gem.instanceId
			render()
		end)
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
	modal.Visible = offer ~= nil and offer.cards ~= nil
	if offer and offer.cards then
		for _, card in offer.cards do
			button(modalList, card.displayName .. "  " .. card.detail, 1, GOLD, function()
				fire("PickRogueCard", { cardId = card.id })
			end)
		end
	end
	applyCamera()
end

remotes:WaitForChild("StatePush").OnClientEvent:Connect(function(view)
	state = view
	render()
end)

remotes:WaitForChild("RequestState"):FireServer()
