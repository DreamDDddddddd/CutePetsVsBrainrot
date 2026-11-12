--!strict
-- Short-lived hit / hurt / shield-bubble feedback. Every entry point is a
-- no-op (returns nil) when there is no DataModel, so Lune tests can require it.

local CombatVfx = {}

CombatVfx.HIT_LIFE = 0.25
CombatVfx.HURT_LIFE = 0.3
CombatVfx.SHIELD_LIFE = 0.8
CombatVfx.SHIELD_WEAK_LIFE = 0.25

CombatVfx.NUMBER_LIFE = 1.2
CombatVfx.RING_LIFE = 0.45
CombatVfx.gfxQuality = "med"
CombatVfx.rangeDebug = false
CombatVfx.BOLT_THICKNESS = 0.7
CombatVfx.MELEE_LIFE = 0.22
CombatVfx.lastEvents = {} :: { { name: string, payload: any, t: number } }
CombatVfx.firstAttackVisualAt = nil :: number?
local MAX_EVENTS = 64

-- FTUE-07 (vfx_max_active): cap on live decorative parts. At the cap we skip the
-- spawn but the event is still emitted (never silent).
CombatVfx.MAX_ACTIVE = 24
CombatVfx.activeCount = 0
CombatVfx.DEATH_LIFE = 0.35
CombatVfx.CLEAR_LIFE = 0.6

-- Event table: always recorded (even without a DataModel) so tests can assert
-- that no HP loss is silent. Names: vfx_damage_number, vfx_projectile_trail,
-- vfx_shield_window, vfx_hit, vfx_hurt, vfx_landing_ring, vfx_melee_swing, vfx_bolt_style.
function CombatVfx.emit(name: string, payload: any?)
	local events = CombatVfx.lastEvents
	table.insert(events, { name = name, payload = payload, t = os.clock() })
	if #events > MAX_EVENTS then
		table.remove(events, 1)
	end
end

function CombatVfx.clearEvents()
	table.clear(CombatVfx.lastEvents)
	CombatVfx.firstAttackVisualAt = nil
end

function CombatVfx.countEvents(name: string): number
	local n = 0
	for _, e in CombatVfx.lastEvents do
		if e.name == name then
			n += 1
		end
	end
	return n
end

-- Reserve a decorative slot; false when at MAX_ACTIVE. Released after `life`.
local function reserve(life: number): boolean
	if CombatVfx.activeCount >= CombatVfx.MAX_ACTIVE then
		CombatVfx.emit("vfx_max_active", { active = CombatVfx.activeCount })
		return false
	end
	CombatVfx.activeCount += 1
	CombatVfx._delay(life, function()
		CombatVfx.activeCount = math.max(0, CombatVfx.activeCount - 1)
	end)
	return true
end

function CombatVfx.setGfxQuality(q: string)
	if q == "low" or q == "med" or q == "high" then
		CombatVfx.gfxQuality = q
	end
end

-- VFX-15: decorative effects (trails, particle bursts) are off on low.
function CombatVfx.allowsDecoration(): boolean
	return CombatVfx.gfxQuality ~= "low"
end

-- VFX-01: remember when the first attack visual (bolt or hit flash) appeared.
function CombatVfx.noteAttackVisual(t: number?)
	if CombatVfx.firstAttackVisualAt == nil then
		CombatVfx.firstAttackVisualAt = t or os.clock()
	end
end

-- Colors resolve lazily: Color3 does not exist under Lune.
local function hurtColor(): any
	return Color3.fromRGB(255, 60, 60)
end

local function shieldColor(): any
	return Color3.fromRGB(90, 190, 255)
end

function CombatVfx.available(): boolean
	local ok, has = pcall(function()
		return (Instance :: any).new ~= nil and game ~= nil
	end)
	return ok and has == true
end

-- VFX-09/10: size tier helpers. Formulas live in SizeTiers; inline fallback if it
-- cannot be required (keeps this module loadable anywhere). Visual only.
local SizeTiersMod: any = nil
local function sizeTiers(): any
	if SizeTiersMod == nil then
		local ok, mod = pcall(function()
			if script ~= nil then
				return require((script :: any).Parent.Parent:WaitForChild("Config"):WaitForChild("SizeTiers"))
			end
			return require("../Config/SizeTiers")
		end)
		if not ok then
			ok, mod = pcall(function()
				return require("../Config/SizeTiers")
			end)
		end
		if ok and mod ~= nil then
			SizeTiersMod = mod
		else
			SizeTiersMod = {
				hitFloatY = function(s: number): number
					return 1.1 + 1.2 * s
				end,
				hitFlashSize = function(s: number): number
					return math.max(1.0, 1.4 * s)
				end,
			}
		end
	end
	return SizeTiersMod
end

