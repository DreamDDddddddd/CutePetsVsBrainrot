--!strict
-- BR-01..11 readable Boss skill shell: pure logic + optional GUI apply.
-- No top-level DataModel use, so Lune tests can require it.

local BossReadable = {}

BossReadable.WARN_DURATION = 1.2 -- placeholder, not Studio-tuned
BossReadable.TELEGRAPH_DURATION = 0.9 -- placeholder, must stay perceptible
BossReadable.SKILL_CD_START = 3
BossReadable.SKILL_CD = 6
BossReadable.CELL_SIZE = 2
BossReadable.DEFAULT_RADIUS = 6
BossReadable.bossWarnText = "Boss 来袭！"
BossReadable.skillName = "重踏"
BossReadable.runScopeTag = "本局有效"
BossReadable.LOOT_COLS = 3
BossReadable.LOOT_ROWS = 3
BossReadable.LOOT_TITLE = "精英掉落"
BossReadable.SKILL_SLOT_PREFIX = "占位技能槽"
BossReadable.SKILL_TITLE = "已抽中技能"
BossReadable.LOOT_HI_COLOR = if (Color3 :: any) ~= nil then (Color3 :: any).fromRGB(230, 180, 40) else "hi"
BossReadable.LOOT_LO_COLOR = if (Color3 :: any) ~= nil then (Color3 :: any).fromRGB(60, 50, 90) else "lo"

local NEXT_STATE: { [string]: string } = {
	Hidden = "Hidden",
	Opening = "Showing",
	Showing = "Chosen",
	Chosen = "Closing",
	Closing = "Hidden",
}

-- BR-02: wave<minWave never warns; boss cadence is every 5 waves from minWave.
function BossReadable.shouldWarn(waveIndex: number | boolean, minWave: number?): boolean
	if type(waveIndex) == "boolean" then
		return waveIndex
	end
	local min = minWave or 5
	return waveIndex >= min and (waveIndex - min) % 5 == 0
end

-- BR-05: discrete cells (cell centers) inside a circle around the boss xz.
function BossReadable.telegraphCells(bossX: number, bossZ: number, radiusStuds: number?): { { x: number, z: number } }
	local radius = radiusStuds or BossReadable.DEFAULT_RADIUS
	local size = BossReadable.CELL_SIZE
	local steps = math.floor(radius / size)
	local cells = {}
	for ix = -steps, steps do
		for iz = -steps, steps do
			local dx, dz = ix * size, iz * size
			if dx * dx + dz * dz <= radius * radius then
				table.insert(cells, { x = bossX + dx, z = bossZ + dz })
			end
		end
	end
	return cells
end

-- Same cells drive both the marker and the hit test.
function BossReadable.cellContains(
	cells: { { x: number, z: number } },
	x: number,
	z: number,
	cellSize: number?
): boolean
	local half = (cellSize or BossReadable.CELL_SIZE) / 2
	for _, c in cells do
		if math.abs(x - c.x) <= half and math.abs(z - c.z) <= half then
			return true
		end
	end
	return false
end

-- BR-04/05: public payload for the client banner; cells are the hit-test cells.
function BossReadable.buildTelegraphPublic(bossX: number, bossZ: number, skillName: string?): any
	return {
		skillNameText = skillName or BossReadable.skillName,
		telegraphCells = BossReadable.telegraphCells(bossX, bossZ),
		skillTelegraphDuration = BossReadable.TELEGRAPH_DURATION,
		telegraphShape = "disk_cells",
	}
end

function BossReadable.nextDrawState(current: string): string
	return NEXT_STATE[current] or "Hidden"
end

local LOOT_LABEL: { [string]: string } = {
	coin = "金币",
	egg_token = "蛋币",
	item = "掉落",
	capture = "碎片",
}

-- E-BOSS-04: fixed 3x3 neutral-placeholder grid; first `highlightCount` cells highlighted.
function BossReadable.buildLootCells(grants: { any }?, highlightCount: number?): { any }
	local total = BossReadable.LOOT_COLS * BossReadable.LOOT_ROWS
	local hl = math.clamp(math.floor(highlightCount or 1), 1, total)
	local cells = {}
	for i = 1, total do
		local g = if grants ~= nil then grants[i] else nil
		local kind = if g ~= nil then tostring(g.kind or "item") else "empty"
		local label = if g ~= nil then (LOOT_LABEL[kind] or "掉落") else "空"
		table.insert(cells, { label = label, highlighted = i <= hl, kind = kind })
	end
	return cells
end

