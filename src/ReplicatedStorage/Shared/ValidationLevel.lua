--!strict
-- E-VALID-LV-01 shell helpers: resolve level_id → map, Kids PVP gate, hint length, lobby list.
-- Skin break hook (done_skin) lives in ValidationProgress (E-VALID-SKIN).
-- Other feature hooks (fuse/trait/shield/boost) still absent.

local ValidationLevel = {}

ValidationLevel.DEFAULT_LEVEL_ID = "map_01"
ValidationLevel.HINT_MAX_CHARS = 20

function ValidationLevel.normalizeId(levelId: any): string
	if type(levelId) == "string" and levelId ~= "" then
		return levelId
	end
	return ValidationLevel.DEFAULT_LEVEL_ID
end

function ValidationLevel.isValidation(levelId: any): boolean
	local id = ValidationLevel.normalizeId(levelId)
	return id ~= ValidationLevel.DEFAULT_LEVEL_ID and string.sub(id, 1, 2) == "h_"
end

function ValidationLevel.row(bundle: any, levelId: any): any?
	local id = ValidationLevel.normalizeId(levelId)
	if id == ValidationLevel.DEFAULT_LEVEL_ID then
		return nil
	end
	local levels = bundle.validationLevels
	if levels == nil or levels.byId == nil then
		return nil
	end
	return levels.byId[id]
end

-- Pick which wave table to run. Formal map_01 stays in Waves.lua; h_* in ValidationWaves.
-- Unknown id falls back to map_01 (safe default).
function ValidationLevel.resolveMap(bundle: any, levelId: any): (any, string)
	local id = ValidationLevel.normalizeId(levelId)
	if id == ValidationLevel.DEFAULT_LEVEL_ID then
		local formal = bundle.waves.byId.map_01
		return formal, ValidationLevel.DEFAULT_LEVEL_ID
	end
	local vWaves = bundle.validationWaves
	if vWaves ~= nil and vWaves.byId ~= nil and vWaves.byId[id] ~= nil then
		return vWaves.byId[id], id
	end
	-- Registry row may name a wave_map_id different from id.
	local row = ValidationLevel.row(bundle, id)
	if row ~= nil and type(row.wave_map_id) == "string" and vWaves ~= nil and vWaves.byId ~= nil then
		local mapped = vWaves.byId[row.wave_map_id]
		if mapped ~= nil then
			return mapped, row.wave_map_id
		end
	end
	return bundle.waves.byId.map_01, ValidationLevel.DEFAULT_LEVEL_ID
end

function ValidationLevel.kidsOn(flags: any, profile: any): boolean
	if flags ~= nil and flags.KIDS_MODE == true then
		return true
	end
	if profile ~= nil and type(profile.flags) == "table" and profile.flags.kids_mode == true then
		return true
	end
	return false
end

-- VT-05: h_skin_pvp (or pvp_variant) — Kids on → no PVP / mutual-steal key.
function ValidationLevel.pvpKeyVisible(row: any, flags: any, profile: any): boolean
	if row == nil or row.pvp_variant ~= true then
		return false
	end
	if ValidationLevel.kidsOn(flags, profile) then
		return false
	end
	if flags == nil or flags.MVP_STEAL_PVP ~= true then
		return false
	end
	return true
end

function ValidationLevel.hintOk(text: any): boolean
	if type(text) ~= "string" or text == "" then
		return false
	end
	local n = utf8.len(text)
	if type(n) ~= "number" then
		return false
	end
	return n <= ValidationLevel.HINT_MAX_CHARS
end

-- Lobby gray-box entries from the registry (ordered).
function ValidationLevel.lobbyEntries(bundle: any, flags: any?, profile: any?): { any }
	local levels = bundle.validationLevels
	if levels == nil or type(levels.list) ~= "table" then
		return {}
	end
	local out = {}
	for _, row in levels.list do
		local kids = ValidationLevel.kidsOn(flags, profile)
		local entry = {
			id = row.id,
			displayName = row.display_name,
			featureId = row.feature_id,
			cardHint = row.card_hint,
			failHint = row.fail_hint,
			safeZoneHint = row.safe_zone_hint,
			kidsNote = row.kids_note,
			kidsGated = row.kids_gated == true,
			pvpVariant = row.pvp_variant == true,
			pvpKeyVisible = ValidationLevel.pvpKeyVisible(row, flags, profile),
			required = row.required == true,
			exits = row.exits,
			order = row.order,
			-- Kids still can open the PvP-variant shell; they just get no steal key.
			blocked = false,
			kidsHidesPvp = kids and row.pvp_variant == true,
		}
		table.insert(out, entry)
	end
	table.sort(out, function(a, b)
		return (a.order or 0) < (b.order or 0)
	end)
	return out
end

function ValidationLevel.hasSkipExit(row: any): boolean
	if row == nil or type(row.exits) ~= "table" then
		return false
	end
	for _, e in row.exits do
		if e == "skip" or e == "retry" then
			return true
		end
	end
	return false
end

-- Session shell flags: non-required + at least one exit (VT-12).
function ValidationLevel.sessionRules(row: any): any
	if row == nil then
		return {
			required = false,
			canSkip = true,
			canRetry = true,
			exits = { "skip", "retry" },
		}
	end
	return {
		required = row.required == true,
		canSkip = true,
		canRetry = true,
		exits = row.exits or { "skip", "retry" },
	}
end

return ValidationLevel