local function posParts(pos: any): (number?, number?, number?)
	if pos == nil then
		return nil, nil, nil
	end
	local ok, x, y, z = pcall(function()
		if type(pos) == "table" then
			return pos.x or pos.X, pos.y or pos.Y, pos.z or pos.Z
		end
		return pos.X, pos.Y, pos.Z
	end)
	if ok then
		return x, y, z
	end
	return nil, nil, nil
end

-- Part (Position + optional Size), Vector3 or {x,y,z}. Scale defaults to Size.Y/3.5
-- clamped 0.6..1.8, else 1.0. Returns plain data { pos, scale, anchorY }.
function CombatVfx.resolveHitAnchor(target: any, scale: number?): any
	local pos = target
	local sc = scale
	if target ~= nil and type(target) ~= "table" then
		local okP, p = pcall(function()
			return target.Position
		end)
		if okP and p ~= nil then
			pos = p
			if sc == nil then
				local okS, sy = pcall(function()
					return target.Size.Y
				end)
				if okS and type(sy) == "number" then
					sc = math.clamp(sy / 3.5, 0.6, 1.8)
				end
			end
		end
	elseif type(target) == "table" and target.Position ~= nil then
		pos = target.Position
		if sc == nil and target.Size ~= nil and type(target.Size.Y) == "number" then
			sc = math.clamp(target.Size.Y / 3.5, 0.6, 1.8)
		end
	end
	local _, y, _ = posParts(pos)
	return { pos = pos, scale = sc or 1.0, anchorY = y }
end

-- PERF-POOL-01: acquire/release pool for short-lived Parts (hit/hurt/shield/death
-- flashes, bolts, HitFlash). Pure logic: hooks (create/recycle/destroy/alive) are
-- injectable so Lune tests run it without a DataModel. Free lists are capped
-- (POOL_CAP); live parts are capped (POOL_MAX_ACTIVE, oldest evicted first).
CombatVfx.POOL_CAP = 48
CombatVfx.POOL_MAX_ACTIVE = 128
CombatVfx._delay = function(sec: number, fn: () -> ())
	task.delay(sec, fn)
end

local function newPool(opts: any): any
	local pool: any = {
		created = 0,
		acquired = 0,
		released = 0,
		dropped = 0, -- released parts destroyed (free list full / dead part)
		evicted = 0, -- live parts force-released at POOL_MAX_ACTIVE
		active = 0,
		cap = opts.cap or CombatVfx.POOL_CAP,
		maxActive = opts.maxActive or CombatVfx.POOL_MAX_ACTIVE,
		free = {} :: { [string]: { any } },
		live = {} :: { [any]: any },
		seq = 0,
	}
	local create, recycle, destroy, alive = opts.create, opts.recycle, opts.destroy, opts.alive

	function pool.stats(): any
		local nfree = 0
		for _, list in pool.free do
			nfree += #list
		end
		return {
			created = pool.created,
			acquired = pool.acquired,
			released = pool.released,
			dropped = pool.dropped,
			evicted = pool.evicted,
			active = pool.active,
			free = nfree,
		}
	end

	function pool.release(part: any, token: number?): boolean
		local e = pool.live[part]
		if e == nil or (token ~= nil and e.token ~= token) then
			return false -- already released / reused: stale delayed release is a no-op
		end
		pool.live[part] = nil
		pool.active -= 1
		pool.released += 1
		if e.onRelease ~= nil then
			pcall(e.onRelease)
		end
		local list = pool.free[e.kind]
		if list == nil then
			list = {}
			pool.free[e.kind] = list
		end
		if #list < pool.cap and recycle(part, e.kind) then
			table.insert(list, part)
		else
			pool.dropped += 1
			destroy(part)
		end
		return true
	end

	function pool.acquire(kind: string, owner: any?): (any, number)
		if pool.active >= pool.maxActive then
			local oldest, oseq = nil, math.huge
			for part, e in pool.live do
				if e.token < oseq then
					oldest, oseq = part, e.token
				end
			end
			if oldest ~= nil then
				pool.evicted += 1
				pool.release(oldest)
			end
		end
		local part = nil
		local list = pool.free[kind]
		while list ~= nil and #list > 0 do
			local cand = table.remove(list)
			if alive(cand) then
				part = cand
				break
			end
			pool.dropped += 1
		end
		if part == nil then
			part = create(kind)
			pool.created += 1
		end
		pool.seq += 1
		pool.live[part] = { kind = kind, owner = owner, token = pool.seq }
		pool.active += 1
		pool.acquired += 1
		return part, pool.seq
	end

	function pool.setOnRelease(part: any, fn: (() -> ())?)
		local e = pool.live[part]
		if e ~= nil then
			e.onRelease = fn
		end
	end

	-- Release every live part owned by `owner` (a session folder) before it is destroyed.
	function pool.releaseOwner(owner: any): number
		local n = 0
		for part, e in pool.live do
			if e.owner == owner then
				pool.release(part)
				n += 1
			end
		end
		return n
	end

	-- Release all live parts and destroy the free lists.
	function pool.drain()
		for part in pool.live do
			pool.release(part)
		end
		for kind, list in pool.free do
			for _, part in list do
				destroy(part)
			end
			pool.free[kind] = nil
		end
	end

	return pool
