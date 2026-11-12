--!strict
-- E-GACHA-SHOW-01: read-only weight→% for the egg drawer (client + lune).
-- Never mutates Config. Soft-pity / size-force only change the *displayed* rows.

local EggOdds = {}

EggOdds.SIZE_PITY_FORCE_AT = 14
EggOdds.SIZE_PITY_CEILING = 15
EggOdds.SIZE_LARGE_ID = 3

EggOdds.ODDS_TITLE = "本蛋各结果概率"
EggOdds.SUM_NOTE = "合计可能不等于100%"
EggOdds.DETAILS_TITLE = "说明"
EggOdds.DETAILS_BODY =
	"概率按配置权重换算并舍入。分列：宠物 / 稀有度 / 变体(体型)。稀有保底与体型大档进度各自独立。保底或加成激活时数字会更新。"
EggOdds.ZERO_LABEL = "本蛋不出"
EggOdds.DYNAMIC_NOTE = "概率已更新（含加成）"
EggOdds.SIZE_FULL_NOTE = "大档进度已满，体型概率已更新"
EggOdds.COL_PET = "宠物"
EggOdds.COL_RARITY = "稀有度"
EggOdds.COL_SIZE = "变体(体型)"

-- GST-09 / GS-08 Kids blacklist (compound urgency / promise phrases).
EggOdds.FORBIDDEN = {
	"保证出金",
	"必出稀有",
	"100%必出",
	"再抽必中",
	"马上出货",
	"运气爆棚",
	"快抽",
	"别错过",
	"最后机会",
	"就差一抽",
	"保证",
	"必出",
	"必中",
	"大=肉",
	"更高伤",
}

function EggOdds.sizeProgress(pulls: number): string
	local n = math.clamp(math.floor(pulls), 0, EggOdds.SIZE_PITY_FORCE_AT)
	return string.format("大档进度 %d/%d", n, EggOdds.SIZE_PITY_CEILING)
end

function EggOdds.containsForbidden(text: string): boolean
	for _, bad in EggOdds.FORBIDDEN do
		if string.find(text, bad, 1, true) ~= nil then
			return true
		end
	end
	return false
end

function EggOdds.scanForbidden(texts: { string }): number
	local hits = 0
	for _, text in texts do
		if EggOdds.containsForbidden(text) then
			hits += 1
		end
	end
	return hits
end

-- Mirrors EggService.adjustWeight for display only (client must not require Server).
function EggOdds.adjustWeight(weight: number, rarePlus: boolean, pulls: number, pity: any): number
	if pity == nil or pulls < pity.rare_plus_start then
		return weight
	end
	local span = math.max(1, pity.rare_plus_ceiling - pity.rare_plus_start)
	local t = math.clamp((pulls - pity.rare_plus_start + 1) / span, 0, 1)
	if rarePlus then
		return weight * (1 + t * (pity.rare_plus_boost - 1))
	end
	return weight * (1 - t)
end

local function formatPct(weight: number, total: number): string
	if total <= 0 or weight <= 0 then
		return "0%"
	end
	local pct = (weight / total) * 100
	local rounded = math.floor(pct * 100 + 0.5) / 100
	if rounded == math.floor(rounded) then
		return string.format("%d%%", rounded)
	end
	return string.format("%.2f%%", rounded)
end

export type OddsRow = {
	id: string,
	name: string,
	weight: number,
	pctText: string,
	zero: boolean,
	line: string,
}

local function finishRows(raw: { { id: string, name: string, weight: number } }, hideZero: boolean): { OddsRow }
	local total = 0
	for _, row in raw do
		if row.weight > 0 then
			total += row.weight
		end
	end
	local out: { OddsRow } = {}
	for _, row in raw do
		local zero = row.weight <= 0
		if zero and hideZero then
			continue
		end
		local pctText = if zero then EggOdds.ZERO_LABEL else formatPct(row.weight, total)
		local line = if zero
			then string.format("%s  %s", row.name, EggOdds.ZERO_LABEL)
			else string.format("%s  %s", row.name, pctText)
		table.insert(out, {
			id = row.id,
			name = row.name,
			weight = row.weight,
			pctText = pctText,
			zero = zero,
			line = line,
		})
	end
	return out
end

function EggOdds.petRows(pool: any, pets: any, rarities: any, pityPulls: number): { OddsRow }
	local raw = {}
	local pulls = pityPulls or 0
	for _, entry in pool.entries do
		local pet = pets.byId[entry.pet_id]
		if pet ~= nil and pet.reserved ~= true then
			local rarity = rarities.byId[pet.rarity]
			local rarePlus = rarity ~= nil and rarity.rare_plus == true
			local weight = EggOdds.adjustWeight(entry.weight, rarePlus, pulls, pool.pity)
			table.insert(raw, {
				id = entry.pet_id,
				name = pet.display_name or entry.pet_id,
				weight = weight,
			})
		end
	end
	return finishRows(raw, true)
