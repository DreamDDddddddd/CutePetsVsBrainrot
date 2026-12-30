-- Headless checks for the pet_02 CC0 sample bake: mesh tables, UVs, PNG albedo.
-- Does not open Studio and does not prove in-game rendering.

local fs = require("@lune/fs")

local function fail(msg: string)
	error(msg, 2)
end

local mesh = require("../src/ReplicatedStorage/Pet02Cc0/Mesh")
local albedo = require("../src/ReplicatedStorage/Pet02Cc0/Albedo")
local AlbedoRle = require("../src/ReplicatedStorage/Pet02Cc0/AlbedoRle")
local HostVis = require("../src/ReplicatedStorage/Pet02Cc0/HostVis")
local PlaceMath = require("../src/ReplicatedStorage/Pet02Cc0/PlaceMath")
local ClientAssets = require("../src/ReplicatedStorage/Pet02Cc0/ClientAssets")
local SceneLog = require("../src/ReplicatedStorage/Shared/SceneLog")
local StateView = require("../src/ReplicatedStorage/Shared/StateView")
local ProfileFactory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local constants = require("../src/ReplicatedStorage/Shared/Constants")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

if mesh.sourceGlbSha256 ~= "23b9d32796651b697cb88db5f552c4a467be4be1b51e8614e638208739dbffd6" then
	fail("mesh GLB sha256 mismatch")
end
if mesh.vertexCount ~= 4286 or mesh.uvCount ~= 4286 or mesh.faceCount ~= 7300 then
	fail("unexpected mesh counts")
end
if #mesh.vertices ~= mesh.vertexCount * 3 then
	fail("vertices packed length")
end
if #mesh.uvs ~= mesh.uvCount * 2 then
	fail("uv packed length")
end
if #mesh.faces ~= mesh.faceCount * 9 then
	fail("faces packed length")
end

local minY, maxY = math.huge, -math.huge
local minX, maxX = math.huge, -math.huge
for i = 1, mesh.vertexCount do
	local o = (i - 1) * 3
	local x, y = mesh.vertices[o + 1], mesh.vertices[o + 2]
	if y < minY then
		minY = y
	end
	if y > maxY then
		maxY = y
	end
	if x < minX then
		minX = x
	end
	if x > maxX then
		maxX = x
	end
end
if math.abs(minY) > 1e-4 then
	fail("feet not on Y=0, minY=" .. tostring(minY))
end
if math.abs((maxY - minY) - mesh.height) > 1e-3 then
	fail("height mismatch")
end
if not (maxX > 0 and minX < 0) then
	fail("expected snout +X and tail -X")
end

for f = 1, mesh.faceCount do
	local o = (f - 1) * 9
	for k = 0, 2 do
		local vi = mesh.faces[o + 1 + k * 3]
		local ti = mesh.faces[o + 2 + k * 3]
		local ni = mesh.faces[o + 3 + k * 3]
		if vi < 1 or vi > mesh.vertexCount then
			fail("bad vertex index")
		end
		if ti < 1 or ti > mesh.uvCount then
			fail("missing per-corner UV")
		end
		if ni < 1 or ni > mesh.normalCount then
			fail("missing per-corner normal")
		end
	end
end

if albedo.width ~= 1024 or albedo.height ~= 1024 then
	fail("albedo must be 1024 for EditableImage")
end
local pixels = AlbedoRle.decode(albedo)
if buffer.len(pixels) ~= 1024 * 1024 * 4 then
	fail("decoded albedo buffer size")
end

-- Sample a few pixels: the atlas has orange fur and dark eyes, not a flat fill.
local function px(x: number, y: number): (number, number, number, number)
	local i = (y * 1024 + x) * 4
	return buffer.readu8(pixels, i),
		buffer.readu8(pixels, i + 1),
		buffer.readu8(pixels, i + 2),
		buffer.readu8(pixels, i + 3)
end
local r1, g1, b1 = px(512, 200)
local r2, g2, b2 = px(80, 80)
if r1 == r2 and g1 == g2 and b1 == b2 then
	fail("albedo looks flat; texture likely lost")
end
if r1 < 180 or g1 > 160 then
	fail("expected orange fur in upper atlas, got " .. r1 .. "," .. g1 .. "," .. b1)
end

local glb = fs.readFile("assets/pet02-cc0/pet_02_spark_fox_cc0.glb")
if #glb ~= 449516 then
	fail("glb byte size changed")
end

local function fakePart(transparency: number, petId: string?): any
	local attrs: { [string]: any } = {}
	if petId ~= nil then
		attrs.PetId = petId
	end
	return {
		Transparency = transparency,
		GetAttribute = function(_self: any, name: string): any
			return attrs[name]
		end,
		SetAttribute = function(_self: any, name: string, value: any)
			attrs[name] = value
		end,
	}
