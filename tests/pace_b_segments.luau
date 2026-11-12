--!strict
-- E-PACE-B-01 (节奏 B'): segmented spawn interval / wave gap / clear floor.
-- Run: lune run tests/pace_b_segments

local WaveRunner = require("../src/Server/WaveRunner")
local constants = require("../src/ReplicatedStorage/Shared/Constants")

local function eq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("FAIL %s: got %s, want %s", label, tostring(actual), tostring(expected)), 2)
	end
end

-- No uniform scalar left behind.
eq((constants :: any).SPAWN_INTERVAL, nil, "no uniform SPAWN_INTERVAL")

for w = 1, 3 do
	eq(constants.spawnIntervalFor(w), 1.0, "spawn w" .. w)
end
for w = 4, 10 do
	eq(constants.spawnIntervalFor(w), 1.2, "spawn w" .. w)
end
eq(WaveRunner.spawnIntervalTicks(constants.spawnIntervalFor(1), constants.MATCH_TICK), 5, "ticks w1")
eq(WaveRunner.spawnIntervalTicks(constants.spawnIntervalFor(4), constants.MATCH_TICK), 6, "ticks w4")

eq(constants.waveGapFor(1), 10, "gap w1")
eq(constants.waveGapFor(2), 10, "gap w2")
eq(constants.waveGapFor(3), 15, "gap w3")
for w = 4, 10 do
	eq(constants.waveGapFor(w), 30, "gap w" .. w)
end

eq(constants.clearMinFor(1), 8, "clear w1")
eq(constants.clearMinFor(2), 8, "clear w2")
eq(constants.clearMinFor(3), 12, "clear w3")
for w = 4, 10 do
	eq(constants.clearMinFor(w), 24, "clear w" .. w)
end

-- Red lines: early waves must not borrow the old uniform B numbers.
for w = 1, 3 do
	if constants.waveGapFor(w) >= 30 then
		error("FAIL red line: w" .. w .. " gap >= 30")
	end
	if constants.clearMinFor(w) >= 18 then
		error("FAIL red line: w" .. w .. " clear floor >= 18")
	end
end
if constants.waveGapFor(1) >= constants.waveGapFor(4) or constants.clearMinFor(1) >= constants.clearMinFor(4) then
	error("FAIL early waves must be shorter than w4+")
end

-- Clear pad: only tops up a quick clear, never negative.
eq(WaveRunner.clearPadSec(8, 3), 5, "pad quick clear")
eq(WaveRunner.clearPadSec(8, 20), 0, "pad slow clear")

-- WaveRunner reads the tables, no hardcoded 0.45 wait.
local fs = require("@lune/fs")
local runner = fs.readFile("src/Server/WaveRunner.lua")
if string.find(runner, "task.wait(0.45)", 1, true) then
	error("FAIL hardcoded task.wait(0.45) remains")
end

print("PASS pace_b_segments")