end

function EggOdds.rarityRows(pool: any, pets: any, rarities: any, pityPulls: number): { OddsRow }
	local bag: { [string]: number } = {}
	local order: { string } = {}
	local pulls = pityPulls or 0
	for _, entry in pool.entries do
		local pet = pets.byId[entry.pet_id]
		if pet ~= nil and pet.reserved ~= true then
			local rarity = rarities.byId[pet.rarity]
			local rarePlus = rarity ~= nil and rarity.rare_plus == true
			local weight = EggOdds.adjustWeight(entry.weight, rarePlus, pulls, pool.pity)
			local key = pet.rarity or "?"
			if bag[key] == nil then
				bag[key] = 0
				table.insert(order, key)
			end
			bag[key] += weight
		end
	end
	local raw = {}
	for _, key in order do
		table.insert(raw, { id = key, name = key, weight = bag[key] })
	end
	return finishRows(raw, true)
end

function EggOdds.qualityRows(pool: any, qualities: any): { OddsRow }
	local raw = {}
	for _, quality in qualities.list do
		local allowed = quality.from_egg == true
		if pool.allows_event_qualities == true and quality.from_event_egg == true then
			allowed = true
		end
		local weight = if allowed then (quality.egg_weight or 0) else 0
		-- Reserved / disabled rows with weight 0 stay out of the live table.
		if quality.enabled == false and weight <= 0 then
			continue
		end
		if weight > 0 or (allowed and quality.egg_weight == 0) then
			table.insert(raw, {
				id = quality.id,
				name = quality.display_name or quality.id,
				weight = weight,
			})
		end
	end
	return finishRows(raw, true)
end

function EggOdds.sizeRows(sizeTiers: any, sizePity: number?): { OddsRow }
	local forced = type(sizePity) == "number" and sizePity >= EggOdds.SIZE_PITY_FORCE_AT
	local raw = {}
	for _, tier in sizeTiers.list do
		local weight = if forced then (if tier.id == EggOdds.SIZE_LARGE_ID then 1 else 0) else (tier.weight or 0)
		table.insert(raw, {
			id = tostring(tier.id),
			name = tier.display_name or tostring(tier.id),
			weight = weight,
		})
	end
	-- When forced, still show non-large as 本蛋不出 so the player sees the override.
	return finishRows(raw, not forced)
end

function EggOdds.poolList(eggPools: any): { { id: string, name: string, cost: number } }
	local out = {}
	for _, pool in eggPools.list do
		if pool.enabled ~= false then
			table.insert(out, {
				id = pool.id,
				name = pool.display_name or pool.id,
				cost = if pool.cost then pool.cost.amount else 0,
			})
		end
	end
	return out
end

function EggOdds.view(bundle: any, poolId: string, pityPulls: number?, sizePity: number?): any
	local pool = bundle.eggPools.byId[poolId] or bundle.eggPools.byId.starter
	local pulls = pityPulls or 0
	local sizePulls = sizePity or 0
	local pets = EggOdds.petRows(pool, bundle.pets, bundle.rarities, pulls)
	local rarities = EggOdds.rarityRows(pool, bundle.pets, bundle.rarities, pulls)
	local qualities = EggOdds.qualityRows(pool, bundle.qualities)
	local sizes = EggOdds.sizeRows(bundle.sizeTiers, sizePulls)
	local rareDynamic = pool.pity ~= nil and pulls >= pool.pity.rare_plus_start
	local sizeForced = sizePulls >= EggOdds.SIZE_PITY_FORCE_AT
	local lines: { string } = {
		EggOdds.ODDS_TITLE,
		EggOdds.COL_PET,
		EggOdds.COL_RARITY,
		EggOdds.COL_SIZE,
		EggOdds.SUM_NOTE,
		EggOdds.DETAILS_TITLE,
		EggOdds.DETAILS_BODY,
		EggOdds.sizeProgress(sizePulls),
	}
	if rareDynamic or sizeForced then
		table.insert(lines, EggOdds.DYNAMIC_NOTE)
	end
	if sizeForced then
		table.insert(lines, EggOdds.SIZE_FULL_NOTE)
	end
	for _, row in pets do
		table.insert(lines, row.line)
	end
	for _, row in rarities do
		table.insert(lines, row.line)
	end
	for _, row in qualities do
		table.insert(lines, row.line)
	end
	for _, row in sizes do
		table.insert(lines, row.line)
	end
	return {
		poolId = pool.id,
		poolName = pool.display_name or pool.id,
		cost = if pool.cost then pool.cost.amount else 0,
		title = EggOdds.ODDS_TITLE,
		petRows = pets,
		rarityRows = rarities,
		qualityRows = qualities,
		sizeRows = sizes,
		sumNote = EggOdds.SUM_NOTE,
		detailsTitle = EggOdds.DETAILS_TITLE,
		detailsBody = EggOdds.DETAILS_BODY,
		sizeBar = EggOdds.sizeProgress(sizePulls),
		sizeForced = sizeForced,
		sizeNote = if sizeForced then EggOdds.SIZE_FULL_NOTE else nil,
		rareDynamic = rareDynamic,
		dynamicNote = if rareDynamic or sizeForced then EggOdds.DYNAMIC_NOTE else nil,
		lines = lines,
		forbiddenHits = EggOdds.scanForbidden(lines),
	}