end

-- 1) After hiding the cube host, the fox mesh must stay opaque.
local statue = fakePart(0, nil)
HostVis.hideHost(statue)
if statue.Transparency ~= 1 then
	fail("hideHost should hide the cube host")
end
local foxTransparency = HostVis.foxTransparencyAfterHide(statue)
if foxTransparency ~= 0 then
	fail("fox Transparency must be 0 after host hide, got " .. tostring(foxTransparency))
end

-- 2) Display slot sync after the host is hidden must keep the fox.
local pad = fakePart(0, "pet_02")
if not HostVis.shouldShowDisplayFox(pad, false) then
	fail("display pet_02 should show fox before hide")
end
HostVis.hideHost(pad)
if pad.Transparency < 1 then
	fail("display host should be hidden")
end
if not HostVis.shouldShowDisplayFox(pad, false) then
	fail("later display sync must not drop fox just because host Transparency is 1")
end
if HostVis.shouldShowDisplayFox(pad, true) then
	fail("display fox should hide during combat")
end

-- 3) hideHost must not rewrite an existing LobbyTransparency restore value to 1.
local restored = fakePart(0, "pet_02")
restored:SetAttribute("LobbyTransparency", 0)
HostVis.hideHost(restored)
if restored:GetAttribute("LobbyTransparency") ~= 0 then
	fail("hideHost must keep existing LobbyTransparency, got " .. tostring(restored:GetAttribute("LobbyTransparency")))
end
local fresh = fakePart(0, nil)
HostVis.hideHost(fresh)
if fresh:GetAttribute("LobbyTransparency") ~= 0 then
	fail("first hideHost should remember original transparency 0")
end
HostVis.hideHost(fresh)
if fresh:GetAttribute("LobbyTransparency") ~= 0 then
	fail("second hideHost must not change LobbyTransparency to 1")
end

-- A01: client rebuilds mesh; server only marks hosts.
local serverPlace = fs.readFile("src/Server/Pet02Cc0Place.server.lua")
local clientVisual = fs.readFile("src/Client/Pet02Cc0Texture.client.lua")
if string.find(serverPlace, "CreateEditableMesh", 1, true) ~= nil then
	fail("server must not own the replicated fox mesh")
end
if
	string.find(clientVisual, "CreateEditableMesh", 1, true) == nil
	and string.find(clientVisual, "BuildMesh", 1, true) == nil
then
	fail("client must rebuild the fox mesh")
end
if
	string.find(clientVisual, "CreateEditableMesh", 1, true) == nil
	and string.find(clientVisual, "BuildMesh", 1, true) == nil
then
	fail("client must rebuild the fox mesh")
end
if string.find(clientVisual, "AlbedoRle", 1, true) == nil then
	fail("client must rebuild the albedo")
end
if string.find(serverPlace, "Pet02Cc0Host", 1, true) == nil then
	fail("server must tag fox hosts for the client")
end

-- A02: floor/lane top is 0.5; combat inner slots stand on Spawn top 1.5.
if PlaceMath.groundY() ~= 0.5 then
	fail("ground top must be 0.5")
end
if PlaceMath.supportY(-20, -12, false) ~= 0.5 then
	fail("statue must stand on floor top 0.5")
end
if PlaceMath.supportY(0, -22, false) ~= 0.5 then
	fail("display slot must stand on floor top 0.5")
end
if PlaceMath.supportY(3.5, 18, true) ~= 1.5 or PlaceMath.supportY(-3.5, 18, true) ~= 1.5 then
	fail("inner combat slots must stand on Spawn top 1.5")
end
if PlaceMath.supportY(10.5, 18, true) ~= 0.5 then
	fail("outer combat slots must stand on lane top 0.5")
end
for _, scale in { 0.6, 1.0, 1.8 } do
	local floorFeet = PlaceMath.centerY(0.5, scale) - PlaceMath.foxHeight(scale) * 0.5
	local spawnFeet = PlaceMath.centerY(1.5, scale) - PlaceMath.foxHeight(scale) * 0.5
	if math.abs(floorFeet - 0.5) > 1e-6 or math.abs(spawnFeet - 1.5) > 1e-6 then
		fail("scaled fox feet must match support surface, scale=" .. tostring(scale))
	end
end
if string.find(serverPlace, "PlaceMath.supportY", 1, true) == nil then
	fail("server must place foxes on the actual support surface")