end
CombatVfx.newPool = newPool

local function robloxCreate(kind: string): any
	local p = Instance.new("Part")
	p.Name = "CombatVfx"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	if kind == "burst" then
		local e = Instance.new("ParticleEmitter")
		e.Name = "Burst"
		e.Rate = 0
		e.SpreadAngle = Vector2.new(180, 180)
		e.Size = NumberSequence.new(0.5, 0)
		e.LightEmission = 0.8
		e.Speed = NumberRange.new(4, 9)
		e.Parent = p
	end
	return p
end

local function robloxRecycle(p: any, _kind: string): boolean
	local ok = pcall(function()
		for _, d in p:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				d:Clear()
			elseif d:IsA("Trail") then
				d.Enabled = false
				d:Clear()
			end
		end
		p.Parent = nil
	end)
	return ok
end

local function robloxDestroy(p: any)
	pcall(function()
		p:Destroy()
	end)
end

-- A Part destroyed with its session folder rejects Parent writes: treat as dead.
local function robloxAlive(p: any): boolean
	return (pcall(function()
		p.Parent = nil
	end))
end

CombatVfx._pool =
	newPool({ create = robloxCreate, recycle = robloxRecycle, destroy = robloxDestroy, alive = robloxAlive })

function CombatVfx.poolStats(): any
	return CombatVfx._pool.stats()
end

function CombatVfx.resetPool()
	CombatVfx._pool.drain()
end

-- Call before a session folder is destroyed: live pooled parts under it go back to the pool.
function CombatVfx.releaseOwner(owner: any): number
	return CombatVfx._pool.releaseOwner(owner)
end

-- Run `fn` when the pooled part is released (e.g. cancel its tween).
function CombatVfx.onRelease(part: any, fn: (() -> ())?)
	CombatVfx._pool.setOnRelease(part, fn)
end

-- Acquire a pooled Part (kind "plain" or "burst"), run setup(part) while still
-- unparented, parent it, and release it after `life`. Returns nil when no DataModel.
function CombatVfx.pooledPart(parent: any, kind: string, life: number, setup: ((any) -> ())?): any?
	if not CombatVfx.available() or parent == nil then
		return nil
	end
	local pool = CombatVfx._pool
	local part, token = pool.acquire(kind, parent)
	local ok = pcall(function()
		if setup ~= nil then
			setup(part)
		end
		part.Parent = parent
	end)
	if not ok then
		pool.release(part, token)
		return nil
	end
	CombatVfx._delay(life, function()
		pool.release(part, token)
	end)
	return part
end

-- Builds an anchored, non-colliding part plus an optional burst emitter (pooled).
local function spawn(
	parent: any,
	pos: any,
	size: number,
	color: any,
	life: number,
	shape: any,
	transparency: number,
	burst: number
): any?
	if not CombatVfx.available() or parent == nil then
		return nil
	end
	if not reserve(life) then
		return nil
	end
	if not CombatVfx.allowsDecoration() then
		burst = 0 -- VFX-15: keep the neon flash part, drop particles
	end
	return CombatVfx.pooledPart(parent, "burst", life, function(p: any)
		p.Name = "CombatVfx"
		p.Shape = shape
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(size, size, size)
		p.Color = color
		p.Transparency = transparency
		p.CFrame = CFrame.new(pos)
		local e = p:FindFirstChild("Burst")
		if e ~= nil and burst > 0 then
			e.Color = ColorSequence.new(color)
			e.Lifetime = NumberRange.new(life * 0.5, life)
			e:Emit(burst)
		end
	end)
end

function CombatVfx.hit(parent: any, pos: any, color: any?, scale: number?): any?
	local sc = scale or 1.0
	local _, ay, _ = posParts(pos)
	CombatVfx.emit("vfx_hit", { pos = pos, scale = sc, anchorY = ay })
	CombatVfx.noteAttackVisual()
	if not CombatVfx.available() then
		return nil
	end
	return spawn(
		parent,
		pos,
		sizeTiers().hitFlashSize(sc),
		color or Color3.new(1, 1, 1),
		CombatVfx.HIT_LIFE,
		Enum.PartType.Ball,
		0.2,
		6
	)
end

function CombatVfx.hurt(parent: any, pos: any, scale: number?): any?
	local sc = scale or 1.0
	local _, ay, _ = posParts(pos)
	CombatVfx.emit("vfx_hurt", { pos = pos, scale = sc, anchorY = ay })
	if not CombatVfx.available() then
		return nil
	end
	return spawn(
		parent,
		pos,
		sizeTiers().hitFlashSize(sc) * 1.4,
		hurtColor(),
		CombatVfx.HURT_LIFE,
		Enum.PartType.Ball,
		0.4,
		8
	)
