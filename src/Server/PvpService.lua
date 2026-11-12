--!strict
-- M2 trip-and-drop rules ("绊倒" / "掉蛋"). Pure (no `game`): positions, clock and flags are injected.
--
-- A trip only makes the target drop the egg they CARRY. No damage, no kill, and nothing that is already
-- in an incubator slot or already claimed can be taken (SE-19/20 — there is simply no code path for it).
-- Safe zone (written down once): the Pen circle (StealService.PEN_POS / PEN_RADIUS) IS the safe zone.
-- All runtime state (cooldown / immunity / protection) is in-memory per server, not saved.

local function sibling(name: string): any
	if script ~= nil then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end

local StealService = sibling("StealService")

local PvpService = {}

PvpService.TRIP_RANGE = 8
PvpService.ATTACK_CD = 5 -- placeholder seconds: attacker cooldown after a successful trip
PvpService.IMMUNE_SECS = 4 -- placeholder: victim immunity, starts when the victim picks the egg up again
PvpService.PROTECT_SECS = 45 -- placeholder: after IncubateEgg succeeds, trips on that player are void
PvpService.COOLDOWN = { trip = 0.4, optin = 0.3 } -- RemoteGuard spam limit (not the gameplay CD)

export type State = {
	cd_until: { [number]: number },
	immune_until: { [number]: number },
	protect_until: { [number]: number },
}

function PvpService.newState(): State
	return { cd_until = {}, immune_until = {}, protect_until = {} }
end

function PvpService.clear(state: State, userId: number)
	state.cd_until[userId] = nil
	state.immune_until[userId] = nil
	state.protect_until[userId] = nil
end

local function profileFlags(profile: any): any
	if type(profile.flags) ~= "table" then
		profile.flags = {}
	end
	return profile.flags
end

-- Kids switch: global FeatureFlags.KIDS_MODE placeholder, or profile.flags.kids_mode.
function PvpService.kids(flags: any, profile: any): boolean
	return (flags ~= nil and flags.KIDS_MODE == true) or profileFlags(profile).kids_mode == true
end

-- PVP feature live for this player (UI visibility + any use). Kids forces it off.
function PvpService.enabled(flags: any, profile: any): boolean
	return flags ~= nil and flags.MVP_STEAL_PVP == true and not PvpService.kids(flags, profile)
end

function PvpService.canBeStolen(flags: any, profile: any): boolean
	return PvpService.enabled(flags, profile) and profileFlags(profile).pvp_allow_be_stolen == true
end

function PvpService.participates(flags: any, profile: any): boolean
	return PvpService.enabled(flags, profile) and profileFlags(profile).pvp_participate == true
end

function PvpService.inSafeZone(pos: any): boolean
	if pos == nil then
		return true -- no server position -> treat as protected
	end
	return StealService.dist(pos, StealService.PEN_POS) <= StealService.PEN_RADIUS
end

-- Opt-in setter. Refused unless PVP is enabled for this player (Kids / flag off).
function PvpService.setOptIn(flags: any, profile: any, which: any, value: any): (boolean, string)
	if not PvpService.enabled(flags, profile) then
		return false, "pvp_disabled"
	end
	if type(value) ~= "boolean" then
		return false, "bad_request"
	end
	local f = profileFlags(profile)
	if which == "allow_be_stolen" then
		f.pvp_allow_be_stolen = value
	elseif which == "participate" then
		f.pvp_participate = value
	else
		return false, "bad_request"
	end
	return true, "ok"
end

-- Call after IncubateEgg succeeds.
function PvpService.onIncubate(state: State, userId: number, now: number)
	state.protect_until[userId] = now + PvpService.PROTECT_SECS
end

-- Call after a ground pickup succeeds; `ground` is the record returned by StealService.pickup.
function PvpService.onPickup(state: State, userId: number, ground: any, now: number)
	if ground ~= nil and ground.victim == userId then
		state.immune_until[userId] = now + PvpService.IMMUNE_SECS
	end
end

-- ctx: { flags, now, attackerId, targetId, attackerPos, targetPos, attackerCombat, targetCombat }
function PvpService.trip(state: State, world: any, attacker: any, target: any, ctx: any): (boolean, string)
	local flags = ctx.flags
	if flags == nil or flags.MVP_STEAL_PVP ~= true then
		return false, "pvp_disabled"
	end
	if PvpService.kids(flags, attacker) or PvpService.kids(flags, target) then
		return false, "pvp_disabled"
	end
	if ctx.attackerId == ctx.targetId then
		return false, "bad_request"
	end
	if not PvpService.participates(flags, attacker) or not PvpService.canBeStolen(flags, target) then
		return false, "not_opted_in"
	end
	if ctx.attackerCombat or ctx.targetCombat then
		return false, "in_combat"
	end
	if target.carrying_egg == nil then
		return false, "target_not_carrying"
	end
	if ctx.attackerPos == nil or ctx.targetPos == nil then
		return false, "too_far"
	end
	if StealService.dist(ctx.attackerPos, ctx.targetPos) > PvpService.TRIP_RANGE then
		return false, "too_far"
	end
	if PvpService.inSafeZone(ctx.targetPos) then
		return false, "safe_zone"
	end
	local now = ctx.now
	if now < (state.protect_until[ctx.targetId] or 0) then
		return false, "protected"
	end
	if now < (state.immune_until[ctx.targetId] or 0) then
		return false, "target_immune"
	end
	if now < (state.cd_until[ctx.attackerId] or 0) then
		return false, "trip_cooldown"
	end
	StealService.tickWorld(world, now)
	if world.ground ~= nil then
		return false, "ground_busy"
	end
	-- Only the carried egg moves; coins/pets/slots/hp are never touched here.
	local ok =
		StealService.dropEgg(world, ctx.targetId, target, ctx.targetPos, now, { anyone = true, victim = ctx.targetId })
	if not ok then
		return false, "ground_busy"
	end
	state.cd_until[ctx.attackerId] = now + PvpService.ATTACK_CD
	return true, "ok"
end

-- Client-facing view. enabled=false hides every PVP control (Kids / flag off).
function PvpService.view(state: State, flags: any, profile: any, userId: number, now: number, inCombat: boolean): any
	local enabled = PvpService.enabled(flags, profile)
	local f = profileFlags(profile)
	return {
		enabled = enabled,
		allowBeStolen = enabled and f.pvp_allow_be_stolen == true,
		participate = enabled and f.pvp_participate == true,
		canTrip = enabled and not inCombat and f.pvp_participate == true,
		immune = now < (state.immune_until[userId] or 0),
		protected = now < (state.protect_until[userId] or 0),
		cdLeft = math.max(0, math.ceil((state.cd_until[userId] or 0) - now)),
	}
end

return PvpService