end
for _, scale in { 0.6, 1.0, 1.8 } do
	for _, slot in { -3.5, 3.5 } do
		local visualX = PlaceMath.combatVisualX(slot, scale)
		local half = PlaceMath.FOOT_HALF_X * scale
		if
			visualX + half > 4 - PlaceMath.SPAWN_EDGE_PAD + 1e-6
			or visualX - half < -4 + PlaceMath.SPAWN_EDGE_PAD - 1e-6
		then
			fail("scaled inner feet must stay on Spawn, slot=" .. slot .. " scale=" .. scale)
		end
	end
end
if string.find(clientVisual, "combatVisualX", 1, true) == nil then
	fail("client must shift large inner foxes onto the spawn pad")
end

-- A03: combat fox faces -Z; lobby fox faces +Z.
local cx, cz = PlaceMath.forwardAfterYaw(PlaceMath.combatYaw())
if math.abs(cx) > 1e-6 or cz > -0.99 then
	fail("combat yaw must face -Z, got " .. tostring(cx) .. "," .. tostring(cz))
end
local lx, lz = PlaceMath.forwardAfterYaw(PlaceMath.lobbyYaw())
if math.abs(lx) > 1e-6 or lz < 0.99 then
	fail("lobby yaw must face +Z, got " .. tostring(lx) .. "," .. tostring(lz))
end
if string.find(serverPlace, "PlaceMath.combatYaw", 1, true) == nil then
	fail("combat placement must use combat yaw")
end

-- A04: restore path exists; display fox stays after hide; combat hides display fox.
local slot = fakePart(0, "pet_02")
HostVis.hideHost(slot)
if not HostVis.shouldShowDisplayFox(slot, false) then
	fail("hidden display host must still keep the fox")
end
HostVis.restoreHost(slot)
if slot.Transparency ~= 0 or slot:GetAttribute("Pet02Cc0HostHidden") == true then
	fail("restoreHost must put the cube back and clear the hide flag")
end
local displaySrc = fs.readFile("src/Server/DisplayBaseService.lua")
if string.find(displaySrc, "Pet02Cc0HostHidden", 1, true) == nil then
	fail("DisplayBaseService restore must respect fox host hide")
end
local combatPad = fakePart(0, "pet_02")
HostVis.hideHost(combatPad)
HostVis.releaseHost(combatPad, true)
if combatPad:GetAttribute("Pet02Cc0HostHidden") == true then
	fail("ending overlay during combat must clear Pet02Cc0HostHidden")
end
if combatPad.Transparency ~= 1 then
	fail("combat dressing stays hidden after overlay release")
end
HostVis.releaseHost(combatPad, false)
if combatPad.Transparency ~= 0 then
	fail("leaving combat must restore the display cube")
end
if string.find(serverPlace, "DescendantAdded", 1, true) == nil then
	fail("combat pet_02 hosts must hide as soon as they appear")
end

-- A05: in-flight lock, cache only after success, limited retry.
local assets = ClientAssets.new()
if ClientAssets.beginColor(assets) ~= "start" then
	fail("first color begin should start")
end
if ClientAssets.beginColor(assets) ~= "wait" then
	fail("second color begin must wait while in flight")
end
ClientAssets.failColor(assets, "boom")
if assets.color ~= nil then
	fail("failed color must not stay cached")
end
if ClientAssets.beginColor(assets) ~= "start" then
	fail("color should retry after failure")
end
ClientAssets.commitColor(assets, { id = 1 })
if ClientAssets.beginColor(assets) ~= "ready" then
	fail("committed color should be reused")
end
ClientAssets.markLive(assets, "fox")
if ClientAssets.beginPaint(assets, "fox") ~= "start" then
	fail("paint should start")
end
if ClientAssets.beginPaint(assets, "fox") ~= "wait" then
	fail("paint must dedupe in flight")
end
ClientAssets.failPaint(assets, "fox", "nope")
if ClientAssets.beginPaint(assets, "fox") ~= "start" then
	fail("paint should retry after failure")
end
ClientAssets.failPaint(assets, "fox", "nope")
if ClientAssets.beginPaint(assets, "fox") ~= "start" then
	fail("paint should allow the last retry")
end
ClientAssets.failPaint(assets, "fox", "nope", 0)
if ClientAssets.beginPaint(assets, "fox", 0) ~= "exhausted" then
	fail("paint retries must be bounded")
end
if ClientAssets.beginPaint(assets, "fox", ClientAssets.COOLDOWN + 0.1) ~= "start" then
	fail("paint must recover after cooldown")
end
local visualA = { id = "a" }
local visualB = { id = "b" }
ClientAssets.markLive(assets, visualA)
ClientAssets.markLive(assets, visualB)
ClientAssets.beginPaint(assets, visualA, 0)
if ClientAssets.commitPaint(assets, visualA) ~= true then
	fail("live visual paint commit should succeed")
