local V = require("../src/ReplicatedStorage/Shared/CombatVfx")
for _, n in
	{
		"hit",
		"hurt",
		"shieldBubble",
		"damageNumber",
		"projectileTrail",
		"shieldWindow",
		"landingRing",
		"emit",
		"setGfxQuality",
		"noteAttackVisual",
		"bossWarn",
		"bossTelegraph",
		"bossSkillHit",
		"eliteMarker",
	}
do
	assert(type((V :: any)[n]) == "function", n)
end
assert(type(V.lastEvents) == "table" and V.gfxQuality == "med", "check")
assert(V.available() == false, "check")
assert(V.hit({}, nil) == nil and V.hurt({}, nil) == nil and V.shieldBubble({}, nil, true) == nil, "check")
assert(V.damageNumber({}, nil, 5) == nil and V.projectileTrail({}, nil, 2) == nil, "check")
assert(V.landingRing({}, nil) == nil, "check")
for _, ph in { "open", "pulse", "close" } do
	assert(V.shieldWindow({}, nil, ph, {}) == nil, "check")
end
V.setGfxQuality("low")
assert(V.gfxQuality == "low", "check")
V.setGfxQuality("bogus")
assert(V.gfxQuality == "low", "check")
V.setGfxQuality("med")

-- no silent HP loss: every deduction pairs with an event
V.clearEvents()
local hp = 10
for _, amt in { 3, 2 } do
	hp -= amt
	V.damageNumber({}, nil, amt)
end
assert(V.countEvents("vfx_damage_number") == 2 and hp == 5, "check")
V.hit({}, nil)
assert(V.firstAttackVisualAt ~= nil, "check")

-- C7: melee swing, bolt style, range debug
for _, n in { "meleeSwing", "styleBolt", "contrastRGB", "groundContrast", "setRangeDebug", "rangeRing" } do
	assert(type((V :: any)[n]) == "function", n)
end
V.clearEvents()
assert(V.meleeSwing({}, nil, nil) == nil, "check")
assert(V.countEvents("vfx_melee_swing") == 1 and V.firstAttackVisualAt ~= nil, "check")
assert(V.styleBolt({}, nil, 2) == nil and V.countEvents("vfx_bolt_style") == 1, "check")

-- contrast helper: neon-bright and away from grass green
for _, c in { { 0.2, 0.8, 0.2 }, { 0.5, 0.6, 0.4 }, { 0.9, 0.3, 0.1 }, { 0.3, 0.3, 0.9 } } do
	local r, g, b = V.contrastRGB(c[1], c[2], c[3])
	assert(math.max(r, g, b) >= 0.99, "brightness")
	assert(r >= 0 and g >= 0 and b >= 0 and r <= 1 and g <= 1 and b <= 1, "check")
	assert(V.groundContrast(r, g, b) > 0.25, "ground contrast")
end
assert(V.BOLT_THICKNESS > 0.35, "check")

-- rangeDebug off by default and silent
assert(V.rangeDebug == false, "check")
V.clearEvents()
assert(V.rangeRing({}, nil, 5) == nil and V.countEvents("vfx_range_ring") == 0, "check")
V.setRangeDebug(true)
assert(V.rangeDebug == true and V.rangeRing({}, nil, 5) == nil and V.countEvents("vfx_range_ring") == 1, "check")
V.setRangeDebug(false)
assert(V.rangeDebug == false, "check")

-- every HP loss pairs with a damage event + (hit | meleeSwing | projectileTrail)
V.clearEvents()
local hp2 = 20
for i, kind in { "melee", "ranged", "headless" } do
	hp2 -= 3
	V.damageNumber({}, nil, 3)
	if kind == "melee" then
		V.meleeSwing({}, nil)
		V.hit({}, nil)
	elseif kind == "ranged" then
		V.projectileTrail(nil, nil, 2)
		V.hit({}, nil)
	else
		V.hit({}, nil)
	end
	assert(V.countEvents("vfx_damage_number") == i, "check")
end
assert(hp2 == 11, "check")
assert(V.countEvents("vfx_hit") + V.countEvents("vfx_melee_swing") + V.countEvents("vfx_projectile_trail") >= 3, "check")
-- VFX-06: landing ring always emits (headless); pairs with aoe readability
V.clearEvents()
assert(V.landingRing({}, nil, nil) == nil, "check")
assert(V.countEvents("vfx_landing_ring") == 1, "check")
assert(V.RING_LIFE >= 0.35, "check")

