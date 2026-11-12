--!strict
-- E-GEM-ATK-02: GT-07, GT-14, GT-15, GT-16. Run: lune run tests/gem_atk_02
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local GemTraits = require("../src/ReplicatedStorage/Shared/GemTraits") :: any
local CombatVfx = require("../src/ReplicatedStorage/Shared/CombatVfx") :: any
local CombatPipeline = require("../src/Server/CombatPipeline") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end
local function eq(a: any, b: any, name: string)
	check(name .. " (" .. tostring(a) .. ")", a == b)
end
local function read(path: string): string
	return fs.readFile(path)
end

local gems, morphs, pets, flags = cfg("Gems"), cfg("GemMorphs"), cfg("Pets"), cfg("FeatureFlags")
local traits = gems.traits

-- GT-07 table
for _, key in
	{
		"execute_proc_chance",
		"execute_proc_cd_s",
		"execute_mult",
		"execute_mult_cap",
		"execute_affects_elite",
		"execute_affects_boss",
	}
do
	check("GT-07 key " .. key, traits[key] ~= nil)
end
eq(traits.execute_mult_cap, 10, "GT-07 cap 10")
eq(traits.execute_affects_elite, false, "GT-07 elite off")
eq(traits.execute_affects_boss, false, "GT-07 boss off")
local row = gems.byId.gem_execute
check("GT-07 gem row on", row ~= nil and row.enabled == true and row.slot == "body" and row.flag == "MVP_GEMS")
eq(row.source, "gem", "GT-14 gem source")
check(
	"GT-07 card says elite/boss immune",
	string.find(GemTraits.cardText(row), "对精英和首领无效", 1, true) ~= nil
)

local exec = GemTraits.executeOf({ row }, traits)
check("GT-07 executeOf built", exec ~= nil)
check("GT-07 mult <= cap", exec.mult <= traits.execute_mult_cap and exec.mult > 1)
local wild = GemTraits.executeOf({ { stats = { execute_mult = 99, execute_proc_chance = 1 } } }, traits)
eq(wild.mult, traits.execute_mult_cap, "GT-07 over-cap clamped")
eq(GemTraits.executeOf({}, traits), nil, "GT-07 no gem no exec")

local always = function()
	return 0
end
local never = function()
	return 0.999
end
local grunt = { alive = true, hp = 1000, z = 0 } -- full hp: not a low-hp rule
eq(GemTraits.executeRoll(exec, grunt, 10, never), 1, "GT-07 miss = x1")
eq(GemTraits.executeRoll(exec, grunt, 10, always), exec.mult, "GT-07 proc at full hp")
eq(GemTraits.executeRoll(exec, grunt, 10.1, always), 1, "GT-07 per-enemy cd")
eq(GemTraits.executeRoll(exec, grunt, 10 + exec.cd_s + 0.01, always), exec.mult, "GT-07 cd expires")
eq(GemTraits.executeRoll(exec, { alive = true, isElite = true }, 99, always), 1, "GT-07 elite no proc")
eq(GemTraits.executeRoll(exec, { alive = true, isBoss = true }, 99, always), 1, "GT-07 boss no proc")
local onElite = table.clone(exec)
onElite.affects_elite = true
eq(
	GemTraits.executeRoll(onElite, { alive = true, isElite = true }, 99, always),
	exec.mult,
	"GT-07 elite only via table"
)

-- pipeline: hit.execute only when socketed; crit track unchanged
local function compose(rows: { any }): any
	return CombatPipeline.compose({
		pet = pets.byId.pet_02,
		instance = { quality_mutation = "Normal", element_mutation = "fire", sockets = {}, equip_slots = {}, level = 1 },
		gems = rows,
		morphsById = morphs.byId,
		qualitiesById = cfg("Qualities").byId,
		elements = cfg("Elements"),
		cosmeticsById = cfg("Cosmetics").byId,
		fusionsById = cfg("Fusions").byId,
		gemSets = cfg("GemSets"),
		gemTraits = traits,
		flags = flags,
		constants = constants,
		targetElement = "grass",
		rogue = {},
		codex_bonus = 0,
	})
end
local base, withExec = compose({}), compose({ row })
eq(base.hit.execute, nil, "GT-07 default none")
check("GT-07 socket reaches hit", withExec.hit.execute ~= nil)
eq(withExec.damage, base.damage, "GT-07 base damage not changed (separate segment)")
eq(constants.CRIT_BONUS, 0.5, "GT-16 CRIT_BONUS unchanged")

