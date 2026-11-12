--!strict
-- E-SHIELD-SKIN-01: base skin unlock table (T0/T1/T2) + shield data source.
-- Reduce % and the periodic invuln window come from the equipped base skin (server authority).
-- Invuln seconds stay in Constants (INVULN_CD / INVULN_DURATION); nothing here defines timing.
-- Only trigger is "auto" (periodic). No hit / low-hp / ad trigger exists. T3 manual is a stub.
-- Unpublished build: table and profile fields may break freely.

local BaseSkins = {}

BaseSkins.DEFAULT_ID = "BaseSkin_Default"
BaseSkins.FLAG = "MVP_BASE_SKIN_SHIELD"
BaseSkins.TRIGGER_AUTO = "auto"

-- unlock: { kind = "free" } | { kind = "best_wave", value = n } (placeholder milestone, table-driven)
BaseSkins.TABLE = {
	{ id = "BaseSkin_Default", tier = 0, reduce_pct = 0, trigger = "auto", unlock = { kind = "free" } },
	{
		id = "BaseSkin_Growth_A",
		tier = 1,
		reduce_pct = 15,
		trigger = "auto",
		unlock = { kind = "best_wave", value = 3 }, -- placeholder milestone
	},
	{
		id = "BaseSkin_Growth_B",
		tier = 2,
		reduce_pct = 25,
		trigger = "auto",
		unlock = { kind = "best_wave", value = 6 }, -- placeholder milestone, above T1
	},
}

local function rowOf(skinId: any, skinTable: any): any
	if type(skinId) ~= "string" then
		return nil
	end
	for _, row in skinTable or BaseSkins.TABLE do
		if row.id == skinId and row.enabled ~= false then
			return row
		end
	end
	return nil
end

-- Skin shield live = flag on AND table non-empty. Anything else -> safe fallback (no reduce, no window).
function BaseSkins.enabled(flags: any, skinTable: any?): boolean
	local rows = skinTable or BaseSkins.TABLE
	return type(flags) == "table" and flags[BaseSkins.FLAG] == true and type(rows) == "table" and #rows > 0
end

function BaseSkins.get(skinId: any, skinTable: any?): any
	return rowOf(skinId, skinTable)
end

function BaseSkins.isUnlocked(profile: any, row: any): boolean
	if row == nil then
		return false
	end
	local unlock = row.unlock or { kind = "free" }
	if unlock.kind == "free" then
		return true
	end
	if unlock.kind == "best_wave" then
		local best = type(profile) == "table" and profile.best_wave or 0
		return type(best) == "number" and best >= (unlock.value or math.huge)
	end
	return false
end

-- Trusted read of the saved skin; unknown / locked / missing -> default T0.
function BaseSkins.equippedId(profile: any, skinTable: any?): string
	local id = if type(profile) == "table" then profile.equipped_base_skin else nil
	local row = rowOf(id, skinTable)
	if row ~= nil and BaseSkins.isUnlocked(profile, row) then
		return row.id
	end
	return BaseSkins.DEFAULT_ID
end

-- Server-side equip. skinId is untrusted client input: must be a table row and unlocked.
function BaseSkins.equip(profile: any, skinId: any, skinTable: any?): (boolean, string)
	local row = rowOf(skinId, skinTable)
	if row == nil then
		return false, "unknown_skin"
	end
	if not BaseSkins.isUnlocked(profile, row) then
		return false, "locked"
	end
	profile.equipped_base_skin = row.id
	return true, "ok"
end

function BaseSkins.recordWave(profile: any, wavesCleared: number)
	if type(wavesCleared) == "number" and wavesCleared > (profile.best_wave or 0) then
		profile.best_wave = wavesCleared
	end
end

-- Damage fraction removed (0.15 for T1). 0 when disabled / unknown skin.
function BaseSkins.resolveReduce(flags: any, skinId: any, skinTable: any?): number
	if not BaseSkins.enabled(flags, skinTable) then
		return 0
	end
	local row = rowOf(skinId, skinTable)
	if row == nil then
		return 0
	end
	local pct = row.reduce_pct
	if type(pct) ~= "number" or pct < 0 then
		return 0
	end
	return math.min(pct, 100) / 100
end

function BaseSkins.resolveMultiplier(flags: any, skinId: any, skinTable: any?): number
	return 1 - BaseSkins.resolveReduce(flags, skinId, skinTable)
end

-- stack_rule = max: several reduce sources never add or multiply; the highest % wins (0.15 + 0.25 -> 0.25).
function BaseSkins.resolveMaxReduce(flags: any, skinIds: { any }, skinTable: any?): number
	local best = 0
	for _, id in skinIds do
		best = math.max(best, BaseSkins.resolveReduce(flags, id, skinTable))
	end
	return best
end

-- HUD sources: equipped row is the combat authority (active); other unlocked rows with a lower-or-equal
-- reduce are listed as covered (SH-13). Higher unlocked-but-unequipped rows are not applied, so not listed.
function BaseSkins.hudSources(profile: any, flags: any, equippedSkinId: string, skinTable: any?): { any }
	local out: { any } = {}
	local top = BaseSkins.resolveReduce(flags, equippedSkinId, skinTable)
	if top <= 0 then
		return out
	end
	table.insert(out, { id = equippedSkinId, reducePct = math.floor(top * 100 + 0.5), coverState = "active" })
	for _, row in skinTable or BaseSkins.TABLE do
		if row.id ~= equippedSkinId and rowOf(row.id, skinTable) ~= nil and BaseSkins.isUnlocked(profile, row) then
			local r = BaseSkins.resolveReduce(flags, row.id, skinTable)
			if r > 0 and r <= top then
				table.insert(out, { id = row.id, reducePct = math.floor(r * 100 + 0.5), coverState = "covered" })
			end
		end
	end
	return out
end

-- Only "auto" is honoured; anything else (including a future manual row) yields nil = no window.
function BaseSkins.resolveTrigger(flags: any, skinId: any, skinTable: any?): string?
	if not BaseSkins.enabled(flags, skinTable) then
		return nil
	end
	local row = rowOf(skinId, skinTable)
	if row ~= nil and row.trigger == BaseSkins.TRIGGER_AUTO then
		return BaseSkins.TRIGGER_AUTO
	end
	return nil
end

-- T3 manual key: interface stub only, not wired to any UI or remote.
function BaseSkins.requestManual(_profile: any): (boolean, string)
	return false, "not_implemented"
end

-- Session fields for WaveRunner. Offline settlement never calls this (no shield sim).
function BaseSkins.sessionFields(profile: any, flags: any, constants: any, skinTable: any?): any
	local skinId = BaseSkins.equippedId(profile, skinTable)
	local auto = BaseSkins.resolveTrigger(flags, skinId, skinTable) == BaseSkins.TRIGGER_AUTO
	return {
		skinShield = true, -- HUD: skin is the authority, do not rescan pets
		baseSkinId = skinId,
		shieldReduce = BaseSkins.resolveReduce(flags, skinId, skinTable),
		skinSources = BaseSkins.hudSources(profile, flags, skinId, skinTable),
		hasInvuln = auto,
		invulnCd = constants.INVULN_CD,
		invulnLeft = 0,
	}
end

return BaseSkins