end

-- strong = invulnerability window just opened; otherwise a faint pulse for a reduced hit.
function CombatVfx.shieldBubble(parent: any, pos: any, strong: boolean?): any?
	if not CombatVfx.available() then
		return nil
	end
	if strong == true then
		return spawn(parent, pos, 9, shieldColor(), CombatVfx.SHIELD_LIFE, Enum.PartType.Ball, 0.6, 10)
	end
	return spawn(parent, pos, 6, shieldColor(), CombatVfx.SHIELD_WEAK_LIFE, Enum.PartType.Ball, 0.8, 0)
end

-- CM-01..11: damage numbers run on their own track (M), never through reserve()
-- or activeCount, so decorative N=24 is untouched. Visual only: nothing here
-- feeds back into damage settlement.
CombatVfx.FLOAT_CAP_M = 12
CombatVfx.FLOAT_MERGE_WINDOW_S = 0.15
CombatVfx.FLOAT_OVERFLOW = "merge_then_drop_oldest"
CombatVfx.FLOAT_PRIORITY = { execute = 5, crit = 4, kill = 3, normal = 2, decor = 1 } :: { [string]: number }
-- Style placeholders (art final later). Color as RGB triples; Color3 is lazy under Lune.
CombatVfx.FLOAT_STYLE = {
	normal = { scale_mult = 1.0, life_mult = 1.0, rgb = { 255, 235, 120 }, prefix = "" },
	decor = { scale_mult = 0.8, life_mult = 1.0, rgb = { 220, 220, 220 }, prefix = "" },
	kill = { scale_mult = 1.2, life_mult = 1.0, rgb = { 255, 235, 120 }, prefix = "" },
	crit = { scale_mult = 1.35, life_mult = 1.2, rgb = { 255, 120, 220 }, prefix = "!" },
	-- E-GEM-ATK-02: execute proc. Orange, double bang; distinct from crit pink.
	execute = { scale_mult = 1.5, life_mult = 1.3, rgb = { 255, 150, 40 }, prefix = "!!" },
} :: { [string]: { scale_mult: number, life_mult: number, rgb: { number }, prefix: string } }
CombatVfx._now = function(): number
	return os.clock()
end
CombatVfx.floatStats = { spawned = 0, merged = 0, dropped_new = 0, evicted = 0, peak = 0 }
local floats: { any } = {} -- live floats, oldest first

function CombatVfx.floatStyle(kind: string?): any
	return CombatVfx.FLOAT_STYLE[kind or "normal"] or CombatVfx.FLOAT_STYLE.normal
end

function CombatVfx.floatCount(): number
	local now = CombatVfx._now()
	local i = 1
	while i <= #floats do
		if floats[i].expires <= now then
			table.remove(floats, i)
		else
			i += 1
		end
	end
	return #floats
end

function CombatVfx.resetFloats()
	for _, f in floats do
		if f.part ~= nil then
			pcall(function()
				f.part:Destroy()
			end)
		end
	end
	table.clear(floats)
	CombatVfx.floatStats = { spawned = 0, merged = 0, dropped_new = 0, evicted = 0, peak = 0 }
end

local function floatKey(pos: any): string
	local x, y, z = posParts(pos)
	return string.format("%.1f,%.1f,%.1f", x or 0, y or 0, z or 0)
end

-- Decide admission for a new float. Returns "spawn" | "merged" | "dropped".
local function admitFloat(entry: any): (string, any?)
	local now = entry.born
	local prio = CombatVfx.FLOAT_PRIORITY
	CombatVfx.floatCount() -- prune expired
	if #floats < CombatVfx.FLOAT_CAP_M then
		return "spawn", nil
	end
	-- 1) merge into a same-target float inside the merge window
	for i = #floats, 1, -1 do
		local f = floats[i]
		if f.key == entry.key and now - f.born <= CombatVfx.FLOAT_MERGE_WINDOW_S then
			f.amount += entry.amount
			if prio[entry.kind] > prio[f.kind] then
				f.kind = entry.kind -- crit/kill marker is never lost on merge
			end
			f.merges += 1
			return "merged", f
		end
	end
	-- 2) drop oldest among the lowest priority; only if not outranked by the new one
	local victim, vi = nil, 0
	for i, f in floats do
		if victim == nil or prio[f.kind] < prio[victim.kind] then
			victim, vi = f, i
		end
	end
	if victim ~= nil and prio[victim.kind] <= prio[entry.kind] then
		table.remove(floats, vi)
		return "spawn", victim
	end
	return "dropped", nil
end