end

-- GS2-07/08: per-pet 出率来源 for the pets drawer. Pure reuse of EggOdds.view rows (no second weight→% path).
-- One entry per enabled pool that lists the pet; pools are never merged into a total.
EggOdds.CODEX_TITLE = "出率来源"
EggOdds.CODEX_POOL_NOTE = "按蛋池分别计算，不合并"
EggOdds.CODEX_BASE = "基础概率"
EggOdds.CODEX_NOW = "当前概率"
EggOdds.CODEX_NONE = "目前没有蛋池会出这只"

local function findRow(rows: { OddsRow }, id: string): OddsRow?
	for _, row in rows do
		if row.id == id then
			return row
		end
	end
	return nil
end

function EggOdds.codex(bundle: any, petId: string, pityPulls: number?, sizePity: number?): any
	local pet = bundle.pets.byId[petId]
	local rarityId = if pet ~= nil then pet.rarity else nil
	local sources = {}
	local lines: { string } = {}
	for _, info in EggOdds.poolList(bundle.eggPools) do
		local pool = bundle.eggPools.byId[info.id]
		local listed = false
		for _, entry in pool.entries do
			if entry.pet_id == petId and pet ~= nil and pet.reserved ~= true then
				listed = true
			end
		end
		if not listed then
			continue
		end
		local base = EggOdds.view(bundle, info.id, 0, 0)
		local now = EggOdds.view(bundle, info.id, pityPulls, sizePity)
		local baseRow = findRow(base.petRows, petId)
		local nowRow = findRow(now.petRows, petId)
		local baseRarity = if rarityId ~= nil then findRow(base.rarityRows, rarityId) else nil
		local nowRarity = if rarityId ~= nil then findRow(now.rarityRows, rarityId) else nil
		-- Zero under current conditions: view hides the row, so say 本蛋不出 instead of inventing a number.
		local nowLine = if nowRow ~= nil
			then nowRow.line
			else string.format("%s  %s", pet.display_name or petId, EggOdds.ZERO_LABEL)
		local source = {
			poolId = info.id,
			poolName = info.name,
			base = baseRow,
			current = nowRow,
			baseRarity = baseRarity,
			currentRarity = nowRarity,
			dynamic = now.dynamicNote ~= nil,
			dynamicNote = now.dynamicNote,
			sizeBar = now.sizeBar,
			currentLine = nowLine,
		}
		table.insert(sources, source)
		table.insert(lines, info.name)
		table.insert(lines, EggOdds.CODEX_BASE .. "  " .. (if baseRow then baseRow.line else nowLine))
		if baseRarity ~= nil then
			table.insert(lines, EggOdds.CODEX_BASE .. "  " .. baseRarity.line)
		end
		if source.dynamic then
			table.insert(lines, EggOdds.CODEX_NOW .. "  " .. nowLine)
			if nowRarity ~= nil then
				table.insert(lines, EggOdds.CODEX_NOW .. "  " .. nowRarity.line)
			end
			table.insert(lines, now.dynamicNote)
			table.insert(lines, now.sizeBar)
		end
	end
	local header = { EggOdds.CODEX_TITLE }
	if #sources == 0 then
		table.insert(header, EggOdds.CODEX_NONE)
	else
		table.insert(header, EggOdds.CODEX_POOL_NOTE)
		table.insert(header, EggOdds.SUM_NOTE)
	end
	local all: { string } = {}
	for _, line in header do
		table.insert(all, line)
	end
	for _, line in lines do
		table.insert(all, line)
	end
	return {
		petId = petId,
		title = EggOdds.CODEX_TITLE,
		sources = sources,
		header = header,
		poolLines = lines,
		lines = all,
		forbiddenHits = EggOdds.scanForbidden(all),
	}
end

return EggOdds
