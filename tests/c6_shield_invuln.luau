--!strict
-- C6 shield / invuln. Pure step, no Roblox. Run: lune run tests/c6_shield_invuln.luau
-- SH-04/05 static, SH-06..09 session-clock sim (mirrors WaveRunner session invuln logic).
-- SH-10/11 and SH-12/13: DEFERRED / NOT DONE. Do not count them as a PASS gate.
-- No assertions are written for them here.

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local constants = shared("Constants")
local BaseAttack = shared("BaseAttack")
local WaveRunner = require("../src/Server/WaveRunner")

local function fail(message: string)
	error(message, 2)
end

local function eq(actual: any, expected: any, message: string)
	if actual ~= expected then
		fail(message .. " expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function near(actual: number, expected: number, tol: number, message: string)
	if math.abs(actual - expected) > tol then
		fail(message .. " expected " .. tostring(expected) .. "±" .. tostring(tol) .. " got " .. tostring(actual))
	end
end

local TICK = constants.MATCH_TICK
local INTERVAL = constants.ENEMY_ATK_INTERVAL

-- SH-04: basic + advanced together -> max (0.25), not 0.40
do
	local squad = { { pet_id = "pet_05" }, { pet_id = "pet_01" }, { pet_id = "pet_02" } }
	eq(WaveRunner.squadShieldReduce(squad, constants), 0.25, "SH-04 basic+advanced takes the highest")
	eq(
		WaveRunner.squadShieldReduce({ { pet_id = "pet_05" }, { pet_id = "pet_01" } }, constants) ~= 0.4,
		true,
		"SH-04 not additive"
	)
end

-- SH-05: three basic shield pets -> 0.15, no stacking
do
	local squad = { { pet_id = "pet_05" }, { pet_id = "pet_05" }, { pet_id = "pet_05" } }
	eq(WaveRunner.squadShieldReduce(squad, constants), 0.15, "SH-05 three basic do not stack")
	eq(WaveRunner.squadShieldReduce({ { pet_id = "pet_02" } }, constants), 0, "no shield pet -> 0")
end

-- Session clock, copied from WaveRunner (hasInvulnPet branch).
local function newSession(reduce: number, hasInvuln: boolean): any
	return {
		shieldReduce = reduce,
		hasInvuln = hasInvuln,
		invulnCd = constants.INVULN_CD,
		invulnLeft = 0,
	}
end

local function advance(session: any): boolean
	if session.hasInvuln == true then
		if type(session.invulnLeft) == "number" and session.invulnLeft > 0 then
			session.invulnLeft -= TICK
		else
			session.invulnCd = (if type(session.invulnCd) == "number" then session.invulnCd else constants.INVULN_CD)
				- TICK
			if session.invulnCd <= 0 then
				session.invulnLeft = constants.INVULN_DURATION
				session.invulnCd = constants.INVULN_CD
			end
		end
	end
	return type(session.invulnLeft) == "number" and session.invulnLeft > 0
end

local function holder(): any
	return {
		alive = true,
		z = 46,
		x = 0,
		speed = 0,
		damage = 5,
		slowMul = 1,
		holding = true,
		atkCd = INTERVAL,
		part = { Destroy = function() end },
	}
end

local function laneFor(session: any, invuln: boolean): any
	return {
		interval = INTERVAL,
		lineZ = WaveRunner.leakZ(),
		approach = 1,
		thorns = 0,
		reduce = session.shieldReduce,
		invuln = invuln,
		holding = 1,
		nextSlot = 1,
		waiters = 0,
	}
end

-- Run a session for `seconds`; returns windows {startT, endT}, plus dealt split.
local function run(reduce: number, seconds: number)
	local session = newSession(reduce, true)
	local ticks = math.floor(seconds / TICK + 1e-6)
	local enemy = holder()
	local windows: { { number } } = {}
	local open: { number }? = nil
	local dealtIn, dealtOut, swingsOut, swingsIn = 0, 0, 0, 0
	for k = 1, ticks do
		local t = k * TICK
		local invuln = advance(session)
		if invuln and open == nil then
			open = { t, t }
			table.insert(windows, open)
		elseif invuln and open ~= nil then
			open[2] = t
		elseif not invuln and open ~= nil then
			open = nil
		end
		-- attempt swing detection: atkCd about to fire
		local before = enemy.atkCd
		local dealt = BaseAttack.step(enemy, TICK, laneFor(session, invuln))
		local swung = enemy.atkCd > before
		if invuln then
			dealtIn += dealt
			if swung then
				swingsIn += 1
			end
		else
			dealtOut += dealt
			if dealt > 0 then
				swingsOut += 1
			end
		end
	end
	return windows, dealtIn, dealtOut, swingsIn, swingsOut, session
end

-- SH-06
do
	local windows = run(0.15, 130)
	eq(#windows >= 5, true, "SH-06 expect >=5 windows in 130s, got " .. tostring(#windows))
	local firstLen = 0
	for index, w in windows do
		local len = (w[2] - w[1]) + TICK
		near(len, constants.INVULN_DURATION, TICK + 1e-6, "SH-06 window " .. tostring(index) .. " length")
		firstLen = len
		if index > 1 then
			local prev = windows[index - 1]
			eq(w[1] > prev[2], true, "SH-06 windows overlap")
			local gap = w[1] - prev[2] - TICK -- window end -> next start (idle time)
			near(gap, constants.INVULN_CD, 2 * TICK + 1e-6, "SH-06 CD between windows")
		end
	end
	local startGap = windows[2][1] - windows[1][1]
	near(windows[1][1], constants.INVULN_CD, 2 * TICK, "SH-06 first window opens at CD")
	print(string.format("SH-06 windows=%d len=%.1fs start-to-start=%.1fs", #windows, firstLen, startGap))
end

-- SH-07: standing ATK inside windows accumulates 0, and swings do happen inside windows
do
	local _, dealtIn, dealtOut, swingsIn, swingsOut = run(0, 130)
	eq(dealtIn, 0, "SH-07 dealt inside windows")
	eq(dealtOut > 0, true, "SH-07 control: dealt outside windows")
	eq(swingsOut > 0, true, "SH-07 control: swings landed outside")
	print(string.format("SH-07 in=%.1f out=%.1f swingsIn=%d swingsOut=%d", dealtIn, dealtOut, swingsIn, swingsOut))
end

-- SH-08: boundary frames. Fresh swing-ready holder each frame.
do
	local session = newSession(0.25, true)
	local lastIn, firstOut = nil, nil
	local winStart = nil
	local guard = 0
	local prev = false
	while firstOut == nil and guard < 400 do
		guard += 1
		local invuln = advance(session)
		if invuln and winStart == nil then
			winStart = guard * TICK
		end
		if invuln then
			lastIn = guard
		elseif prev and not invuln then
			firstOut = guard
		end
		prev = invuln
	end
	if lastIn == nil or firstOut == nil or winStart == nil then
		fail("SH-08 never saw a window")
	end
	local function swing(invuln: boolean): number
		local e = holder()
		return BaseAttack.step(e, INTERVAL, laneFor(session, invuln))
	end
	eq(swing(true), 0, "SH-08 last in-window frame is 0")
	eq(swing(false), 5 * 0.75, "SH-08 first out-of-window frame uses reduce")
	near(firstOut * TICK - winStart, constants.INVULN_DURATION, TICK + 1e-6, "SH-08 boundary at t0+2s")
	print(string.format("SH-08 window t0=%.1fs end=%.1fs", winStart, firstOut * TICK))
end

-- SH-09: reduce + invuln together
do
	local session = newSession(
		WaveRunner.squadShieldReduce({ { pet_id = "pet_05" }, { pet_id = "pet_01" }, { pet_id = "pet_08" } }, constants),
		WaveRunner.squadHasInvuln({ { pet_id = "pet_08" } }, constants)
	)
	eq(session.shieldReduce, 0.25, "SH-09 reduce from squad")
	eq(session.hasInvuln, true, "SH-09 invuln pet present")
	local inWin, outWin = 0, 0
	local outSeen = false
	for _ = 1, math.floor(60 / TICK + 1e-6) do
		local invuln = advance(session)
		local e = holder()
		local dealt = BaseAttack.step(e, INTERVAL, laneFor(session, invuln))
		if invuln then
			inWin += dealt
		else
			outSeen = true
			near(dealt, 5 * 0.75, 1e-9, "SH-09 outside window = x0.75")
			outWin += dealt
		end
	end
	eq(inWin, 0, "SH-09 inside window is 0")
	eq(outSeen, true, "SH-09 outside frames exist")
end

print("c6 shield invuln ok")

return true