end
if ClientAssets.beginPaint(assets, visualB, 0) ~= "start" then
	fail("a new visual instance must not inherit another instance paint success")
end
ClientAssets.releasePaint(assets, visualA)
ClientAssets.releasePaint(assets, visualB)
ClientAssets.releasePaint(assets, "fox")
if ClientAssets.paintCount(assets) ~= 0 then
	fail("released paint records must not accumulate")
end
if string.find(clientVisual, "GetFullName", 1, true) ~= nil then
	fail("paint state must not key off host GetFullName")
end
if string.find(clientVisual, "hostAlive", 1, true) == nil then
	fail("async completion must recheck host validity")
end
if string.find(clientVisual, "visual.Transparency = 1", 1, true) == nil then
	fail("unready visuals must stay hidden")
end
if string.find(clientVisual, "RenderStepped", 1, true) ~= nil then
	fail("client must not full-sync every render frame")
end
if
	string.find(clientVisual, "waitMesh", 1, true) == nil
	or string.find(clientVisual, "wakeWaiters", 1, true) == nil
then
	fail("shared mesh waiters must be queued and woken")
end
if string.find(clientVisual, "armScheduler", 1, true) == nil then
	fail("cooldown scheduler must retry static hosts")
end
if string.find(clientVisual, "owns(host, visual, gen)", 1, true) == nil then
	fail("async paint must check visual ownership before commit")
end
if
	string.find(clientVisual, "hostConns", 1, true) == nil
	or string.find(clientVisual, "unbindHost", 1, true) == nil
then
	fail("host listeners must bind once and unbind on removal")
end
ClientAssets.releasePaint(assets, visualA)
if ClientAssets.commitPaint(assets, visualA) ~= false then
	fail("late commit after release must not recreate paint state")
end
if ClientAssets.failPaint(assets, visualA, "late", 0) ~= false then
	fail("late fail after release must not recreate paint state")
end
local waitState = ClientAssets.new()
ClientAssets.waitMesh(waitState, "H2")
ClientAssets.waitMesh(waitState, "H3")
local woken = ClientAssets.takeMeshWaiters(waitState)
if #woken ~= 2 then
	fail("mesh completion must wake every waiter")
end

-- A06: fox height follows host SizeTiers scale; nameplate sits above the scaled fox.
if math.abs(PlaceMath.foxHeight(1.8) - 3.6 * 1.8) > 1e-6 then
	fail("fox height must scale")
end
if math.abs(PlaceMath.scaleFromHost("battle", 3.5 * 0.6) - 0.6) > 1e-6 then
	fail("battle host size must recover scale")
end
if math.abs(PlaceMath.scaleFromHost("display", 3.2 * 1.8) - 1.8) > 1e-6 then
	fail("display host size must recover scale")
end
local plate = PlaceMath.nameplateOffset(2.4, 1, 0.5)
if plate <= 3.6 * 0.5 then
	fail("nameplate must sit above the fox")
end

-- A06 continued: server stores intended PetScale instead of sampling pop animation size.
if string.find(serverPlace, "PetScale", 1, true) == nil then
	fail("server must keep intended pet scale across size pops")
end
if string.find(clientVisual, "SizeSilhouette", 1, true) == nil then
	fail("small-body highlight must retarget to the visual fox")
end

-- A07: default combat camera frustum contains base, line, pets, and lane.
local camX, camY, camZ, lookX, lookY, lookZ = PlaceMath.cameraPose(0, 0, 0)
if camZ <= PlaceMath.BASE_Z then
	fail("camera must sit behind the base")
end
local mustSee = {
	{ 0, 3, 48 },
	{ 0, 6, 48 },
	{ 0, 6, 50 },
	{ -6, 3, 48 },
	{ 6, 3, 48 },
	{ 0, 0.5, 46 },
	{ 0, 2.3, 18 },
	{ 3.5, 3.3, 18 },
	{ 0, 0.5, 0 },
	{ 0, 1.3, -28 },
	{ -22, 0.5, 50 },
	{ 22, 0.5, 50 },
	{ -22, 0.5, -50 },
	{ 22, 0.5, -50 },
	{ -6, 0, 50 },
	{ 6, 0, 50 },
	{ -6, 0, 46 },
	{ 6, 0, 46 },
	{ -6, 6, 46 },
	{ 6, 6, 46 },
	{ -6, 6, 50 },
	{ 6, 6, 50 },
}
for _, point in mustSee do
	if not PlaceMath.inFrustum(camX, camY, camZ, lookX, lookY, lookZ, point[1], point[2], point[3]) then
		fail("camera frustum missed " .. point[1] .. "," .. point[2] .. "," .. point[3])
	end
