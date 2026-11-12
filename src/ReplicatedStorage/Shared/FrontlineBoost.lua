--!strict
-- E-FRONTLINE-BOOST-01: in-combat active charge ("前线鼓舞"). Ephemeral session state only.
-- Server is the authority (charge / window / mult). Clients only read boostCharge,
-- boostActiveEndsAt, boostMult. Effect = all fielded pets' attack cooldown / mult for a short window.
-- Pulse form is an unused table slot; never stacks with the speed window.

local FrontlineBoost = {}

FrontlineBoost.FLAG = "MVP_FRONTLINE_BOOST"

-- Placeholder numbers (see game-design/frontline-boost-01-land-notes-2026-11-01.md). Breakable.
FrontlineBoost.TABLE = {
	form = "speed", -- "speed" (default) | "pulse" (reserved, not wired)
	boost_attack_speed_mult = 1.20,
	boost_duration_s = 5,
	charge_to_full_s = 25, -- time source: charge/sec = 1 / charge_to_full_s
	charge_per_kill = 0, -- kill source: weight slot, 0 = unused (time-only by default)
	request_rate_limit_ms = 300,
	attack_speed_hard_cap = 1.35,
	pulse_remaining_hp_frac_cap = 0.08, -- reserved for pulse form
}
-- No video / ad / media source may raise charge (FB-09): only tick() and kill() below write it.

local REASON_TEXT = {
	not_ready = "还在充能",
	on_cooldown = "鼓舞进行中",
	flag_off = "战斗中才能鼓舞",
	not_in_combat = "战斗中才能鼓舞",
}
FrontlineBoost.REASON_TEXT = REASON_TEXT

-- Every player-visible string this feature owns (scanned by the naming test).
FrontlineBoost.UI_STRINGS = {
	button = "鼓舞！",
	ready = "点我鼓舞！",
	charging = "充能中",
	active = "宠物们干劲满满！",
	ended = "鼓舞结束，再充能吧",
	not_ready = REASON_TEXT.not_ready,
	on_cooldown = REASON_TEXT.on_cooldown,
	not_in_combat = REASON_TEXT.not_in_combat,
}

function FrontlineBoost.enabled(flags: any): boolean
	return type(flags) == "table" and flags[FrontlineBoost.FLAG] == true
end

function FrontlineBoost.message(reason: string): string
	return REASON_TEXT[reason] or REASON_TEXT.not_ready
end

function FrontlineBoost.rateLimitSec(): number
	return FrontlineBoost.TABLE.request_rate_limit_ms / 1000
end

-- Effective multiplier, clamped by the hard cap.
function FrontlineBoost.effectiveMult(): number
	local t = FrontlineBoost.TABLE
	return math.min(t.boost_attack_speed_mult, t.attack_speed_hard_cap)
end

-- Call when a match session is created. No-op (no fields) when the flag is off.
function FrontlineBoost.init(session: any, flags: any)
	session.boost = nil
	if FrontlineBoost.enabled(flags) then
		session.boost = { charge = 0, endsAt = 0, mult = 1, flags = flags }
	end
end

local function isActive(boost: any, now: number): boolean
	return boost.endsAt > now
end

-- Expire the window if its time has passed.
local function settle(boost: any, now: number)
	if boost.mult ~= 1 and not isActive(boost, now) then
		boost.mult = 1
		boost.endsAt = 0
	end
end

-- Advance charge by dt seconds (time source) and settle expiry.
function FrontlineBoost.tick(session: any, dt: number, now: number)
	local boost = session.boost
	if boost == nil then
		return
	end
	settle(boost, now)
	local t = FrontlineBoost.TABLE
	boost.charge = math.min(1, boost.charge + dt / t.charge_to_full_s)
end

function FrontlineBoost.kill(session: any)
	local boost = session.boost
	if boost == nil then
		return
	end
	boost.charge = math.min(1, boost.charge + FrontlineBoost.TABLE.charge_per_kill)
end

-- Returns ok, reason. inCombat is supplied by the caller (session exists and is fighting).
function FrontlineBoost.request(session: any, now: number): (boolean, string?)
	local boost = if session ~= nil then session.boost else nil
	if session == nil then
		return false, "not_in_combat"
	end
	if boost == nil or not FrontlineBoost.enabled(boost.flags) then
		return false, "flag_off"
	end
	settle(boost, now)
	if isActive(boost, now) then
		return false, "on_cooldown" -- no second layer inside the window
	end
	if boost.charge < 1 then
		return false, "not_ready"
	end
	boost.charge = 0
	boost.mult = FrontlineBoost.effectiveMult()
	boost.endsAt = now + FrontlineBoost.TABLE.boost_duration_s
	return true, nil
end

-- Cooldown scale for pet attacks: cooldown = cooldown / mult. 1 when no window / flag off.
function FrontlineBoost.attackSpeedMult(session: any, now: number): number
	local boost = session.boost
	if boost == nil or not FrontlineBoost.enabled(boost.flags) then
		return 1
	end
	settle(boost, now)
	if not isActive(boost, now) then
		return 1
	end
	return boost.mult
end

function FrontlineBoost.scaleCooldown(session: any, cooldown: number, now: number): number
	return cooldown / FrontlineBoost.attackSpeedMult(session, now)
end

-- Clear on settlement / back to lobby. Leaves no multiplier behind.
function FrontlineBoost.clear(session: any)
	session.boost = nil
end

-- Read-only public view (nil when flag off or cleared). endsAt is epoch seconds for display only.
function FrontlineBoost.publicState(session: any, now: number, epoch: number): any?
	local boost = session.boost
	if boost == nil or not FrontlineBoost.enabled(boost.flags) then
		return nil
	end
	settle(boost, now)
	local active = isActive(boost, now)
	return {
		boostCharge = boost.charge,
		boostActiveEndsAt = if active then epoch + (boost.endsAt - now) else 0,
		boostMult = if active then boost.mult else 1,
	}
end

return FrontlineBoost
