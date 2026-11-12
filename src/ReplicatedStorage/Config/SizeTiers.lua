--!strict
-- E-SIZE-01 pure visual size tiers. Not wired into CombatPipeline / BaseHp.
-- scale != HP; value_mult is sell-price only (大即贵).
-- Daily-egg band count: placeholder ≥3 tiers (60/30/10). Confirm with design
-- whether daily eggs stay at 2 bands.

local list = {
	{
		id = 1,
		display_name = "小",
		display_name_en = "Small",
		weight = 60,
		battle_scale = 0.6,
		display_scale = 0.6,
		-- E-SIZE-VALUE-01: economy only (sell/dismantle). Never HP/DPS/shield/offline.
		value_mult = 0.7,
	},
	{
		id = 2,
		display_name = "中",
		display_name_en = "Medium",
		weight = 30,
		battle_scale = 1.0,
		display_scale = 1.0,
		-- E-SIZE-VALUE-01: economy only (sell/dismantle). Never HP/DPS/shield/offline.
		value_mult = 1.0,
	},
	{
		id = 3,
		display_name = "大",
		display_name_en = "Large",
		weight = 10,
		battle_scale = 1.8,
		display_scale = 1.8,
		-- E-SIZE-VALUE-01: economy only (sell/dismantle). Never HP/DPS/shield/offline.
		value_mult = 1.6,
	},
}

local byId: { [number]: any } = {}
for _, row in list do
	byId[row.id] = row
end

local SizeTiers = {
	schema_version = 1,
	list = list,
	byId = byId,
	-- Mid tier for starter / fuse / combine / legacy pets with no roll.
	DEFAULT_ID = 2,
}

function SizeTiers.rowOf(tierId: number?): any
	if type(tierId) == "number" then
		local row = byId[tierId]
		if row ~= nil then
			return row
		end
	end
	return byId[SizeTiers.DEFAULT_ID]
end

function SizeTiers.valueMultOf(tierId: number?): number
	return SizeTiers.rowOf(tierId).value_mult
end

function SizeTiers.scaleOf(tierId: number?, kind: string): number
	local row = SizeTiers.rowOf(tierId)
	if kind == "display" then
		return row.display_scale
	end
	return row.battle_scale
end

-- Pedestal / battle center height. s=1 → 2.4 (matches prior battle y).
function SizeTiers.centerY(scale: number): number
	return 0.65 + 1.75 * scale
end

function SizeTiers.nameplateStuds(scale: number): number
	return 2.6 * scale
end

function SizeTiers.battleSize(scale: number): (number, number, number)
	return 3 * scale, 3.5 * scale, 3 * scale
end

function SizeTiers.displaySize(scale: number): (number, number, number)
	return 3 * scale, 3.2 * scale, 3 * scale
end

-- VFX-09/10: hit feedback sizing. Purely visual readability; never feeds HP/DPS/economy.
-- Number float above the model center: small bodies do not float away, large do not clip the top.
function SizeTiers.hitFloatY(scale: number): number
	return 1.1 + 1.2 * scale
end

-- Hit flash ball diameter; floor keeps the 0.6 tier readable.
function SizeTiers.hitFlashSize(scale: number): number
	return math.max(1.0, 1.4 * scale)
end

-- Anchor payload for a hit on `part` (anything with .Position) or `fallbackPos`.
-- Returns plain data so it also works under Lune.
function SizeTiers.anchorFromPart(part: any?, fallbackPos: any?, scale: number?): any
	local pos = fallbackPos
	if part ~= nil then
		local ok, p = pcall(function()
			return part.Position
		end)
		if ok and p ~= nil then
			pos = p
		end
	end
	local s = scale or 1
	return { pos = pos, scale = s, floatY = SizeTiers.hitFloatY(s), flashSize = SizeTiers.hitFlashSize(s) }
end

return SizeTiers