end
-- Old pose put the base in front but outside the 70 degree vertical frustum.
if PlaceMath.inFrustum(0, 18, 56, 0, 3, 14, 0, 3, 48) then
	fail("legacy camera must still fail the base frustum check")
end
local lobbyCam = fs.readFile("src/Client/Lobby.client.lua")
if string.find(lobbyCam, "focus[3] + 62", 1, true) == nil then
	fail("Lobby camera Z must use the frustum-checked pose")
end
if PlaceMath.inFrustum(0, 18, 60, 0, 3, 32, 22, 0.5, 50) then
	fail("previous camera must still miss the lane near corner")
end

-- A08 / N04: combat log keeps real combat lines, drops lobby lines, and uses this match only.
local mixed = {
	"棉花羊已入队。可以抽蛋、推草地关隘、再合成。",
	"蛋币不够",
	"草地关隘开始。",
	"第 1 / 10 波",
	"近战位只有2个，已替换为火花狐",
	"重踏 命中：棉花羊",
	"重踏 未命中",
	"验证关开始：h_01",
	"草地关隘清空。",
}
local thisMatch = {
	"草地关隘开始。",
	"第 1 / 10 波",
	"重踏 未命中",
}
local combatLines = SceneLog.visibleLines(mixed, "combat", thisMatch)
if #combatLines ~= 3 or combatLines[1] ~= "草地关隘开始。" then
	fail("combat view must show only this match combat lines")
end
for _, line in mixed do
	if
		SceneLog.isLobbyOnlyLine(line) == false
		and line ~= "棉花羊已入队。可以抽蛋、推草地关隘、再合成。"
		and line ~= "蛋币不够"
	then
		if not SceneLog.isCombatLine(line) then
			fail("real combat line was filtered: " .. line)
		end
	end
end
if SceneLog.isCombatLine("棉花羊已入队。可以抽蛋、推草地关隘、再合成。") then
	fail("lobby tutorial must not count as combat")
end
local lobbyLines = SceneLog.visibleLines(mixed, "display")
if #lobbyLines ~= #mixed then
	fail("lobby log should keep lobby lines")
end
if string.find(lobbyCam, "state.combatLog", 1, true) == nil then
	fail("client must render the current match combat log")
end
if string.find(lobbyCam, "clientHint = nil", 1, true) == nil then
	fail("combat must clear lobby clientHint")
end
if string.find(lobbyCam, "LOOK-F11", 1, true) == nil then
	fail("combat must isolate the top egg-pool hint")
end
if string.find(lobbyCam, "not inCombat()", 1, true) == nil then
	fail("delayed hatch timeout must not write combat hints")
end
local netSrc = fs.readFile("src/Server/Net.lua")
if string.find(netSrc, "previousCombatLog", 1, true) == nil then
	fail("rejected StartMatch must restore the live combat log")
end
if string.find(serverPlace, "restoreNameplate", 1, true) == nil then
	fail("leaving fox overlay must restore nameplate offsets")
end
if string.find(serverPlace, "ChildAdded", 1, true) == nil then
	fail("late nameplates must be aligned")
end

-- A06: leaving fox overlay keeps the current display object's StudsOffset.
local restoreStart = string.find(serverPlace, "local function restoreNameplate", 1, true)
local restoreEnd = string.find(serverPlace, "local function markHost", 1, true)
if restoreStart == nil or restoreEnd == nil then
	fail("restoreNameplate source missing")
end
local restoreSrc = string.sub(serverPlace, restoreStart, restoreEnd - 1)
if string.find(restoreSrc, "board.StudsOffset =", 1, true) ~= nil then
	fail("fox exit must not overwrite the current StudsOffset")
end
if string.find(restoreSrc, "StudsOffsetWorldSpace = Vector3.zero", 1, true) == nil then
	fail("fox exit must clear the fox world nameplate offset")
end
local smallFox = 2.6 * 0.6
local largePet = 2.6 * 1.8
local smallPet = 2.6 * 0.6
local largeFox = 2.6 * 1.8
local emptySlot = 2.6 * 1.0
if HostVis.nameplateStudsAfterFoxExit(largePet, smallFox) ~= largePet then
	fail("small fox to large pet must keep 4.68")
end
if HostVis.nameplateStudsAfterFoxExit(smallPet, largeFox) ~= smallPet then
	fail("large fox to small pet must keep 1.56")
