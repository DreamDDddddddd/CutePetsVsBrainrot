--!strict
-- BR-01..06 (VFX-11 warn, VFX-18 telegraph/hit) tip smoke.
local WaveRunner = require("../src/Server/WaveRunner")
local BossReadable = require("../src/ReplicatedStorage/Shared/BossReadable")
local CombatVfx = require("../src/ReplicatedStorage/Shared/CombatVfx")

local function fail(m: string)
	error(m, 2)
end

-- BR-02: no warn before wave 5; boss cadence warns
for w = 1, 4 do
	if BossReadable.shouldWarn(w, 5) then
		fail("wave " .. w .. " must not warn")
	end
	if WaveRunner.isBossWave(w) then
		fail("wave " .. w .. " must not be boss")
	end
end
if not BossReadable.shouldWarn(5, 5) then
	fail("wave 5 must warn")
end
if not WaveRunner.isBossWave(5) then
	fail("wave 5 must be boss")
end
if not BossReadable.shouldWarn(10, 5) then
	fail("wave 10 must warn")
end
if BossReadable.shouldWarn(6, 5) then
	fail("wave 6 must not warn")
end
-- boolean passthrough
if not BossReadable.shouldWarn(true) or BossReadable.shouldWarn(false) then
	fail("boolean shouldWarn")
end

-- BR-01 helpers present
if type(BossReadable.bossWarnText) ~= "string" or BossReadable.bossWarnText == "" then
	fail("bossWarnText")
end
if type(BossReadable.WARN_DURATION) ~= "number" or BossReadable.WARN_DURATION <= 0 then
	fail("WARN_DURATION")
end
if type(BossReadable.applyWarnBanner) ~= "function" then
	fail("applyWarnBanner")
end

-- CombatVfx.bossWarn always emits (no DataModel)
CombatVfx.clearEvents()
CombatVfx.bossWarn(nil, { text = BossReadable.bossWarnText })
if CombatVfx.countEvents("vfx_boss_warn") ~= 1 then
	fail("vfx_boss_warn missing")
end

-- BR-03 marker type constant used by WaveRunner
local reset = BossReadable.onRunReset()
if reset.bossWarn ~= nil or reset.drawUiState ~= "Hidden" then
	fail("onRunReset")
end

-- applyWarnBanner visibility
local gui: any = { Visible = false, Text = "" }
BossReadable.applyWarnBanner(gui, { text = "Boss 来袭！" })
if gui.Visible ~= true or string.find(gui.Text, "Boss", 1, true) == nil then
	fail("banner show")
end
BossReadable.applyWarnBanner(gui, nil)
if gui.Visible ~= false then
	fail("banner hide")
end

-- BR-09 state machine cycle always reaches Hidden
local st = "Opening"
local seen = { st }
for _ = 1, 6 do
	st = BossReadable.nextDrawState(st)
	table.insert(seen, st)
	if st == "Hidden" then
		break
	end
end
if table.concat(seen, ">") ~= "Opening>Showing>Chosen>Closing>Hidden" then
	fail("draw cycle " .. table.concat(seen, ">"))
end
if BossReadable.nextDrawState("garbage") ~= "Hidden" then
	fail("unknown -> Hidden")
end

-- buildDrawPublic: both name keys, scope tag
local pub = BossReadable.buildDrawPublic(
	{ { id = "a", display_name = "火球" }, { id = "b", displayName = "冰盾" } },
	"Showing"
)
if pub.names[1] ~= "火球" or pub.names[2] ~= "冰盾" or pub.runScopeTag ~= "本局有效" then
	fail("buildDrawPublic names/tag")
end
local hid = BossReadable.buildDrawPublic({ { id = "a", display_name = "火球" } }, "Hidden")
if hid.drawUiState ~= "Hidden" or hid.runScopeTag ~= nil then
	fail("buildDrawPublic hidden")
end

-- applyDrawShell
local frame: any = { Visible = false }
local body: any = { Text = "" }
BossReadable.applyDrawShell(frame, body, pub)
if
	not frame.Visible
	or string.find(body.Text, "本局有效", 1, true) == nil
	or string.find(body.Text, "火球", 1, true) == nil
then
	fail("applyDrawShell show")
end
BossReadable.applyDrawShell(frame, body, hid)
if frame.Visible then
	fail("applyDrawShell hide")
end
BossReadable.applyDrawShell(frame, body, nil)
if frame.Visible then
	fail("applyDrawShell nil")
end
local r2 = BossReadable.onRunReset()
if r2.bossSkillGrant ~= nil or r2.drawUiState ~= "Hidden" then
	fail("onRunReset grant")