-- emit not silent + wiring
local wr = read("src/Server/WaveRunner.lua")
check("GT-07 WaveRunner rolls execute", string.find(wr, "GemTraits.executeRoll", 1, true) ~= nil)
check("GT-07 WaveRunner emits", string.find(wr, '"vfx_execute"', 1, true) ~= nil)
check("GT-07 First sort unchanged", string.find(wr, "return a.enemy.z > b.enemy.z", 1, true) ~= nil)
check("GT-16 execute kind wired", string.find(wr, 'floatKind = "execute"', 1, true) ~= nil)
check("GT-16 crit wiring kept", string.find(wr, 'floatKind = "crit"', 1, true) ~= nil)

-- GT-16 float styles
local es, cs = CombatVfx.FLOAT_STYLE.execute, CombatVfx.FLOAT_STYLE.crit
check("GT-16 execute style exists", es ~= nil)
check("GT-16 crit untouched", cs.rgb[1] == 255 and cs.rgb[2] == 120 and cs.rgb[3] == 220 and cs.prefix == "!")
check("GT-16 distinct color", es.rgb[1] ~= cs.rgb[1] or es.rgb[2] ~= cs.rgb[2] or es.rgb[3] ~= cs.rgb[3])
check("GT-16 distinct prefix", es.prefix ~= cs.prefix)
CombatVfx.clearEvents()
CombatVfx.setGfxQuality("low")
CombatVfx.damageNumber(nil, nil, 30, false, 1, "execute")
local ev = CombatVfx.lastEvents[#CombatVfx.lastEvents]
check(
	"GT-16 low gfx still floats",
	ev ~= nil and ev.name == "vfx_damage_number" and ev.payload.kind == "execute" and ev.payload.low == true
)
CombatVfx.setGfxQuality("med")

-- GT-14 cosmetics: comments only, flag stays off
local cos = read("src/ReplicatedStorage/Config/Cosmetics.lua")
check("GT-14 source=equip note", string.find(cos, "source=equip", 1, true) ~= nil)
check("GT-14 source=gem note", string.find(cos, "source=gem", 1, true) ~= nil)
eq(flags.MVP_COSMETIC_STATS, false, "GT-14 cosmetic stats flag off")
eq(flags.MVP_COSMETICS, false, "GT-14 cosmetics flag off")
eq(cfg("Cosmetics").byId.cos_straw_hat.stat_tiny.atk_percent, 0.02, "GT-14 hat value untouched")
eq(cfg("Cosmetics").byId.cos_cape_plain.stat_tiny.atk_percent, 0.01, "GT-14 cape value untouched")

-- GT-15 not on shelf
for _, id in { "gem_boss_orange", "gem_elite_amp" } do
	local g = gems.byId[id]
	check("GT-15 " .. id .. " not enabled", g == nil or g.enabled == false)
end
local clientText = ""
for _, name in fs.readDir("src/Client") do
	clientText ..= read("src/Client/" .. name)
end
for _, bad in
	{
		"gem_boss_orange",
		"gem_elite_amp",
		"优先打",
		"优先首领",
		"优先Boss",
		"切换索敌",
		"targetMode",
		"pickTarget",
	}
do
	check("GT-15 client lacks " .. bad, string.find(clientText, bad, 1, true) == nil)
end
for _, gem in gems.list do
	local text = GemTraits.cardText(gem)
	for _, bad in { "优先", "残血", "索敌", "切换" } do
		check("GT-15 card " .. gem.id .. " no " .. bad, string.find(text, bad, 1, true) == nil)
	end
end

-- negative scans
for _, path in
	{
		"src/Server/WaveRunner.lua",
		"src/Server/CombatPipeline.lua",
		"src/ReplicatedStorage/Shared/GemTraits.lua",
		"src/ReplicatedStorage/Config/Gems.lua",
	}
do
	local src = read(path)
	for _, bad in { "pickTarget", "targetMode", "unselectable = true", "beginWave(maxHp" } do
		check("neg " .. path .. " no " .. bad, string.find(src, bad, 1, true) == nil)
	end
end
local wrCount = select(2, string.gsub(wr, "GemTraits.warpRoll", ""))
eq(wrCount, 1, "neg single warp site (no second displacement)")
eq(cfg("Gems").byId.gem_warp.stats.warp_push_studs, 6, "01 warp value untouched")
eq(traits.warp_proc_chance, 0.15, "01 warp chance untouched")
check(
	"neg beginWave still no refill",
	string.find(read("src/ReplicatedStorage/Shared/BaseHp.lua"), "return currentHp", 1, true) ~= nil
)

-- w1-5 freeze
local waves = read("src/ReplicatedStorage/Config/Waves.lua")
eq(#waves, 2339, "Waves.lua bytes")
eq(string.sub(serde.hash("sha256", waves), 1, 16), "58c18e3a165f9be6", "Waves.lua sha prefix")

if failed > 0 then
	print("gem_atk_02 FAIL count=" .. tostring(failed))
	error("gem_atk_02 failed: " .. tostring(failed))
end
print("gem_atk_02 ok")