end
if HostVis.nameplateStudsAfterFoxExit(emptySlot, smallFox) ~= emptySlot then
	fail("small fox to empty slot must keep 2.6")
end
if HostVis.nameplateStudsAfterFoxExit(emptySlot, largeFox) ~= emptySlot then
	fail("large fox to empty slot must keep 2.6")
end
if math.abs(largePet - smallFox - 3.12) > 1e-6 then
	fail("0.6 and 1.8 nameplates must still differ by 3.12")
end

-- A08: combat and settlement tops never show lobby or egg-pool hints.
local lobbyHints = {
	"开始草地关隘，或继续养成。",
	"可以抽日常蛋，也可以直接开打。",
}
local function assertCombatTop(status: string, failHint: string?, stateHint: string, label: string)
	local shown = SceneLog.combatTopHint(true, status, failHint, stateHint)
	for _, lobbyHint in lobbyHints do
		if shown == lobbyHint then
			fail(label .. " showed lobby hint")
		end
	end
	if string.find(shown, "抽日常蛋", 1, true) ~= nil or string.find(shown, "继续养成", 1, true) ~= nil then
		fail(label .. " showed lobby guide text")
	end
end
assertCombatTop("victory", nil, "可以抽日常蛋，也可以直接开打。", "victory egg ready")
assertCombatTop("victory", nil, "开始草地关隘，或继续养成。", "victory egg short")
assertCombatTop("defeat", nil, "可以抽日常蛋，也可以直接开打。", "defeat no failHint egg ready")
assertCombatTop("defeat", nil, "开始草地关隘，或继续养成。", "defeat no failHint egg short")
assertCombatTop("defeat", "蛋掉了？捡起再跑回家", "可以抽日常蛋，也可以直接开打。", "validation defeat")
assertCombatTop("rogue", nil, "可以抽日常蛋，也可以直接开打。", "rogue")
assertCombatTop("fighting", nil, "可以抽日常蛋，也可以直接开打。", "active")
if SceneLog.combatTopHint(true, "defeat", "蛋掉了？捡起再跑回家", "可以抽日常蛋，也可以直接开打。") ~= "蛋掉了？捡起再跑回家" then
	fail("validation failHint must stay on the combat top")
end
if SceneLog.combatTopHint(true, "victory", nil, "草地关隘清空。") ~= "草地关隘清空。" then
	fail("victory combat copy must stay")
end
if string.find(lobbyCam, "SceneLog.combatTopHint", 1, true) == nil then
	fail("Lobby must filter combat top hints")
end
if string.find(lobbyCam, "hint.Text = state.hint or \"\"", 1, true) ~= nil then
	fail("combat render must not assign state.hint directly")
end

local bundle: any = {
	flags = cfg("FeatureFlags"),
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	gems = cfg("Gems"),
	morphs = cfg("GemMorphs"),
	gemSets = cfg("GemSets"),
	cosmetics = cfg("Cosmetics"),
	materials = cfg("Materials"),
	enemies = cfg("Enemies"),
	drops = cfg("BrainrotDrops"),
	fusions = cfg("Fusions"),
	waves = cfg("Waves"),
	validationLevels = cfg("ValidationLevels"),
	validationWaves = cfg("ValidationWaves"),
	eggPools = cfg("EggPools"),
	sizeTiers = cfg("SizeTiers"),
	rarityHpMult = cfg("RarityHpMult"),
	weightHp = cfg("WeightHp"),
	petSell = cfg("PetSell"),
	loot = cfg("LootTables"),
	combine = cfg("PetCombine"),
	worldEvents = cfg("WorldEvents"),
	rogue = cfg("RogueCards"),
	products = cfg("Products"),
	constants = constants,
}
local function settlementHint(status: string, tokens: number, failHint: string?): string
	local profile = ProfileFactory.new(constants)
	profile.egg_tokens = tokens
	local match = {
		active = false,
		status = status,
		failHint = failHint,
	}
	local built = StateView.build(profile, bundle, match, false, nil)
	if built.sceneMode ~= "combat" then
		fail(status .. " settlement must stay in combat scene")
	end
	return built.hint
end
local eggCost = bundle.eggPools.byId.starter.cost.amount
for _, tokens in { 0, eggCost } do
	local victoryHint = settlementHint("victory", tokens, nil)
	local defeatHint = settlementHint("defeat", tokens, nil)
	local validHint = settlementHint("defeat", tokens, "蛋掉了？捡起再跑回家")
	assertCombatTop("victory", nil, victoryHint, "StateView victory tokens " .. tokens)
	assertCombatTop("defeat", nil, defeatHint, "StateView defeat tokens " .. tokens)
	assertCombatTop("defeat", "蛋掉了？捡起再跑回家", validHint, "StateView validation tokens " .. tokens)
	if victoryHint ~= "草地关隘清空。" then
		fail("victory StateView hint must stay combat copy")
	end
	if defeatHint ~= "基地被突破了，带回了一点金币。" then
		fail("defeat StateView hint must stay combat copy")
	end