-- FTUE-09/10: death + waveClear emit
V.clearEvents()
assert(V.death({}, nil, false) == nil and V.death({}, nil, true) == nil, "check")
assert(V.countEvents("vfx_death") == 2, "check")
assert(V.waveClear({}, nil) == nil and V.countEvents("vfx_wave_clear") == 1, "check")
-- FTUE-07: at max_active, events still emit
V.clearEvents()
V.activeCount = V.MAX_ACTIVE
V.hit({}, nil)
V.death({}, nil)
V.waveClear({}, nil)
assert(V.countEvents("vfx_hit") == 1 and V.countEvents("vfx_death") == 1 and V.countEvents("vfx_wave_clear") == 1, "check")
V.activeCount = 0
-- VFX-15: low quality keeps essentials (VFX-02/05/07/14); decoration off
assert(type(V.allowsDecoration) == "function", "check")
V.setGfxQuality("low")
assert(V.allowsDecoration() == false, "check")
V.clearEvents()
V.hit({}, nil)
V.styleBolt(nil, nil, 2)
V.projectileTrail(nil, nil, 2)
V.shieldWindow({}, nil, "open", {})
V.death({}, nil)
V.waveClear({}, nil)
for _, n in { "vfx_hit", "vfx_bolt_style", "vfx_projectile_trail", "vfx_shield_window", "vfx_death", "vfx_wave_clear" } do
	assert(V.countEvents(n) == 1, n)
end
V.setGfxQuality("med")
assert(V.allowsDecoration() == true, "check")
V.setGfxQuality("high")
assert(V.allowsDecoration() == true, "check")
V.setGfxQuality("med")

-- VFX-12: elite marker emits even without a DataModel; normal paths do not
V.clearEvents()
V.hit({}, nil)
V.hurt({}, nil)
V.death({}, nil, true)
assert(V.countEvents("vfx_elite_marker") == 0, "check")
assert(V.eliteMarker(nil) == nil and V.eliteMarker({}, nil) == nil, "check")
assert(V.countEvents("vfx_elite_marker") == 2, "check")
local ev
for _, e in V.lastEvents do
	if e.name == "vfx_elite_marker" then
		ev = e
	end
end
assert(ev ~= nil and ev.payload.elite == true, "check")

-- VFX-09/10: size tiers, anchors, silhouette
do
	local ST = require("../src/ReplicatedStorage/Config/SizeTiers")
	assert(ST.hitFloatY(0.6) < ST.hitFloatY(1.8), "check")
	assert(ST.hitFlashSize(0.6) >= 1.0, "check")
	assert(ST.hitFlashSize(0.6) <= ST.hitFlashSize(1.0) and ST.hitFlashSize(1.0) < ST.hitFlashSize(1.8), "check")
	local a = ST.anchorFromPart(nil, { x = 1, y = 2, z = 3 }, 0.6)
	assert(a.pos.y == 2 and a.scale == 0.6 and a.floatY == ST.hitFloatY(0.6) and a.flashSize == ST.hitFlashSize(0.6), "check")
	local r = V.resolveHitAnchor({ x = 0, y = 4, z = 0 })
	assert(r.scale == 1.0 and r.anchorY == 4, "check")
	assert(V.resolveHitAnchor({ x = 0, y = 4, z = 0 }, 1.8).scale == 1.8, "check")

	for _, q in { "med", "low" } do
		V.setGfxQuality(q)
		V.clearEvents()
		for _, s in { 0.6, 1.0, 1.8 } do
			local pos = { x = 0, y = ST.centerY(s), z = 0 }
			assert(V.hurt({}, pos, s) == nil and V.damageNumber({}, pos, 5, false, s) == nil, "check")
			V.hit({}, pos, nil, s)
		end
		assert(
			V.countEvents("vfx_hurt") == 3 and V.countEvents("vfx_damage_number") == 3 and V.countEvents("vfx_hit") == 3,
			"VFX-15 " .. q
		)
		for _, e in V.lastEvents do
			if e.name == "vfx_hurt" or e.name == "vfx_damage_number" or e.name == "vfx_hit" then
				assert(e.payload.anchorY > 0 and e.payload.anchorY < 20, "check")
				assert(math.abs(e.payload.anchorY - ST.centerY(e.payload.scale)) < 1e-9, "check")
				assert(e.payload.scale == 0.6 or e.payload.scale == 1.0 or e.payload.scale == 1.8, "check")
				if e.name == "vfx_damage_number" then
					assert(e.payload.floatY == ST.hitFloatY(e.payload.scale), "check")
				end
			end
		end
	end
	V.setGfxQuality("med")

	V.clearEvents()
	for _, s in { 0.6, 1.0, 1.8 } do
		V.hurt({}, nil, s)
	end
	local got = {}
	for _, e in V.lastEvents do
		table.insert(got, e.payload.scale)
	end
	assert(got[1] == 0.6 and got[2] == 1.0 and got[3] == 1.8, "check")

	V.clearEvents()
	assert(V.sizeSilhouette(nil, 0.6) == nil and V.sizeSilhouette(nil, 1.8) == nil, "check")
	assert(V.countEvents("vfx_size_silhouette") == 2, "check")
	assert(V.lastEvents[1].payload.silhouette == true and V.lastEvents[2].payload.silhouette == false, "check")
end

print("combat_vfx PASS")