-- VFX-03: readable floating damage number on a short-lived anchored part.
-- `kind` = crit | kill | normal | decor (display tag only; default normal).
function CombatVfx.damageNumber(
	parent: any,
	pos: any,
	amount: number,
	isBase: boolean?,
	scale: number?,
	kind: string?
): any?
	local k = if kind ~= nil and CombatVfx.FLOAT_PRIORITY[kind] ~= nil then kind else "normal"
	local style = CombatVfx.floatStyle(k)
	local sc = (scale or 1.0) * style.scale_mult
	local floatY = sizeTiers().hitFloatY(scale or 1.0)
	local _, ay, _ = posParts(pos)
	local life = CombatVfx.NUMBER_LIFE * style.life_mult
	local entry = {
		kind = k,
		amount = amount,
		key = floatKey(pos),
		born = CombatVfx._now(),
		expires = CombatVfx._now() + life,
		merges = 0,
		part = nil,
		label = nil,
	}
	local verdict, other = admitFloat(entry)
	local stats = CombatVfx.floatStats
	-- Always emitted (never silent), even when the visual is merged or dropped.
	CombatVfx.emit("vfx_damage_number", {
		pos = pos,
		amount = amount,
		base = isBase == true,
		scale = sc,
		anchorY = ay,
		floatY = floatY,
		kind = k,
		scaleMult = style.scale_mult,
		rgb = style.rgb,
		low = CombatVfx.gfxQuality == "low",
		float = verdict,
	})
	if verdict == "merged" then
		stats.merged += 1
		CombatVfx.emit("vfx_float_overflow", { action = "merge", kind = k, cap = CombatVfx.FLOAT_CAP_M })
		if other.label ~= nil then
			pcall(function()
				other.label.Text = style.prefix .. tostring(math.floor(other.amount + 0.5))
			end)
		end
		return nil
	elseif verdict == "dropped" then
		stats.dropped_new += 1
		CombatVfx.emit("vfx_float_overflow", { action = "drop_new", kind = k, cap = CombatVfx.FLOAT_CAP_M })
		return nil
	end
	if other ~= nil then
		stats.evicted += 1
		CombatVfx.emit(
			"vfx_float_overflow",
			{ action = "drop_oldest", kind = other.kind, by = k, cap = CombatVfx.FLOAT_CAP_M }
		)
		if other.part ~= nil then
			pcall(function()
				other.part:Destroy()
			end)
		end
	end
	table.insert(floats, entry)
	stats.spawned += 1
	stats.peak = math.max(stats.peak, #floats)
	if not CombatVfx.available() or parent == nil then
		return nil
	end
	local ok, part = pcall(function()
		local p = Instance.new("Part")
		p.Name = "DamageNumber"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.CFrame = CFrame.new(pos + Vector3.new(0, floatY, 0))
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(90 * style.scale_mult, 36 * style.scale_mult)
		gui.AlwaysOnTop = true
		gui.Parent = p
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = if isBase == true
			then hurtColor()
			else Color3.fromRGB(style.rgb[1], style.rgb[2], style.rgb[3])
		label.TextStrokeTransparency = 0.2
		label.Text = style.prefix .. tostring(math.floor(amount + 0.5))
		label.Parent = gui
		entry.label = label
		p.Parent = parent
		pcall(function()
			game:GetService("TweenService")
				:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad), { CFrame = p.CFrame + Vector3.new(0, 3, 0) })
				:Play()
		end)
		game:GetService("Debris"):AddItem(p, life)
		return p
	end)
	if ok then
		entry.part = part
		return part
	end
	return nil
end

-- VFX-09: light outline for small bodies only (scale <= 0.75) so they are not lost
-- behind large ones. No gold / foot ring (those are elite, VFX-12). Always emits.
CombatVfx.SILHOUETTE_MAX_SCALE = 0.75
function CombatVfx.sizeSilhouette(part: any, scale: number): any?
	local want = scale <= CombatVfx.SILHOUETTE_MAX_SCALE
	CombatVfx.emit("vfx_size_silhouette", { scale = scale, silhouette = want })
	if not want or not CombatVfx.available() or part == nil then
		return nil
	end
	local ok, hl = pcall(function()
		local h = Instance.new("Highlight")
		h.Name = "SizeSilhouette"
		h.OutlineColor = Color3.fromRGB(235, 245, 255)
		h.OutlineTransparency = 0.25
		h.FillColor = Color3.fromRGB(235, 245, 255)
		h.FillTransparency = 0.9
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Adornee = part
		h.Parent = part
		return h
	end)
	if ok then
		return hl
	end
	return nil
end

