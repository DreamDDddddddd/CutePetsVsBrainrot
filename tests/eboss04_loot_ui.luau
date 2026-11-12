--!strict
-- E-BOSS-04 loot settlement UI: pure logic + fake GUI.
local BR = require("../src/ReplicatedStorage/Shared/BossReadable")

local function fail(m: string)
	error(m, 2)
end

local cells = BR.buildLootCells(nil, 2)
if #cells ~= 9 then
	fail("cells len")
end
local hl = 0
for _, c in cells do
	if c.highlighted then
		hl += 1
	end
end
if hl ~= 2 then
	fail("highlight count " .. hl)
end
if cells[9].label ~= "空" then
	fail("empty label")
end

local grants = { { kind = "coin" }, { kind = "egg_token" }, { kind = "item" }, { kind = "capture" } }
local cards = { { id = "a", display_name = "火球" }, { id = "b", display_name = "冰盾", detail = "说明" } }
local pub = BR.buildDrawPublic(cards, "Showing", grants)
if pub.lootTitle ~= "精英掉落" or #pub.skillSlots ~= 2 or #pub.lootCells ~= 9 then
	fail("public shape")
end
if pub.lootCells[1].label ~= "金币" or pub.lootCells[2].label ~= "蛋币" or pub.lootCells[4].label ~= "碎片" then
	fail("grant labels")
end
if pub.skillSlots[1].detail ~= "本局有效·占位" or pub.skillSlots[2].detail ~= "说明" then
	fail("slot detail")
end

local function ser(v: any): string
	if type(v) ~= "table" then
		return tostring(v)
	end
	local out = {}
	for k, x in v do
		table.insert(out, tostring(k) .. "=" .. ser(x))
	end
	return table.concat(out, ",")
end
if string.find(ser(pub), "温压", 1, true) then
	fail("forbidden name")
end

-- applyDrawShell + applyLootPanel
local cellGuis: { any } = {}
for i = 1, 9 do
	cellGuis[i] = { Text = "", BackgroundColor3 = 0 }
end
local shell: any = {
	Visible = false,
	SkillPanel = { Text = "" },
	LootGrid = { Title = { Text = "" }, Cells = cellGuis },
}
local body: any = { Text = "" }
BR.applyDrawShell(shell, body, pub)
if not shell.Visible then
	fail("not visible")
end
if string.find(body.Text, "精英掉落", 1, true) == nil then
	fail("body text")
end
if string.find(shell.SkillPanel.Text, "已抽中技能", 1, true) == nil then
	fail("skill panel")
end
if cellGuis[1].BackgroundColor3 == cellGuis[3].BackgroundColor3 or cellGuis[1].Text ~= "金币" then
	fail("cell fill")
end
if cellGuis[2].BackgroundColor3 ~= cellGuis[1].BackgroundColor3 then
	fail("2 highlighted")
end

-- dismiss => Hidden
local d = BR.dismissDraw(pub)
BR.applyDrawShell(shell, body, d)
if d.drawUiState ~= "Hidden" or shell.Visible or d.lootCells ~= nil then
	fail("dismiss")
end

-- reset
local p: any = { drawUiState = "Showing", drawShell = pub, lootPanel = pub }
BR.applyRunReset(p)
if p.drawShell ~= nil or p.lootPanel ~= nil or p.drawUiState ~= "Hidden" then
	fail("reset")
end

-- cycle
local st = "Opening"
local seen = { st }
while st ~= "Hidden" do
	st = BR.nextDrawState(st)
	table.insert(seen, st)
end
if table.concat(seen, ">") ~= "Opening>Showing>Chosen>Closing>Hidden" then
	fail("cycle")
end

print("eboss04_loot_ui PASS")
