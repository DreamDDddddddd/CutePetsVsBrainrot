local V = require("../src/ReplicatedStorage/Shared/CombatVfx")

local clock = 0
V._now = function()
	return clock
end
local function reset()
	V.resetFloats()
	V.clearEvents()
	clock = 0
end
local function pos(i: number)
	return { x = i * 10, y = 0, z = 0 }
end
local function lastFloatEvents(): { any }
	local out = {}
	for _, e in V.lastEvents do
		if e.name == "vfx_damage_number" then
			table.insert(out, e.payload)
		end
	end
	return out
end

-- CM-01: separate tracks, constants
assert(V.FLOAT_CAP_M == 12 and V.MAX_ACTIVE == 24, "M=12 N=24")
assert(V.FLOAT_OVERFLOW == "merge_then_drop_oldest" and V.FLOAT_MERGE_WINDOW_S == 0.15, "overflow policy")
reset()
V.activeCount = 0
for _ = 1, 12 do
	V.damageNumber({}, nil, 5, false, nil, "normal")
	clock += 0.2
end
assert(V.activeCount == 0, "floats never touch reserve/activeCount")
V.activeCount = V.MAX_ACTIVE
V.clearEvents()
V.damageNumber({}, nil, 5, false, nil, "crit")
assert(V.countEvents("vfx_damage_number") == 1, "decor N full does not block floats")
V.activeCount = 0

-- CM-02/03: peak <= 12, overflow is observable
reset()
for i = 1, 30 do
	V.damageNumber({}, pos(i), 3, false, nil, "normal")
	assert(V.floatCount() <= 12, "check")
end
assert(V.floatStats.peak == 12 and V.floatCount() == 12, "check")
assert(V.countEvents("vfx_damage_number") == 30, "every number still emits")
assert(V.countEvents("vfx_float_overflow") == 18, "overflow recorded, not silent")

-- CM-04/10: styles distinguishable, low keeps crit
local n, c, k = V.floatStyle("normal"), V.floatStyle("crit"), V.floatStyle("kill")
assert(c.scale_mult == 1.35 and k.scale_mult == 1.2 and n.scale_mult == 1.0, "check")
assert(c.rgb[1] ~= n.rgb[1] or c.rgb[2] ~= n.rgb[2] or c.rgb[3] ~= n.rgb[3], "check")
reset()
V.setGfxQuality("low")
V.damageNumber({}, nil, 9, false, nil, "crit")
local ev = lastFloatEvents()[1]
assert(ev.kind == "crit" and ev.scaleMult == 1.35 and ev.low == true and ev.float == "spawn", "check")
assert(V.floatCount() == 1, "check")
V.setGfxQuality("med")

-- CM-05/06: full of normals -> kill and crit survive
reset()
for i = 1, 12 do
	V.damageNumber({}, pos(i), 3, false, nil, "normal")
end
V.damageNumber({}, pos(50), 99, false, nil, "kill")
V.damageNumber({}, pos(51), 99, false, nil, "crit")
assert(V.floatCount() == 12, "check")
assert(V.floatStats.evicted == 2 and V.floatStats.dropped_new == 0, "check")
-- full of crit: normal/decor new are dropped, newest crit evicts oldest crit
reset()
for i = 1, 12 do
	V.damageNumber({}, pos(i), 3, false, nil, "crit")
end
V.damageNumber({}, pos(60), 1, false, nil, "normal")
V.damageNumber({}, pos(61), 1, false, nil, "decor")
assert(V.floatStats.dropped_new == 2 and V.floatCount() == 12, "check")
V.damageNumber({}, pos(62), 7, false, nil, "crit")
assert(V.floatStats.evicted == 1, "check")
-- decor never evicts higher
reset()
for i = 1, 12 do
	V.damageNumber({}, pos(i), 3, false, nil, "normal")
end
V.damageNumber({}, pos(70), 1, false, nil, "decor")
assert(V.floatStats.dropped_new == 1 and V.floatStats.evicted == 0, "check")

-- CM-07/08: same inputs -> same event sequence/amounts irrespective of cap pressure
local function run(count: number): { number }
	reset()
	local amts = {}
	local hp = 1000
	for i = 1, count do
		hp -= i
		V.damageNumber({}, pos(i), i, false, nil, if i % 5 == 0 then "crit" else "normal")
	end
	for _, p in lastFloatEvents() do
		table.insert(amts, p.amount)
	end
	table.insert(amts, hp)
	return amts
end
local a = run(12)
local b = run(30)
for i = 1, 12 do
	assert(a[i] == b[i], "amounts unchanged by overflow")
end
assert(#b == 31 and b[31] == 1000 - 465, "all 30 emitted, hp math untouched")

-- CM-12: merge within window keeps crit marker; outside window does not merge
reset()
for i = 1, 12 do
	V.damageNumber({}, pos(i), 3, false, nil, "normal")
end
V.damageNumber({}, pos(12), 10, false, nil, "crit") -- same target as newest, inside window
assert(V.floatStats.merged == 1 and V.floatCount() == 12 and V.floatStats.evicted == 0, "check")
clock += 0.5
V.floatCount()
assert(V.floatCount() == 12, "life 1.2s not yet elapsed")
V.damageNumber({}, pos(12), 10, false, nil, "normal") -- window passed -> no merge
assert(V.floatStats.merged == 1, "check")

-- expiry frees the track
clock += 2
assert(V.floatCount() == 0, "check")

-- unknown kind falls back to normal; legacy 5-arg call works
reset()
V.damageNumber({}, nil, 4, false, 1.0, "bogus")
V.damageNumber({}, nil, 4)
assert(lastFloatEvents()[1].kind == "normal" and lastFloatEvents()[2].kind == "normal", "check")
reset()
print("crit_m12_float PASS")