function BossReadable.buildDrawPublic(cards: { any }?, phase: string, lootGrants: { any }?): any
	local out: any = { drawUiState = phase, runScopeTag = BossReadable.runScopeTag }
	if phase == "Hidden" then
		out.runScopeTag = nil
		return out
	end
	local names = {}
	local descs = {}
	local slots = {}
	for i, card in cards or {} do
		local name = card.displayName or card.display_name or "?"
		local detail = card.detail or card.desc
		table.insert(names, name)
		table.insert(descs, detail or "")
		table.insert(slots, {
			title = name,
			detail = if detail ~= nil and detail ~= "" then detail else (BossReadable.runScopeTag .. "·占位"),
		})
	end
	out.names = names
	out.count = #names
	out.lootTitle = BossReadable.LOOT_TITLE
	out.skillSlots = slots
	out.lootCells = BossReadable.buildLootCells(lootGrants, math.max(1, #names))
	if #names > 0 and (phase == "Showing" or phase == "Chosen" or phase == "Closing") then
		out.drawResultSkillId = cards and cards[1].id
		out.drawResultDesc = table.concat(descs, " / ")
	end
	return out
end

-- Client dismiss: Hidden payload (no loot/skill fields).
function BossReadable.dismissDraw(_public: any): any
	return BossReadable.buildDrawPublic(nil, "Hidden")
end

-- BR-11: fields a new run / match end must reset on session.public.
BossReadable.DRAW_STEP = 0.8 -- placeholder seconds per phase

function BossReadable.onRunReset(): any
	return {
		drawUiState = "Hidden",
		drawShell = nil,
		lootPanel = nil,
		bossWarn = nil,
		bossSkillGrant = nil,
		bossTelegraph = nil,
		bossMarkerType = nil,
	}
end

-- Pure: remove boss-granted keys from mods (non-boss keys stay). Returns the same table.
function BossReadable.clearBossMods(mods: any, keys: any): any
	if mods == nil or keys == nil then
		return mods
	end
	for k, v in keys do
		-- keys may be an array of names or a set { name = true }
		local name = if type(k) == "number" then v else k
		if type(name) == "string" then
			mods[name] = nil
		end
	end
	return mods
end

-- BR-11: write reset fields into public; with `session` also drop this run's boss-granted mods.
-- Wave start passes only `public` (rogue + boss mods persist across waves).
function BossReadable.applyRunReset(public: any, session: any?): any
	local reset = BossReadable.onRunReset()
	public.drawUiState = reset.drawUiState
	public.drawShell = nil
	public.lootPanel = nil
	public.bossWarn = nil
	public.bossSkillGrant = nil
	public.bossTelegraph = nil
	public.bossMarkerType = nil
	if session ~= nil then
		BossReadable.clearBossMods(session.mods, session.bossSkillGrantKeys)
		session.bossSkillGrantKeys = nil
	end
	return public
end

-- Optional GUI helpers (client only). `gui` is a TextLabel / Frame with a "Text" or child "Body" label.
function BossReadable.applyWarnBanner(gui: any, warn: any)
	gui.Visible = warn ~= nil
	if warn ~= nil then
		gui.Text = "⚠ " .. tostring(warn.text or BossReadable.bossWarnText)
	end
end

function BossReadable.applyTelegraphBanner(gui: any, telegraph: any)
	gui.Visible = telegraph ~= nil
	if telegraph ~= nil then
		gui.Text = "⚠ " .. tostring(telegraph.skillNameText or BossReadable.skillName)
	end
end

-- Pure UI fill: shell.SkillPanel (Body) + shell.LootGrid (Cells[i]); tolerant of missing parts.
function BossReadable.applyLootPanel(shell: any, draw: any)
	if shell == nil or draw == nil then
		return
	end
	local skill = shell.SkillPanel
	if skill ~= nil then
		local lines = { BossReadable.SKILL_TITLE }
		for i, slot in draw.skillSlots or {} do
			table.insert(
				lines,
				string.format("%s%d·%s：%s", BossReadable.SKILL_SLOT_PREFIX, i, slot.title, slot.detail)
			)
		end
		local target = skill.Body or skill
		target.Text = table.concat(lines, "\n")
	end
	local grid = shell.LootGrid
	if grid ~= nil then
		if grid.Title ~= nil then
			grid.Title.Text = draw.lootTitle or BossReadable.LOOT_TITLE
		end
		for i, cell in draw.lootCells or {} do
			local gui = if grid.Cells ~= nil then grid.Cells[i] else nil
			if gui ~= nil then
				gui.Text = cell.label
				gui.BackgroundColor3 = if cell.highlighted
					then BossReadable.LOOT_HI_COLOR
					else BossReadable.LOOT_LO_COLOR
			end
		end
	end
end

function BossReadable.applyDrawShell(gui: any, body: any, draw: any)
	local st = if draw ~= nil then draw.drawUiState else nil
	gui.Visible = st ~= nil and st ~= "Hidden"
	if gui.Visible then
		if body ~= nil then
			local names = if draw.names ~= nil and #draw.names > 0 then table.concat(draw.names, "、") else "…"
			local hl = 0
			for _, c in draw.lootCells or {} do
				if c.highlighted then
					hl += 1
				end
			end
			body.Text = string.format(
				"Boss 技能：%s\n【%s】\n%s 高亮×%d",
				names,
				draw.runScopeTag or BossReadable.runScopeTag,
				draw.lootTitle or BossReadable.LOOT_TITLE,
				hl
			)
		end
		BossReadable.applyLootPanel(gui, draw)
	end
end

return BossReadable
