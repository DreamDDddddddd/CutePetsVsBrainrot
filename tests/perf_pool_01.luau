-- PERF-POOL-01: CombatVfx part pool (acquire/release, cap, reuse, emit contract).
-- Runs without a DataModel: hooks are faked, Roblox globals are stubbed.
local V = require("../src/ReplicatedStorage/Shared/CombatVfx") :: any

-- ---- pure pool logic ------------------------------------------------------
local destroyed = 0
local function fakePool(cap: number?, maxActive: number?)
	return V.newPool({
		cap = cap,
		maxActive = maxActive,
		create = function(kind: string)
			return { kind = kind, parent = false, dead = false }
		end,
		recycle = function(p: any)
			p.parent = nil
			return true
		end,
		destroy = function(p: any)
			p.dead = true
			destroyed += 1
		end,
		alive = function(p: any)
			return not p.dead
		end,
	})
end

local pool = fakePool(2, 4)
local a, ta = pool.acquire("x", "own")
assert(pool.stats().created == 1 and pool.stats().active == 1, "check")
assert(pool.release(a, ta) == true and pool.stats().active == 0 and pool.stats().free == 1, "check")
assert(pool.release(a, ta) == false, "double release is a no-op")
local b, tb = pool.acquire("x", "own")
assert(b == a and pool.stats().created == 1, "reused")
assert(pool.release(a, ta) == false, "stale token cannot release a reused part")
assert(pool.release(b, tb) == true, "check")
-- free-list cap: 3 live released -> only cap(2) kept, 1 destroyed
local p1, p2, p3 = pool.acquire("y", "own"), pool.acquire("y", "own"), pool.acquire("y", "own")
pool.releaseOwner("own")
local st = pool.stats()
assert(st.active == 0 and st.dropped >= 1 and destroyed >= 1, "check")
-- max active: oldest evicted, active never exceeds 4
local pool2 = fakePool(8, 4)
pool2.acquire("z", "o")
for _ = 1, 10 do
	pool2.acquire("z", "o")
	assert(pool2.stats().active <= 4, "check")
end
assert(pool2.stats().evicted >= 7 and pool2.stats().created == 4, "check")
-- dead free part is skipped (e.g. destroyed with its folder)
local pool3 = fakePool(8, 8)
local d, td = pool3.acquire("k", "o")
pool3.release(d, td)
d.dead = true
local e = pool3.acquire("k", "o")
assert(e ~= d and pool3.stats().dropped == 1, "check")
-- drain
pool2.drain()
assert(pool2.stats().active == 0 and pool2.stats().free == 0, "check")

-- ---- CombatVfx spawn path with stubbed Roblox API --------------------------
local function vec(...: any)
	return { ... }
end
local G: any = getfenv(0)
local function stub(name: string, v: any)
	G[name] = v
end
local fakeColor = { new = vec, fromRGB = vec }
stub("Color3", fakeColor)
stub("Vector3", { new = vec })
stub("CFrame", { new = vec })
stub("NumberRange", { new = vec })
stub("ColorSequence", { new = vec })
stub("Enum", { PartType = { Ball = "Ball", Block = "Block" }, Material = { Neon = "Neon" } })

V._pool = V.newPool({
	create = function(kind: string)
		local emitter = { Emitted = 0 }
		function emitter:Emit(n: number)
			self.Emitted += n
		end
		return {
			kind = kind,
			FindFirstChild = function()
				return emitter
			end,
			emitter = emitter,
		}
	end,
	recycle = function()
		return true
	end,
	destroy = function() end,
	alive = function()
		return true
	end,
})
local scheduled: { { number | any } } = {}
V._delay = function(sec: number, fn: any)
	table.insert(scheduled, { sec, fn })
end
V.available = function()
	return true
end
-- emitter:Emit is a method call on a table field
local origCreate = V._pool
local function flush()
	local q = scheduled
	scheduled = {}
	for _, item in q do
		(item[2] :: any)()
	end
end

V.clearEvents()
local N = 120
local made = 0
for i = 1, N do
	local pos = vec(i, 0, 0)
	local part = if i % 2 == 0 then V.hit({}, pos, nil, 1) else V.hurt({}, pos, 1)
	if part ~= nil then
		made += 1
	end
	if i % 6 == 0 then
		flush() -- lifetimes elapse
	end
end
flush()
local s = V.poolStats()
assert(made > 0, "pooled spawn path produced parts")
assert(s.created < N / 4, "created << calls: " .. s.created)
assert(s.acquired == s.released, "no leak: acquired == released")
assert(s.active == 0 and V.activeCount == 0, "active back to 0")
assert(V.countEvents("vfx_hit") + V.countEvents("vfx_hurt") == 64, "events (MAX_EVENTS ring) still emitted")

-- stress: no flush for a while -> bounded by MAX_ACTIVE (reserve cap)
for i = 1, 200 do
	V.hit({}, vec(i, 0, 0), nil, 1)
end
assert(V.poolStats().active <= V.MAX_ACTIVE, "active bounded by reserve cap")
flush()
assert(V.poolStats().active == 0 and V.activeCount == 0, "check")

-- death / shield / bolt-style pooled parts + low quality keeps the flash
V.setGfxQuality("low")
assert(V.hit({}, vec(0, 0, 0), nil, 1) ~= nil, "low quality still shows hit flash")
V.death({}, vec(0, 0, 0), true)
V.shieldBubble({}, vec(0, 0, 0), true)
flush()
V.setGfxQuality("med")

-- pooledPart: bolt kind, onRelease cleanup, releaseOwner on session end
local owner = {}
local cancelled = 0
local bolt = V.pooledPart(owner, "plain", 0.5, function() end)
assert(bolt ~= nil, "check")
V.onRelease(bolt, function()
	cancelled += 1
end)
assert(V.releaseOwner(owner) == 1 and cancelled == 1 and V.poolStats().active == 0, "check")
flush() -- delayed release is a stale no-op
assert(V.poolStats().released == V.poolStats().acquired, "check")
V.resetPool()
assert(V.poolStats().free == 0 and V.poolStats().active == 0, "check")

-- emit contract
V.clearEvents()
V.projectileTrail({}, nil, 2)
V.hit({}, nil)
V.hurt({}, nil)
V.damageNumber({}, nil, 3)
assert(V.countEvents("vfx_projectile_trail") == 1 and V.countEvents("vfx_hit") == 1 and V.countEvents("vfx_hurt") == 1, "check")
print("perf_pool_01 PASS")
