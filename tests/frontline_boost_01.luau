--!strict
-- E-FRONTLINE-BOOST-01: FB-01..09 testable parts. Run: lune run tests/frontline_boost_01.luau
local FB = require("../src/ReplicatedStorage/Shared/FrontlineBoost")
local FeatureFlags = require("../src/ReplicatedStorage/Config/FeatureFlags")
local WaveRunner = require("../src/Server/WaveRunner")

local function eq(a: any, b: any, m: string)
	if a ~= b then
		error(m .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end
local function near(a: number, b: number, m: string)
	if math.abs(a - b) > 1e-9 then
		error(m .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end

local ON = { MVP_FRONTLINE_BOOST = true }
local OFF = { MVP_FRONTLINE_BOOST = false }
eq(FeatureFlags.MVP_FRONTLINE_BOOST, true, "flag default on")

local function fresh(flags: any): any
	local s: any = {}
	FB.init(s, flags)
	return s
end
local function fill(s: any, now: number)
	FB.tick(s, FB.TABLE.charge_to_full_s, now)
end

-- placeholder table
near(FB.TABLE.boost_attack_speed_mult, 1.20, "mult")
eq(FB.TABLE.boost_duration_s, 5, "duration")
eq(FB.TABLE.charge_to_full_s, 25, "charge s")
eq(FB.TABLE.request_rate_limit_ms, 300, "rate")
near(FB.rateLimitSec(), 0.3, "rate sec")
eq(FB.TABLE.form, "speed", "default form is speed window")

-- FB-07: flag off => no fields, no mult, no accept
local off = fresh(OFF)
eq(off.boost, nil, "FB-07 no state")
FB.tick(off, 100, 0)
local ok, reason = FB.request(off, 0)
eq(ok, false, "FB-07 reject")
eq(reason, "flag_off", "FB-07 reason")
eq(FB.publicState(off, 0, 1000), nil, "FB-07 no public")
eq(FB.attackSpeedMult(off, 0), 1, "FB-07 mult 1")
near(FB.scaleCooldown(off, 2, 0), 2, "FB-07 cooldown untouched")

-- not in combat
local ok0, r0 = FB.request(nil, 0)
eq(ok0, false, "no session")
eq(r0, "not_in_combat", "not_in_combat")

-- FB-02: not full, 5 clicks, no window
local s = fresh(ON)
FB.tick(s, 10, 0)
for i = 1, 5 do
	local o, r = FB.request(s, i * 0.3)
	eq(o, false, "FB-02 reject " .. i)
	eq(r, "not_ready", "FB-02 reason")
end
eq(FB.attackSpeedMult(s, 2), 1, "FB-02 no mult")
near(s.boost.charge, 10 / 25, "charge time-based")
local pub0 = FB.publicState(s, 2, 1000)
eq(pub0.boostMult, 1, "idle mult 1")
eq(pub0.boostActiveEndsAt, 0, "idle endsAt 0")

-- FB-03: full triggers window
fill(s, 10)
eq(s.boost.charge, 1, "charge capped 1")
local o3, r3 = FB.request(s, 10)
eq(o3, true, "FB-03 ok")
eq(r3, nil, "FB-03 reason nil")
near(FB.attackSpeedMult(s, 11), 1.20, "FB-03 mult")
near(FB.scaleCooldown(s, 1.2, 11), 1.0, "cooldown / mult")
eq(s.boost.charge, 0, "charge consumed")
local pub = FB.publicState(s, 12, 5000)
near(pub.boostMult, 1.20, "public mult")
near(pub.boostActiveEndsAt, 5000 + 3, "public endsAt = epoch + remaining")
eq(pub.boostCharge, s.boost.charge, "public charge")

-- FB-04: inside window refill + click => no second layer, no extension
FB.tick(s, 25, 12)
eq(s.boost.charge, 1, "refilled in window")
local endsBefore = s.boost.endsAt
local o4, r4 = FB.request(s, 12)
eq(o4, false, "FB-04 reject")
eq(r4, "on_cooldown", "FB-04 reason")
near(FB.attackSpeedMult(s, 12), 1.20, "FB-04 not stacked")
eq(s.boost.endsAt, endsBefore, "FB-04 not extended")

-- FB-05: client cannot write; server clock decides. Public copy edits do not matter.
pub.boostActiveEndsAt = 1e12
pub.boostMult = 9
near(FB.attackSpeedMult(s, 12), 1.20, "FB-05 server mult")
eq(FB.attackSpeedMult(s, 15.1), 1, "FB-05 expired by server clock")

-- expiry clears
eq(s.boost.mult, 1, "expired mult reset")
eq(FB.publicState(s, 16, 0).boostMult, 1, "expired public")
-- full charge carried from window can trigger again after expiry
local o4b = FB.request(s, 16)
eq(o4b, true, "retrigger after expiry")

-- FB-06: settlement clears
FB.clear(s)
eq(s.boost, nil, "FB-06 cleared")
eq(FB.attackSpeedMult(s, 17), 1, "FB-06 mult 1")
eq(FB.publicState(s, 17, 0), nil, "FB-06 public nil")

-- hard cap
local cap = FB.TABLE.boost_attack_speed_mult
FB.TABLE.boost_attack_speed_mult = 2
near(FB.effectiveMult(), 1.35, "hard cap")
FB.TABLE.boost_attack_speed_mult = cap

-- FB-09: only tick / kill raise charge; kill source off by default
local k = fresh(ON)
FB.kill(k)
eq(k.boost.charge, 0, "kill weight unused by default")
FB.TABLE.charge_per_kill = 0.1
FB.kill(k)
near(k.boost.charge, 0.1, "kill weight")
FB.TABLE.charge_per_kill = 0
for _, name in { "ad", "video", "reward", "media" } do
	eq((FB :: any)[name], nil, "FB-09 no " .. name .. " entry point")
end

-- limiter: RemoteGuard gap matches 300ms
local RemoteGuard = require("../src/Server/RemoteGuard")
local clock = 0
local cd = RemoteGuard.newCooldowns(function()
	return clock
end)
eq(cd.allow(1, "frontline_boost", FB.rateLimitSec()), true, "first")
clock = 0.1
eq(cd.allow(1, "frontline_boost", FB.rateLimitSec()), false, "within 300ms")
clock = 0.35
eq(cd.allow(1, "frontline_boost", FB.rateLimitSec()), true, "after 300ms")

-- WaveRunner glue: no session => not_in_combat
local fake: any = {}
local wo, wr = WaveRunner.requestBoost(fake)
eq(wo, false, "wave no session")
eq(wr, "not_in_combat", "wave reason")

-- FB-08: naming scan of player-visible strings + flag/constant names
local banned =
	{ "跑步机", "Treadmill", "treadmill", "TREADMILL", "Trail", "Reels", "训练垫", "Speed Pad", "SpeedPad" }
local function scan(text: string, where: string)
	for _, word in banned do
		if string.find(text, word, 1, true) then
			error("FB-08 banned word '" .. word .. "' in " .. where)
		end
	end
	if #text > 0 and string.find(text, "加速", 1, true) and where:find("button") then
		error("button name must not be bare 加速")
	end
end
for key, text in FB.UI_STRINGS do
	scan(text, "UI_STRINGS." .. key)
end
for key, text in FB.REASON_TEXT do
	scan(text, "REASON_TEXT." .. key)
	if utf8.len(text) :: number > 12 then
		error("reason text > 12 chars: " .. key)
	end
end
scan(FB.FLAG, "flag name")
for key in FeatureFlags :: any do
	scan(tostring(key), "FeatureFlags." .. tostring(key))
end
for key in FB :: any do
	scan(tostring(key), "FrontlineBoost." .. tostring(key))
end
for key in FB.TABLE do
	scan(key, "TABLE." .. key)
end
-- source scan of everything this feature touched (strings + identifiers)
local fs: any = require("@lune/fs")
for _, path in
	{
		"src/ReplicatedStorage/Shared/FrontlineBoost.lua",
		"src/Client/Lobby.client.lua",
		"src/Server/Net.lua",
	}
do
	local src = fs.readFile(path)
	for _, word in { "跑步机", "Treadmill", "treadmill", "TREADMILL", "Reels", "训练垫", "Speed Pad" } do
		if string.find(src, word, 1, true) then
			error("FB-08 banned word '" .. word .. "' in " .. path)
		end
	end
end

print("frontline_boost_01 PASS")