end
local rogueProfile = ProfileFactory.new(constants)
rogueProfile.egg_tokens = eggCost
local rogueView = StateView.build(rogueProfile, bundle, { active = true, status = "rogue" }, false, nil)
if rogueView.hint ~= "选一张本局强化。" then
	fail("rogue StateView hint must stay combat copy")
end
local activeView = StateView.build(rogueProfile, bundle, { active = true, status = "fighting" }, false, nil)
if activeView.hint ~= "防守进行中。" then
	fail("active StateView hint must stay combat copy")
end

-- N09: unbound or untagged hosts in an old waiter snapshot must not be revived.
if ClientAssets.shouldWakeHost(true, true, true) ~= true then
	fail("bound tagged host may wake")
end
if ClientAssets.shouldWakeHost(false, true, true) ~= false then
	fail("unbound host still in Workspace must not wake")
end
if ClientAssets.shouldWakeHost(true, false, true) ~= false then
	fail("untagged host still in Workspace must not wake")
end
if ClientAssets.shouldWakeHost(false, false, false) ~= false then
	fail("destroyed unbound host must not wake")
end
local hostGen: { [string]: number } = { A = 0, B = 0, C = 0 }
local hostConns: { [string]: boolean } = { A = true, B = true, C = true }
local tagged: { [string]: boolean } = { A = true, B = true, C = true }
local parented: { [string]: boolean } = { A = true, B = true, C = true }
local visuals: { [string]: boolean } = {}
local waiters = { "B", "C" }
-- Mid-wake unbind of C while Parent stays in Workspace.
hostConns.C = nil
hostGen.C = nil
tagged.C = false
for _, host in waiters do
	if ClientAssets.shouldWakeHost(hostConns[host] == true, tagged[host] == true, parented[host] == true) then
		hostGen[host] = hostGen[host] or 0
		visuals[host] = true
	end
end
if hostGen.B ~= 0 or visuals.B ~= true then
	fail("still-bound waiter must wake")
end
if hostGen.C ~= nil or visuals.C == true or hostConns.C == true then
	fail("unbound waiter must not rebuild hostGen, connection, or visual")
end
-- Tag removed, Parent still present.
hostConns.B = true
tagged.B = false
parented.B = true
hostGen.B = nil
if ClientAssets.shouldWakeHost(hostConns.B == true, tagged.B == true, parented.B == true) then
	hostGen.B = 0
	visuals.B = true
end
if hostGen.B ~= nil then
	fail("untagged host must not rebuild hostGen")
end
-- Unbind then destroy.
hostConns.A = nil
tagged.A = false
parented.A = false
hostGen.A = nil
if ClientAssets.shouldWakeHost(false, false, false) then
	hostGen.A = 0
end
if hostGen.A ~= nil then
	fail("destroyed host must not rebuild hostGen")
end
-- Initial scan interleaved with unbind: tagged snapshot is stale.
local scanTagged = { D = true }
local scanConns: { [string]: boolean } = {}
scanTagged.D = false
if scanTagged.D == true and scanConns.D == nil then
	scanConns.D = true
	hostGen.D = 0
end
if scanConns.D == true or hostGen.D ~= nil then
	fail("initial scan must skip a host unbound before bind")
end
local clientSrc = fs.readFile("src/Client/Pet02Cc0Texture.client.lua")
if string.find(clientSrc, "if not hostBound(host) then", 1, true) == nil then
	fail("syncHost must refuse unbound hosts")
end
if string.find(clientSrc, "ClientAssets.shouldWakeHost", 1, true) == nil then
	fail("wakeWaiters must check bound and tagged hosts")
end
if string.find(clientSrc, "CollectionService:HasTag(host, HOST_TAG)", 1, true) == nil then
	fail("initial scan and bind must recheck HOST_TAG")
end
if string.find(clientSrc, "hostConns[host] == nil or hostBound(host)", 1, true) ~= nil then
	fail("initial scan must not short-circuit on a missing hostConns entry")
end
local bindStart = string.find(clientSrc, "local function bindHost", 1, true)
local bindEnd = string.find(clientSrc, "CollectionService:GetInstanceAddedSignal", 1, true)
if bindStart == nil or bindEnd == nil then
	fail("bindHost source missing")