-- VFX-05: trail on a bolt part. Low quality drops the decorative trail.
function CombatVfx.projectileTrail(bolt: any, color: any, length: number): any?
	CombatVfx.emit("vfx_projectile_trail", { length = length, quality = CombatVfx.gfxQuality })
	CombatVfx.noteAttackVisual()
	if not CombatVfx.available() or bolt == nil or not CombatVfx.allowsDecoration() then
		return nil
	end
	local ok, trail = pcall(function()
		local t = bolt:FindFirstChild("BoltTrail")
		if t == nil then
			local rear = Instance.new("Attachment")
			rear.Name = "BoltRear"
			rear.Parent = bolt
			local front = Instance.new("Attachment")
			front.Name = "BoltFront"
			front.Parent = bolt
			t = Instance.new("Trail")
			t.Name = "BoltTrail"
			t.Attachment0 = rear
			t.Attachment1 = front
			t.MinLength = 0.05
			t.FaceCamera = true
			t.LightEmission = 1
			t.WidthScale = NumberSequence.new(1, 0.2)
			t.Transparency = NumberSequence.new(0, 1)
			t.Parent = bolt
		end
		-- reused (pooled) bolts keep their trail: refresh the per-shot fields
		t.Attachment0.Position = Vector3.new(0, 0.3, length / 2)
		t.Attachment1.Position = Vector3.new(0, -0.3, length / 2)
		t.Color = ColorSequence.new(color)
		t.Lifetime = if CombatVfx.gfxQuality == "high" then 0.45 else 0.35
		t.Enabled = true
		return t
	end)
	if ok then
		return trail
	end
	return nil
end

-- Pure math (Lune-safe): push a color toward a neon, ground-contrasting one.
-- Saturation is maxed-ish, brightness floored, and green-dominant hues are
-- shifted toward cyan so bolts do not vanish on grass.
function CombatVfx.contrastRGB(r: number, g: number, b: number): (number, number, number)
	local mx = math.max(r, g, b)
	local mn = math.min(r, g, b)
	-- saturation boost: pull the minimum channel down
	local nr, ng, nb = r, g, b
	if mx > 0 then
		local k = 0.75
		nr = r - mn * k
		ng = g - mn * k
		nb = b - mn * k
	end
	-- green-on-green guard: green clearly dominant -> add blue (cyan-ish)
	if ng >= nr and ng >= nb and ng - math.max(nr, nb) < 0.5 then
		nb = math.max(nb, ng * 0.9)
		nr = nr * 0.5
	end
	-- brightness floor
	local top = math.max(nr, ng, nb)
	if top < 0.05 then
		return 1, 1, 1
	end
	local scale = 1 / top
	return math.clamp(nr * scale, 0, 1), math.clamp(ng * scale, 0, 1), math.clamp(nb * scale, 0, 1)
end

-- Perceived luminance distance from a typical grass green; > 0.25 reads well.
function CombatVfx.groundContrast(r: number, g: number, b: number): number
	local gr, gg, gb = 0.35, 0.65, 0.3
	return math.sqrt((r - gr) ^ 2 + (g - gg) ^ 2 + (b - gb) ^ 2)
end

-- VFX-05: thicken the bolt and recolor it neon. Always emits; trail stays
-- gated by gfx_quality (low: no trail, bolt still visible). Returns the color used.
function CombatVfx.styleBolt(bolt: any, color: any?, length: number?): any?
	CombatVfx.emit("vfx_bolt_style", { thickness = CombatVfx.BOLT_THICKNESS, quality = CombatVfx.gfxQuality })
	if not CombatVfx.available() or bolt == nil then
		return nil
	end
	local ok, c = pcall(function()
		local base = color or bolt.Color
		local r, g, b = CombatVfx.contrastRGB(base.R, base.G, base.B)
		local out = Color3.new(r, g, b)
		local len = length or bolt.Size.Z
		bolt.Material = Enum.Material.Neon
		bolt.Color = out
		bolt.Size = Vector3.new(CombatVfx.BOLT_THICKNESS, CombatVfx.BOLT_THICKNESS, len)
		return out
	end)
	if ok then
		return c
	end
	return nil
end

-- Melee strike: explicit short flash ring at pos. Always emits.
function CombatVfx.meleeSwing(parent: any, pos: any, color: any?): any?
	CombatVfx.emit("vfx_melee_swing", { pos = pos })
	CombatVfx.noteAttackVisual()
	if not CombatVfx.available() or parent == nil or pos == nil then
		return nil
	end
	local ok, part = pcall(function()
		local p = Instance.new("Part")
		p.Name = "MeleeSwing"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.3, 3.6, 3.6)
		p.Color = color or Color3.new(1, 1, 1)
		p.Transparency = 0.2
		p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = parent
		pcall(function()
			game:GetService("TweenService")
				:Create(
					p,
					TweenInfo.new(CombatVfx.MELEE_LIFE, Enum.EasingStyle.Quad),
					{ Size = Vector3.new(0.1, 6, 6), Transparency = 1 }
				)
				:Play()
		end)
		game:GetService("Debris"):AddItem(p, CombatVfx.MELEE_LIFE)
		return p
	end)
	if ok then
		return part
	end
	return nil
