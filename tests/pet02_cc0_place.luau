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

print("PASS pet02 cc0 place bake")