end

-- BR-04/05: telegraph public + same-source hit test
local tp = BossReadable.buildTelegraphPublic(4, 40)
if
	tp.skillNameText ~= "重踏"
	or tp.telegraphShape ~= "disk_cells"
	or tp.skillTelegraphDuration ~= BossReadable.TELEGRAPH_DURATION
then
	fail("buildTelegraphPublic fields")
end
if BossReadable.buildTelegraphPublic(0, 0, "X").skillNameText ~= "X" then
	fail("buildTelegraphPublic skillName")
end
if BossReadable.TELEGRAPH_DURATION < 0.5 then
	fail("telegraph not perceptible")
end
if #tp.telegraphCells == 0 then
	fail("telegraphCells empty")
end
if
	not BossReadable.cellContains(tp.telegraphCells, 4, 40) or not BossReadable.cellContains(tp.telegraphCells, 6, 42)
then
	fail("cellContains inside")
end
if
	BossReadable.cellContains(tp.telegraphCells, 4 + BossReadable.DEFAULT_RADIUS + 4, 40)
	or BossReadable.cellContains(tp.telegraphCells, 4, 20)
then
	fail("cellContains outside")
end
local tgui: any = { Visible = false, Text = "" }
BossReadable.applyTelegraphBanner(tgui, tp)
if not tgui.Visible or string.find(tgui.Text, "重踏", 1, true) == nil then
	fail("telegraph banner show")
end
BossReadable.applyTelegraphBanner(tgui, nil)
if tgui.Visible then
	fail("telegraph banner hide")
end
if BossReadable.onRunReset().bossTelegraph ~= nil then
	fail("onRunReset telegraph")
end

-- BR-04/05/06 VFX events
CombatVfx.clearEvents()
CombatVfx.bossTelegraph(nil, tp.telegraphCells, tp.skillNameText, nil, tp.skillTelegraphDuration)
if CombatVfx.countEvents("vfx_boss_telegraph") ~= 1 then
	fail("vfx_boss_telegraph count")
end
CombatVfx.bossSkillHit(nil, nil)
CombatVfx.bossSkillHit(nil, nil)
if CombatVfx.countEvents("vfx_boss_skill_hit") ~= 2 then
	fail("vfx_boss_skill_hit count")
end

-- BR-11: grant -> reset leaves no residue
do
	local r = BossReadable.onRunReset()
	if
		r.drawUiState ~= "Hidden"
		or r.drawShell ~= nil
		or r.bossMarkerType ~= nil
		or r.bossWarn ~= nil
		or r.bossSkillGrant ~= nil
		or r.bossTelegraph ~= nil
	then
		fail("onRunReset fields")
	end
	local public: any = {
		drawUiState = "Showing",
		bossSkillGrant = { count = 1, names = { "火球" } },
		drawShell = { drawUiState = "Showing", names = { "火球" } },
		bossWarn = { text = "x" },
		bossTelegraph = { skillNameText = "x" },
		bossMarkerType = "x",
		status = "fighting",
	}
	local session: any = { mods = { atk = 1, coin_mult = 1.2 }, bossSkillGrantKeys = { atk = true } }
	-- wave start: public only, mods untouched
	local pub2: any = table.clone(public)
	BossReadable.applyRunReset(pub2)
	if pub2.drawUiState ~= "Hidden" or pub2.bossSkillGrant ~= nil or session.mods.atk ~= 1 then
		fail("wave-start reset")
	end
	BossReadable.applyRunReset(public, session)
	if
		public.drawUiState ~= "Hidden"
		or public.bossSkillGrant ~= nil
		or public.drawShell ~= nil
		or public.bossWarn ~= nil
		or public.bossTelegraph ~= nil
		or public.bossMarkerType ~= nil
	then
		fail("public residue")
	end
	if public.status ~= "fighting" then
		fail("status must be untouched")
	end
	if session.mods.atk ~= nil then
		fail("boss mod atk not cleared")
	end
	if session.mods.coin_mult ~= 1.2 then
		fail("non-boss mod must stay")
	end
	if session.bossSkillGrantKeys ~= nil then
		fail("keys not cleared")
	end
	local m = BossReadable.clearBossMods({ a = 1, b = 2 }, { "a" })
	if m.a ~= nil or m.b ~= 2 then
		fail("clearBossMods array")
	end
end

local Constants = require("../src/ReplicatedStorage/Shared/Constants")
if Constants.SQUAD_SIZE ~= 6 then
	fail("SQUAD_SIZE must be 6")
end

print("boss_readable PASS")