end

-- FTUE-10 (VFX-13): enemy death burst. Always emits; boss is bigger.
function CombatVfx.death(parent: any, pos: any, isBoss: boolean?): any?
	CombatVfx.emit("vfx_death", { pos = pos, boss = isBoss == true })
	if not CombatVfx.available() or parent == nil or pos == nil then
		return nil
	end
	local boss = isBoss == true
	return spawn(
		parent,
		pos,
		if boss then 4.5 else 2.4,
		Color3.fromRGB(255, 200, 80),
		CombatVfx.DEATH_LIFE * (if boss then 1.6 else 1),
		Enum.PartType.Ball,
		0.4,
		if boss then 24 else 10
	)
end

-- FTUE-09 (VFX-14): wave cleared. World ring only, no banner. Always emits.
function CombatVfx.waveClear(parent: any, pos: any?): any?
	CombatVfx.emit("vfx_wave_clear", { pos = pos })
	if not CombatVfx.available() or parent == nil or pos == nil then
		return nil
	end
	if not reserve(CombatVfx.CLEAR_LIFE) then
		return nil
	end
	local ok, part = pcall(function()
		local p = Instance.new("Part")
		p.Name = "WaveClearRing"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.2, 6, 6)
		p.Color = Color3.fromRGB(120, 255, 200)
		p.Transparency = 0.3
		p.CFrame = CFrame.new(pos.X, 0.3, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = parent
		pcall(function()
			game:GetService("TweenService")
				:Create(
					p,
					TweenInfo.new(CombatVfx.CLEAR_LIFE, Enum.EasingStyle.Quad),
					{ Size = Vector3.new(0.1, 30, 30), Transparency = 1 }
				)
				:Play()
		end)
		game:GetService("Debris"):AddItem(p, CombatVfx.CLEAR_LIFE)
		return p
	end)
	if ok then
		return part
	end
	return nil
end

-- VFX-15 (was FTUE-08): gfx_quality=low keeps VFX-02 hit flash, VFX-05 bolt
-- (styleBolt, visible without trail), VFX-07 shield window and VFX-14 wave
-- clear ring. Only decoration (trail, particle bursts) turns off via
-- allowsDecoration(); every vfx_* event is emitted at any quality.

function CombatVfx.setRangeDebug(on: boolean)
	CombatVfx.rangeDebug = on == true
end

-- Thin ground cylinder; only draws when rangeDebug is on. Records nothing otherwise.
function CombatVfx.rangeRing(parent: any, pos: any, radius: number): any?
	if CombatVfx.rangeDebug ~= true then
		return nil
	end
	CombatVfx.emit("vfx_range_ring", { pos = pos, radius = radius })
	if not CombatVfx.available() or parent == nil or pos == nil then
		return nil
	end
	local ok, part = pcall(function()
		local p = Instance.new("Part")
		p.Name = "RangeRing"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.05, radius * 2, radius * 2)
		p.Color = Color3.fromRGB(255, 255, 255)
		p.Transparency = 0.85
		p.CFrame = CFrame.new(pos.X, 0.1, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = parent
		game:GetService("Debris"):AddItem(p, 6)
		return p
	end)
	if ok then
		return part
	end
	return nil
end

