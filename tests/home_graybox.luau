--!strict
-- E-PLAY-BASELINE-01: gray-box placement stays on the existing lane numbers.
local HomeGraybox = require("../src/ReplicatedStorage/Shared/HomeGraybox")
local WaveRunner = require("../src/Server/WaveRunner")

local function fail(message: string)
	error(message, 2)
end

local spawnZ = WaveRunner.enemySpawnZ(3)
local problems = HomeGraybox.audit({
	spawnZ = spawnZ,
	petZ = WaveRunner.petZ(),
	lineZ = WaveRunner.baseLineZ(),
	laneX = WaveRunner.enemyLaneX(2),
})
if #problems > 0 then
	fail(table.concat(problems, "; "))
end
if WaveRunner.petZ() ~= 18 then
	fail("pet z moved")
end
if WaveRunner.baseLineZ() ~= 46 or WaveRunner.leakZ() ~= 46 then
	fail("base line moved")
end
if HomeGraybox.spawnsZ5() then
	fail("Z5 should stay unspawned")
end
if HomeGraybox.Z5_RESERVED.x <= 0 then
	fail("Z5 reserve is documented on the east and stays unspawned")
end
-- Visual lane meets the ring and the lip. It is not a second travel distance.
local visual = HomeGraybox.LIP_Z - HomeGraybox.RING_Z
if visual <= 0 then
	fail("visual lane has no length")
end
if HomeGraybox.LANE_WIDTH ~= 12 then
	fail("lane width proposal drifted")
end
local summary = HomeGraybox.qualitySummary({
	{ name = "普通", pctText = "82.14%" },
	{ name = "闪光", pctText = "10.71%" },
	{ name = "金", pctText = "7.14%" },
	{ name = "钻", pctText = "1%" },
})
if string.find(summary, "普通 82.14%", 1, true) == nil or string.find(summary, "钻", 1, true) ~= nil then
	fail("stall summary is not a short quality line: " .. summary)
end
if #summary > 48 or string.find(summary, "\n", 1, true) ~= nil then
	fail("stall summary is too long")
end
if HomeGraybox.qualitySummary({}) ~= "日常蛋" then
	fail("empty summary fallback")
end
-- Furthest spawn is still the code spawn, north of the pets and south of the ring.
if not (HomeGraybox.RING_Z < WaveRunner.enemySpawnZ(0) and WaveRunner.enemySpawnZ(0) <= -22) then
	fail("spawn z changed relative to the ring")
end

local src = ""
do
	local okRead = false
	-- lune fs is optional; fall back to the module flags above.
	local fsOk, fs = pcall(require, "@lune/fs")
	if fsOk and fs.readFile then
		src = fs.readFile("src/ReplicatedStorage/Shared/HomeGraybox.lua")
		okRead = true
	end
	if okRead then
		if string.find(src, "UnlockZ5", 1, true) ~= nil then
			fail("graybox mentions UnlockZ5")
		end
		if string.find(src, "move_speed", 1, true) ~= nil then
			fail("graybox touches move speed")
		end
		if string.find(src, "HomeHill", 1, true) ~= nil then
			fail("distant hill spheres read as a floating fort")
		end
		if string.find(src, "HomeDeployStand_", 1, true) ~= nil then
			fail("tall deploy boards are back")
		end
		if string.find(src, "HomeLip", 1, true) == nil or string.find(src, "HomeYardPad_", 1, true) == nil then
			fail("fort lip or yard pads missing")
		end
		if string.find(src, "Enum.PartType.Ball", 1, true) ~= nil then
			fail("ball parts are the floating-fort mistake")
		end
		if string.find(src, "巢堡基地", 1, true) == nil then
			fail("fort label missing")
		end
		if string.find(src, "HomeEggStall", 1, true) == nil then
			fail("egg stall missing")
		end
		if string.find(src, "Vector3.new(6.40, 0.30, 2.40)", 1, true) == nil then
			fail("stall top is not the thin tabletop")
		end
		if string.find(src, "Vector3.new(6.4, 1.7, 2.4)", 1, true) ~= nil then
			fail("solid stall counter is still built")
		end
		if string.find(src, "本蛋各结果概率", 1, true) ~= nil then
			fail("stall source pastes the full odds title")
		end
	end
end

print("home graybox ok")
