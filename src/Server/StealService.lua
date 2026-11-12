--!strict
-- M1 PvE guard-egg rules. Pure (no `game`): the nest/guard/ground-egg world plus Remote handlers
-- that take injected positions, clock and cooldowns so lune can drive them.
--
-- PLACEHOLDER RULE (fixed for this package): when the guard catches a carrier the SERVER drops the egg
-- on the ground (carrier loses carrying_egg). Only the dropper can re-pick it (PickupGroundEgg, server
-- proximity check). If it is not picked up within GROUND_TTL seconds it returns to the nest.
-- Every position comes from the server (character root / guard Part); client never reports positions.

local function sibling(name: string): any
	if script ~= nil then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end

local function shared(name: string): any
	if script ~= nil then
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild(name))
	end
	return require("../ReplicatedStorage/Shared/" .. name)
end

local Incubator = shared("Incubator")
local RemoteGuard = sibling("RemoteGuard")

local StealService = {}

StealService.EGG_ID = "egg_starter"
StealService.NEST_POS = { x = 40, z = 8 }
StealService.PEN_POS = { x = 0, z = -22 } -- lobby display/incubator area
StealService.PEN_RADIUS = 30
StealService.STEAL_RANGE = 10
StealService.PICKUP_RANGE = 8
StealService.NEST_RESPAWN = 15 -- placeholder, 10~20s band
StealService.GROUND_TTL = 30 -- placeholder: unpicked dropped egg returns to nest
StealService.GUARD_SPEED = 15
StealService.CATCH_RADIUS = 4
StealService.CARRY_SPEED_MULT = 0.9
StealService.GUARD_LEASH = 60 -- guard gives up if carrier is farther than this from the nest
StealService.COOLDOWN = { steal = 0.5, pickup = 0.4, incubate = 0.3, claim = 0.3 }

export type Pos = { x: number, z: number }

function StealService.newWorld(): any
	return {
		nest = { has_egg = true, respawn_at = nil },
		ground = nil, -- { owner = userId, x, z, dropped_at, egg }
		guard = { x = StealService.NEST_POS.x, z = StealService.NEST_POS.z },
	}
end

local function dist(a: Pos, b: Pos): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end
StealService.dist = dist

local function pveOn(flags: any): boolean
	return flags ~= nil and flags.MVP_STEAL_PVE == true
end

-- M3 placeholder unlock: profile.flags.unlock_steal_pve (real gate: first win / first Claim, later).
function StealService.unlocked(profile: any): boolean
	return profile ~= nil and type(profile.flags) == "table" and profile.flags.unlock_steal_pve == true
end

-- Test / Studio helper only (Net exposes it behind IsStudio). Not a gameplay path.
function StealService.DebugUnlockStealPve(profile: any)
	if type(profile.flags) ~= "table" then
		profile.flags = {}
	end
	profile.flags.unlock_steal_pve = true
end

function StealService.dismissGuide(profile: any)
	if StealService.unlocked(profile) then
		profile.flags.steal_guide_seen = true
	end
end

-- Z5/Z6 world parts + interactions exist only with PVE on AND unlocked AND owner not in Combat
-- (SE-12 / SE-14 / SE-25 / SE-30). Authority is the server; the client only follows state.
function StealService.nestVisible(flags: any, inCombat: boolean, profile: any): boolean
	return pveOn(flags) and StealService.unlocked(profile) and not inCombat
end

function StealService.speedMult(profile: any): number
	return if profile.carrying_egg ~= nil then StealService.CARRY_SPEED_MULT else 1
end

function StealService.tickWorld(world: any, now: number)
	local nest = world.nest
	if not nest.has_egg and nest.respawn_at ~= nil and now >= nest.respawn_at then
		nest.has_egg = true
		nest.respawn_at = nil
	end
	local ground = world.ground
	if ground ~= nil and now - ground.dropped_at >= StealService.GROUND_TTL then
		world.ground = nil
		nest.has_egg = true -- unpicked egg returns to the nest (a respawned egg is not duplicated)
		nest.respawn_at = nil
	end
end

-- ctx: { flags, now, pos = Pos?, inCombat }
function StealService.steal(world: any, profile: any, ctx: any): (boolean, string)
	if not pveOn(ctx.flags) then
		return false, "steal_disabled"
	end
	if ctx.inCombat then
		return false, "in_combat"
	end
	if not StealService.unlocked(profile) then
		return false, "locked"
	end
	StealService.tickWorld(world, ctx.now)
	if profile.carrying_egg ~= nil then
		return false, "already_carrying"
	end
	if not world.nest.has_egg then
		return false, "nest_empty"
	end
	if ctx.pos == nil or dist(ctx.pos, StealService.NEST_POS) > StealService.STEAL_RANGE then
		return false, "too_far"
	end
	profile.carrying_egg = { egg_id = StealService.EGG_ID, stolen_at = ctx.now }
	world.nest.has_egg = false
	world.nest.respawn_at = ctx.now + StealService.NEST_RESPAWN
	return true, "ok"
