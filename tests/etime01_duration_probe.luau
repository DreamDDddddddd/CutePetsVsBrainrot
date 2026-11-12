--!strict
-- E-TIME-01 instrumentation probe: match_duration_sec analytics contract (pacing asserts follow B').
-- Run: lune run tests/etime01_duration_probe.luau

local WaveRunner = require("../src/Server/WaveRunner")
local Analytics = require("../src/Server/Analytics")
local constants = require("../src/ReplicatedStorage/Shared/Constants")

local function check(cond: boolean, msg: string)
	if not cond then
		error("FAIL: " .. msg, 2)
	end
end

check(WaveRunner.matchDurationSec(10, 25.5) == 15.5, "now>start positive")
check(WaveRunner.matchDurationSec(10, 10) == 0, "equal -> 0")
check(WaveRunner.matchDurationSec(10, 5) == 0, "clamped >= 0")
check(WaveRunner.matchDurationSec(nil, 5) == 0, "nil start -> 0")

local p = WaveRunner.buildMatchEndAnalytics("map_01", 12.5, 7)
check(type(p.match_duration_sec) == "number" and p.match_duration_sec > 0, "duration number>0")
check(p.map_id == "map_01", "map_id")
check(p.waves == 7, "waves")

-- Fake clock + collector mirroring the end-of-run call path.
local events: { { name: string, detail: any } } = {}
local collect = function(name: string, detail: any)
	table.insert(events, { name = name, detail = detail })
end
local function endMatch(cleared: boolean, startedAt: number, now: number, waveIndex: number)
	local dur = WaveRunner.matchDurationSec(startedAt, now)
	collect(
		if cleared then "match_victory" else "match_defeat",
		WaveRunner.buildMatchEndAnalytics("map_01", dur, waveIndex)
	)
end
endMatch(true, 100, 460, 20)
endMatch(false, 100, 130, 4)
check(#events == 2, "two events")
check(events[1].name == "match_victory" and events[1].detail.match_duration_sec > 0, "victory duration")
check(events[2].name == "match_defeat" and events[2].detail.match_duration_sec > 0, "defeat duration")

-- Analytics.track accepts tables and strings without error.
Analytics.track("match_victory", events[1].detail)
Analytics.track("match_start", { user_id = 1, map_id = "map_01" })
Analytics.track("hatch", "pet_x")

-- Pacing is B' segmented (see tests/pace_b_segments.luau); no uniform scalar remains.
check((constants :: any).SPAWN_INTERVAL == nil, "no uniform SPAWN_INTERVAL")
check(constants.spawnIntervalFor(1) == 1.0 and constants.spawnIntervalFor(4) == 1.2, "segmented spawn interval")

print("PASS etime01_duration_probe")
