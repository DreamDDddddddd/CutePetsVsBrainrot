--!strict
-- Shield HUD minimum fields (SH-12/13, HUD-01..09). Text/state only.
-- reducePct is session.shieldReduce * 100 (combat already took the max); never recomputed here.
-- No world VFX (shell / ring / flash) lives here; CombatVfx owns VFX-07/08.

local ShieldHud = {}

local lowFxFlag = false

function ShieldHud.setLowFx(value: boolean)
	lowFxFlag = value == true
end

function ShieldHud.getLowFx(): boolean
	return lowFxFlag
end

local function pctOf(value: any): number
	if type(value) ~= "number" then
		return 0
	end
	return math.floor(value * 100 + 0.5)
end

local function seconds(value: any): number
	if type(value) ~= "number" or value < 0 then
		return 0
	end
	return value
end

-- squad is only scanned for cover labels (which pet is the shown source vs covered).
function ShieldHud.buildState(source: any, constants: any, squad: { any }?, lowFxOverride: boolean?): any
	source = source or {}
	constants = constants or {}
	local reducePct = pctOf(source.shieldReduce)
	local reduceActive = reducePct > 0
	local skinMode = source.skinShield == true
	local hasInvuln = source.hasInvuln == true or source.hasInvulnPet == true
	local invulnRemain = seconds(source.invulnLeft)
	local invulnActive = hasInvuln and invulnRemain > 0
	local invulnCdRemain = if hasInvuln then seconds(source.invulnCd) else 0
	local lowFx = if lowFxOverride ~= nil then lowFxOverride == true else lowFxFlag

	local entries: { any } = {}
	local reduceSourceId: string? = nil
	local reduceEntryCount = 0
	local invulnPetId: string? = nil
	local list = squad or source.squad
	if skinMode then
		-- Skin is the authority: equipped row = active, lower unlocked rows = covered (no pet rescan).
		local sources = source.skinSources
		if type(sources) == "table" and #sources > 0 then
			for _, src in sources do
				local active = src.coverState == "active"
				table.insert(entries, {
					petId = src.id,
					skinId = src.id,
					reducePct = pctOf(src.reducePct / 100),
					kind = "reduce",
					coverState = if active then "active" else "covered",
				})
				if active then
					reduceSourceId = src.id
				end
				reduceEntryCount += 1
			end
		elseif reduceActive then
			table.insert(entries, {
				petId = source.baseSkinId,
				skinId = source.baseSkinId,
				reducePct = reducePct,
				kind = "reduce",
				coverState = "active",
			})
			reduceSourceId = source.baseSkinId
			reduceEntryCount = 1
		end
	elseif type(list) == "table" then
		local basic = constants.SHIELD_PETS_BASIC or {}
		local advanced = constants.SHIELD_PETS_ADVANCED or {}
		local invulnPets = constants.INVULN_PETS or {}
		local reduced: { any } = {}
		for _, inst in list do
			local id = inst.pet_id
			if advanced[id] == true then
				table.insert(reduced, { petId = id, reducePct = pctOf(constants.SHIELD_REDUCE_ADVANCED) })
			elseif basic[id] == true then
				table.insert(reduced, { petId = id, reducePct = pctOf(constants.SHIELD_REDUCE_BASIC) })
			elseif invulnPets[id] == true and invulnPetId == nil then
				invulnPetId = id
			end
		end
		local bestIndex = 0
		local bestPct = 0
		for i, e in reduced do
			if e.reducePct > bestPct then
				bestPct = e.reducePct
				bestIndex = i
			end
		end
		for i, e in reduced do
			e.kind = "reduce"
			e.coverState = if i == bestIndex then "active" else "covered"
			table.insert(entries, e)
		end
		reduceEntryCount = #reduced
		if bestIndex > 0 then
			reduceSourceId = reduced[bestIndex].petId
		end
	end
	if hasInvuln then
		table.insert(entries, {
			petId = invulnPetId or source.baseSkinId or "invuln",
			reducePct = 0,
			coverState = "active",
			kind = "invuln",
		})
	end

	local activeCount = 0
	local hasReduceActiveEntry = false
	for _, e in entries do
		if e.coverState == "active" then
			activeCount += 1
			if e.kind == "reduce" then
				hasReduceActiveEntry = true
			end
		end
	end
	if reduceActive and not hasReduceActiveEntry then
		activeCount += 1 -- trusted combat value without a visible source pet
	end

	return {
		visible = reduceActive or hasInvuln,
		reduceActive = reduceActive,
		reducePct = reducePct,
		reduceSourceId = reduceSourceId,
		invulnActive = invulnActive,
		invulnRemain = invulnRemain,
		invulnCdRemain = invulnCdRemain,
		hasInvuln = hasInvuln,
		iconId = "shield_default",
		activeCount = activeCount,
		reduceEntryCount = reduceEntryCount,
		entries = entries,
		lowFx = lowFx,
	}
end

local function num(value: number): string
	if math.abs(value - math.floor(value + 0.5)) < 0.05 then
		return tostring(math.floor(value + 0.5))
	end
	return string.format("%.1f", value)
end

-- Returns { reduce, invuln, cover } strings ("" when not applicable).
function ShieldHud.formatParts(state: any): { reduce: string, invuln: string, cover: string }
	local reduce = ""
	local invuln = ""
	local coverLines: { string } = {}
	if type(state) == "table" then
		if state.reduceActive == true then
			reduce = string.format("减伤 %d%%", state.reducePct)
		end
		if state.invulnActive == true then
			invuln = string.format("无敌 %ss", num(state.invulnRemain))
		elseif state.hasInvuln == true then
			if state.invulnCdRemain > 0 then
				invuln = string.format("无敌CD %ss", num(math.ceil(state.invulnCdRemain)))
			else
				invuln = "无敌就绪"
			end
		end
		if (state.reduceEntryCount or 0) >= 2 then
			for _, e in state.entries do
				if e.kind == "reduce" then
					local word = if e.coverState == "active" then "生效" else "被覆盖"
					table.insert(coverLines, string.format("%d%% %s", e.reducePct, word))
				end
			end
		end
	end
	return { reduce = reduce, invuln = invuln, cover = table.concat(coverLines, "\n") }
end

function ShieldHud.formatLines(state: any): { string }
	local parts = ShieldHud.formatParts(state)
	local lines: { string } = {}
	if parts.reduce ~= "" then
		table.insert(lines, parts.reduce)
	end
	if parts.invuln ~= "" then
		table.insert(lines, parts.invuln)
	end
	if parts.cover ~= "" then
		for line in string.gmatch(parts.cover, "[^\n]+") do
			table.insert(lines, line)
		end
	end
	return lines
end

-- Sets Visible/Text on existing ReduceLabel / InvulnLabel / CoverLabel children.
-- No-op (nil) outside Roblox. Never creates world parts or decoration.
function ShieldHud.applyToGui(parentFrame: any, state: any): any
	if typeof(parentFrame) ~= "Instance" then
		return nil
	end
	local parts = ShieldHud.formatParts(state)
	local visible = type(state) == "table" and state.visible == true
	parentFrame.Visible = visible
	if visible and type(state) == "table" and state.lowFx == true then
		parentFrame.BackgroundTransparency = 1 -- decoration off, text stays
	end
	local function set(name: string, text: string)
		local label = parentFrame:FindFirstChild(name)
		if label ~= nil then
			label.Text = text
			label.Visible = text ~= ""
		end
	end
	set("ReduceLabel", parts.reduce)
	set("InvulnLabel", parts.invuln)
	set("CoverLabel", parts.cover)
	return parentFrame
end

return ShieldHud