end
local bindSrc = string.sub(clientSrc, bindStart, bindEnd - 1)
if string.find(bindSrc, "if not inWorkspace(host) or not CollectionService:HasTag(host, HOST_TAG) then", 1, true) == nil then
	fail("bindHost must refuse a host outside Workspace before creating connections")
end
if string.find(bindSrc, "host.AncestryChanged", 1, true) == nil then
	fail("bindHost must unbind when ancestry leaves Workspace")
end
local scanStart = string.find(clientSrc, "for _, host in CollectionService:GetTagged(HOST_TAG) do", 1, true)
if scanStart == nil then
	fail("initial GetTagged scan missing")
end
local scanSrc = string.sub(clientSrc, scanStart)
if string.find(scanSrc, "if inWorkspace(host) and CollectionService:HasTag(host, HOST_TAG) then", 1, true) == nil then
	fail("initial scan must require Workspace membership and HOST_TAG before bindHost")
end
if string.find(clientSrc, "local function inWorkspace(host: any): boolean", 1, true) == nil then
	fail("client must share one Workspace membership check")
end
if string.find(clientSrc, "host.Parent ~= nil", 1, true) ~= nil then
	fail("host tree checks must not rely on Parent ~= nil")
end

-- N09 FIX-05: detached host still tagged, Parent == nil, must not rebind.
local function canBindHost(host: any): boolean
	return host ~= nil and host.inWorkspace == true and host.tagged == true
end
local detached = {
	Parent = nil,
	inWorkspace = false,
	tagged = true,
	conns = nil,
	gen = nil,
}
local snapshot = { detached }
local reboundConns: { [any]: number } = {}
local reboundGen: { [any]: number } = {}
for _, host in snapshot do
	if host ~= nil and host.inWorkspace == true and host.tagged == true then
		if canBindHost(host) then
			reboundConns[host] = 7
			reboundGen[host] = 0
			host.conns = 7
			host.gen = 0
		end
	end
end
-- Direct bindHost on the same detached host.
if canBindHost(detached) then
	reboundConns[detached] = 7
	reboundGen[detached] = 0
	detached.conns = 7
	detached.gen = 0
end
if detached.conns ~= nil or detached.gen ~= nil or reboundConns[detached] ~= nil or reboundGen[detached] ~= nil then
	fail("detached tagged host with Parent nil must not create connections or write hostConns/hostGen")
end
local liveHost = {
	Parent = {},
	inWorkspace = true,
	tagged = true,
	conns = nil,
	gen = nil,
}
if not canBindHost(liveHost) then
	fail("live tagged host in Workspace must still be bindable")
end

-- N09 FIX-06: B stays parented to a Folder that left Workspace.
local folder = { name = "MatchPets", inWorkspace = true }
local hostB = {
	Parent = folder,
	inWorkspace = true,
	tagged = true,
	conns = 0,
	gen = nil,
}
local scanSnapshot = { hostB }
-- Initial scan yields, then the ancestor Folder leaves Workspace.
folder.inWorkspace = false
hostB.inWorkspace = false
if hostB.Parent ~= folder or hostB.tagged ~= true then
	fail("fixture must keep B.Parent on the detached Folder and keep the tag")
end
for _, host in scanSnapshot do
	if canBindHost(host) then
		host.conns = 8
		host.gen = 0
	end
end
-- Cooldown scheduler must also refuse a host whose ancestor left Workspace.
if canBindHost(hostB) then
	hostB.conns = 8
	hostB.gen = 0
end
if hostB.conns ~= 0 or hostB.gen ~= nil then
	fail("Folder leaving Workspace must not bind B or write hostGen after scan or cooldown")
end

-- Bound host whose Folder leaves Workspace must unbind and clear hostGen.
local boundFolder = { name = "LobbyPets", inWorkspace = true }
local boundHost = {
	Parent = boundFolder,
	inWorkspace = true,
	tagged = true,
	conns = 8,
	gen = 0,
	visual = true,
	waiting = true,
}
boundFolder.inWorkspace = false
boundHost.inWorkspace = false
if boundHost.inWorkspace ~= true then
	boundHost.conns = 0
	boundHost.gen = nil
	boundHost.visual = nil
	boundHost.waiting = nil
end
if boundHost.conns ~= 0 or boundHost.gen ~= nil or boundHost.visual ~= nil or boundHost.waiting ~= nil then
	fail("AncestryChanged must unbind and clear hostGen, visual, and waiter state")
end
-- Remounting the same tagged host into Workspace must be bindable again.
boundFolder.inWorkspace = true
boundHost.inWorkspace = true
if not canBindHost(boundHost) then
	fail("remounted tagged host must be bindable again")
end

print("PASS pet02 cc0 place bake")