end

-- Server-side guard collision. carriers: { { userId, profile, pos, inCombat } }
-- Returns the list of userIds that dropped an egg this step.
function StealService.guardStep(world: any, carriers: { any }, dt: number, now: number): { number }
	StealService.tickWorld(world, now)
	local guard = world.guard
	local target = nil
	local best = math.huge
	for _, c in carriers do
		if c.profile.carrying_egg ~= nil and not c.inCombat and c.pos ~= nil then
			local d = dist(c.pos, guard)
			if d < best and dist(c.pos, StealService.NEST_POS) <= StealService.GUARD_LEASH then
				best = d
				target = c
			end
		end
	end
	local home = StealService.NEST_POS
	local goal: Pos = if target ~= nil then target.pos else home
	local d = dist(goal, guard)
	local stepLen = StealService.GUARD_SPEED * dt
	if d > 0.001 then
		local k = math.min(1, stepLen / d)
		guard.x += (goal.x - guard.x) * k
		guard.z += (goal.z - guard.z) * k
	end
	local dropped: { number } = {}
	if target ~= nil and dist(target.pos, guard) <= StealService.CATCH_RADIUS then
		if StealService.dropEgg(world, target.userId, target.profile, target.pos, now) then
			table.insert(dropped, target.userId)
			guard.x, guard.z = home.x, home.z -- guard resets to the nest after a catch
		end
	end
	return dropped
end

-- opts (M2 trip only): { anyone = true, victim = userId } -> any opted-in player may pick it up.
-- Guard drops pass no opts: only the dropper can pick (M1 rule kept).
function StealService.dropEgg(world: any, userId: number, profile: any, pos: Pos, now: number, opts: any?): boolean
	local egg = profile.carrying_egg
	if egg == nil or world.ground ~= nil then
		return false
	end
	profile.carrying_egg = nil
	world.ground = { owner = userId, x = pos.x, z = pos.z, dropped_at = now, egg = egg }
	if opts ~= nil then
		world.ground.anyone = opts.anyone == true
		world.ground.victim = opts.victim
	end
	return true
end

-- ctx: { flags, now, pos, inCombat, userId, canGrabForeign }
-- Returns (ok, reason, groundRecord?). Trip-dropped eggs (ground.anyone) may be picked by anyone whose
-- canGrabForeign is true (server computed: PVP on, not Kids, participating); guard-dropped eggs: owner only.
function StealService.pickup(world: any, profile: any, ctx: any): (boolean, string, any?)
	if ctx.inCombat then
		return false, "in_combat"
	end
	StealService.tickWorld(world, ctx.now)
	local ground = world.ground
	if ground == nil then
		return false, "no_ground_egg"
	end
	if profile.carrying_egg ~= nil then
		return false, "already_carrying"
	end
	if ground.owner ~= ctx.userId then
		if not (ground.anyone == true and ctx.canGrabForeign == true) then
			return false, "not_yours"
		end
	end
	if ctx.pos == nil or dist(ctx.pos, ground) > StealService.PICKUP_RANGE then
		return false, "too_far"
	end
	profile.carrying_egg = ground.egg
	world.ground = nil
	return true, "ok", ground
end

-- Consumes carrying_egg into slot. Full slot / bad slot: egg stays carried (never swallowed).
-- ctx: { now = os.time(), pos, inCombat, requirePen = bool }
function StealService.incubateCarried(profile: any, slot: any, ctx: any): (boolean, string)
	local egg = profile.carrying_egg
	if egg == nil then
		return false, "no_carry"
	end
	if ctx.inCombat then
		return false, "in_combat"
	end
	if ctx.requirePen ~= false then
		if ctx.pos == nil or dist(ctx.pos, StealService.PEN_POS) > StealService.PEN_RADIUS then
			return false, "not_in_pen"
		end
	end
	local ok, reason = Incubator.incubate(profile, slot, egg.egg_id, ctx.now, nil)
	if ok then
		profile.carrying_egg = nil
	end
	return ok, reason
end

-- Rate-limited entry points used by Net (and lune). `ctx.cooldowns` is a RemoteGuard cooldown set.
function StealService.limited(ctx: any, action: string): boolean
	return ctx.cooldowns.allow(ctx.userId, action, StealService.COOLDOWN[action] or 0.3)
end

function StealService.view(world: any, profile: any, flags: any, inCombat: boolean, userId: number): any
	local visible = StealService.nestVisible(flags, inCombat, profile)
	local ground = world.ground
	return {
		enabled = pveOn(flags),
		visible = visible,
		guide = visible and profile.flags.steal_guide_seen ~= true,
		nestHasEgg = visible and world.nest.has_egg,
		carrying = profile.carrying_egg ~= nil,
		groundEgg = visible and ground ~= nil and (ground.owner == userId or ground.anyone == true),
		groundAnyone = visible and ground ~= nil and ground.anyone == true,
	}
end

StealService.newCooldowns = RemoteGuard.newCooldowns

return StealService