-- VFX-06: AOE/landing mark. Contrast-colored neon ring so it is not ground-camouflaged.
function CombatVfx.landingRing(parent: any, pos: any, color: any?): any?
	CombatVfx.emit("vfx_landing_ring", { pos = pos, impact = true })
	if not CombatVfx.available() or parent == nil then
		return nil
	end
	local ok, part = pcall(function()
		local base = color or Color3.new(1, 1, 1)
		local r, g, b = CombatVfx.contrastRGB(base.R, base.G, base.B)
		local out = Color3.new(r, g, b)
		local p = Instance.new("Part")
		p.Name = "LandingRing"
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.Neon
		-- Slightly taller/wider than pre-C7 so the mark reads on grass (VFX-06).
		p.Size = Vector3.new(0.22, 5.2, 5.2)
		p.Color = out
		p.Transparency = 0.35
		p.CFrame = CFrame.new(pos.X, 0.25, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
		p.Parent = parent
		game:GetService("Debris"):AddItem(p, CombatVfx.RING_LIFE)
		return p
	end)
	if ok then
		return part
	end
	return nil
end

-- VFX-07/08: protection window. One persistent foot ring per `state` (session);
-- open creates it, pulse flashes it (never a second ring), close removes it.
function CombatVfx.shieldWindow(parent: any, pos: any, phase: string, state: any?): any?
	CombatVfx.emit("vfx_shield_window", { phase = phase, pos = pos })
	if state == nil then
		state = {}
	end
	local st: any = state
	if not CombatVfx.available() then
		return nil
	end
	if phase == "close" then
		local ring = st.shieldRing
		st.shieldRing = nil
		if ring ~= nil then
			pcall(function()
				ring.Transparency = 1
				game:GetService("Debris"):AddItem(ring, 0.1)
			end)
		end
		return nil
	end
	if parent == nil then
		return nil
	end
	if phase == "open" then
		if st.shieldRing ~= nil then
			return st.shieldRing
		end
		CombatVfx.shieldBubble(parent, pos + Vector3.new(0, 3, 0), true)
		local ok, ring = pcall(function()
			local p = Instance.new("Part")
			p.Name = "ShieldWindowRing"
			p.Shape = Enum.PartType.Cylinder
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.Neon
			p.Size = Vector3.new(0.2, 14, 14)
			p.Color = shieldColor()
			p.Transparency = 0.45
			p.CFrame = CFrame.new(pos.X, 0.25, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
			p.Parent = parent
			game:GetService("Debris"):AddItem(p, 30) -- safety net; close removes it sooner
			return p
		end)
		if ok then
			st.shieldRing = ring
			return ring
		end
		return nil
	end
	-- pulse: reuse the open ring if any, otherwise a faint one-off bubble
	local ring = st.shieldRing
	if ring ~= nil then
		pcall(function()
			ring.Transparency = 0.15
			task.delay(0.12, function()
				if ring.Parent ~= nil then
					ring.Transparency = 0.45
				end
			end)
		end)
		return ring
	end
	return CombatVfx.shieldBubble(parent, pos + Vector3.new(0, 3, 0), false)
end

-- BR-01 (VFX-11): Boss warning. Banner is client-side; this records the fact.
function CombatVfx.bossWarn(parent: any, payload: any?)
	CombatVfx.emit("vfx_boss_warn", payload or {})
end

-- VFX-12: elite marker (not for Boss). Outline + halo ring + gold tint so elites
-- read apart from normal enemies at range. Event is always recorded.
function CombatVfx.eliteMarker(part: any, opts: any?): any?
	CombatVfx.emit("vfx_elite_marker", { elite = true, halo = true, outline = true })
	if not CombatVfx.available() or part == nil then
		return nil
	end
	local gold = Color3.fromRGB(255, 190, 40)
	pcall(function()
		part:SetAttribute("IsEliteMarker", true)
	end)
	pcall(function()
		local base = part.Color
		part.Color = base:Lerp(Color3.fromRGB(190, 120, 255), 0.35):Lerp(gold, 0.25)
	end)
	pcall(function()
		local hl = Instance.new("Highlight")
		hl.Name = "EliteOutline"
		hl.OutlineColor = gold
		hl.OutlineTransparency = 0
		hl.FillColor = Color3.fromRGB(40, 10, 60)
		hl.FillTransparency = 0.6
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Adornee = part
		hl.Parent = part
	end)
	local halo: any = nil
	pcall(function()
		local size = part.Size
		local d = math.max(size.X, size.Z) * 1.5
		local ring = Instance.new("Part")
		ring.Name = "EliteHalo"
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Color = gold
		ring.Transparency = 0.35
		ring.Anchored = false
		ring.Massless = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Size = Vector3.new(0.2, d, d)
		-- Local offset under the body; Weld keeps it glued when Position is set.
		ring.CFrame = part.CFrame * CFrame.new(0, -size.Y / 2 + 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = part
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = ring
		weld.Parent = ring
		halo = ring
	end)
	return halo
end

-- BR-04/05 (VFX-18): ground markers on the same cells the hit uses. Shape (flat
-- square tiles) plus a skill-name event, so it is not color-only.
function CombatVfx.bossTelegraph(parent: any, cells: { any }, skillName: string?, origin: any?, duration: number?)
	CombatVfx.emit("vfx_boss_telegraph", { cells = cells, skillName = skillName, count = #cells })
	if not CombatVfx.available() or parent == nil then
		return
	end
	pcall(function()
		local life = duration or 0.9
		for _, c in cells do
			local p = Instance.new("Part")
			p.Name = "BossTelegraph"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.Neon
			p.Size = Vector3.new(1.8, 0.15, 1.8)
			p.Color = Color3.fromRGB(255, 140, 40)
			p.Transparency = 0.45
			local base = origin or Vector3.zero
			p.Position = base + Vector3.new(c.x, 0.2, c.z)
			p.Parent = parent
			game:GetService("Debris"):AddItem(p, life)
		end
	end)
end

-- BR-06: skill landed. Pair with damageNumber / hurt for who was hit.
function CombatVfx.bossSkillHit(parent: any, pos: any?)
	CombatVfx.emit("vfx_boss_skill_hit", { pos = pos })
	if pos ~= nil then
		spawn(parent, pos, 5, hurtColor(), CombatVfx.HURT_LIFE * 2, Enum.PartType.Ball, 0.5, 12)
	end
end

return CombatVfx
