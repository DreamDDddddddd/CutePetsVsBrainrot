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

print("PASS pet02 cc0 place bake")
