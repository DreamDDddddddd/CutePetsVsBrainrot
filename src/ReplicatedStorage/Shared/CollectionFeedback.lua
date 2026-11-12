--!strict
-- E-UX-FEEDBACK-01 / UX-02: hatch collection vs fielded change, plus lobby
-- light-tip eligibility. Does not invent a combat-power or DPS score, and
-- does not claim "变强" from a new / rarer / higher-level pet.
--
-- Preference: in-memory on the client session (CollectionFeedback.newSession).
-- Not written to profile.flags or SaveStore, so it does not persist across
-- rejoin. While a fingerprint stays eligible, a close suppresses it. When
-- eligibility disappears the suppress is dropped and the tip is hidden; if
-- the same fingerprint becomes eligible again later in the session it may
-- show once more.

local CollectionFeedback = {}

CollectionFeedback.PREFERENCE_SCOPE = "session"
CollectionFeedback.PREFERENCE_STORE = "client-memory"

local POWER_WORDS = { "变强", "更强", "战力", "DPS", "dps" }

function CollectionFeedback.containsPowerClaim(text: string?): boolean
	if type(text) ~= "string" then
		return false
	end
	for _, word in POWER_WORDS do
		if string.find(text, word, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function petIdSet(view: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(view) == "table" and type(view.pets) == "table" then
		for _, pet in view.pets do
			if type(pet.petId) == "string" then
				set[pet.petId] = true
			end
		end
	end
	return set
end

local function instanceMap(view: any): { [string]: any }
	local map: { [string]: any } = {}
	if type(view) == "table" and type(view.pets) == "table" then
		for _, pet in view.pets do
			if type(pet.instanceId) == "string" then
				map[pet.instanceId] = pet
			end
		end
	end
	return map
end

local function squadSet(view: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(view) == "table" and type(view.squad) == "table" then
		for key, value in view.squad do
			if type(key) == "string" and value == true then
				set[key] = true
			elseif type(value) == "string" then
				set[value] = true
			end
		end
	end
	return set
end

local function squadChanged(prev: any, nextView: any): boolean
	local a = squadSet(prev)
	local b = squadSet(nextView)
	for id in a do
		if b[id] ~= true then
			return true
		end
	end
	for id in b do
		if a[id] ~= true then
			return true
		end
	end
	return false
end

function CollectionFeedback.newInstances(prev: any, nextView: any): { any }
	local previous = instanceMap(prev)
	local added = {}
	if type(nextView) ~= "table" or type(nextView.pets) ~= "table" then
		return added
	end
	for _, pet in nextView.pets do
		if type(pet.instanceId) == "string" and previous[pet.instanceId] == nil then
			table.insert(added, pet)
		end
	end
	return added
end

function CollectionFeedback.hatchDelta(prev: any, nextView: any): any?
	local added = CollectionFeedback.newInstances(prev, nextView)
	if #added == 0 then
		return nil
	end
	-- A single hatch adds one instance. If several appeared, describe the first
	-- new one and still report the squad change as a whole.
	local pet = added[1]
	local ownedBefore = petIdSet(prev)
	local fieldable = type(nextView) == "table" and type(nextView.fieldable) == "table" and nextView.fieldable or {}
	local fieldedSet = squadSet(nextView)
	local fielded = fieldedSet[pet.instanceId] == true
	local canField = fielded or fieldable[pet.instanceId] == true
	return {
		kind = if ownedBefore[pet.petId] == true then "already_owned" else "new_species",
		petId = pet.petId,
		displayName = pet.displayName or pet.petId,
		instanceId = pet.instanceId,
		fielded = fielded,
		canField = canField,
		fieldChanged = squadChanged(prev, nextView),
	}
end

function CollectionFeedback.hatchText(delta: any): string?
	if type(delta) ~= "table" or type(delta.displayName) ~= "string" then
		return nil
	end
	local prefix = if delta.kind == "already_owned" then "已拥有" else "新收集"
	local fieldBit
	if delta.fielded == true then
		fieldBit = "已上阵"
	elseif delta.canField == true then
		fieldBit = "可上阵，未上阵"
	else
		fieldBit = "未上阵"
	end
	local text = string.format("%s：%s（%s）", prefix, delta.displayName, fieldBit)
	if delta.fieldChanged == true and delta.fielded ~= true then
		text = text .. " · 上阵名单有变化"
	end
	return text
end

function CollectionFeedback.upgradeOpportunities(view: any): { any }
	local rows = {}
	if type(view) ~= "table" or type(view.pets) ~= "table" or type(view.coins) ~= "number" then
		return rows
	end
	for _, pet in view.pets do
		local cost = pet.nextLevelCost
		if type(cost) == "number" and cost > 0 and view.coins >= cost then
			if type(view.maxLevel) ~= "number" or pet.level < view.maxLevel then
				table.insert(rows, {
					fingerprint = string.format(
						"upgrade:%s:%s:%s",
						tostring(pet.instanceId),
						tostring(pet.level),
						tostring(cost)
					),
					-- Fingerprint is instance+level+live cost, not a hardcoded
					-- price. Close suppresses this fp while it stays eligible.
					-- Insufficient coins drop the tip and the suppress; the
					-- same quote becoming affordable again may show once more.
					instanceId = pet.instanceId,
					displayName = pet.displayName or pet.petId,
					cost = cost,
					text = string.format(
						"金币可升级：%s（%d 金币）",
						pet.displayName or pet.petId,
						cost
					),
				})
			end
		end
	end
	return rows
end

function CollectionFeedback.combineOpportunities(list: any): { any }
	local rows = {}
	if type(list) ~= "table" then
		return rows
	end
	for _, group in list do
		if type(group) == "table" and type(group.fingerprint) == "string" then
			table.insert(rows, {
				fingerprint = group.fingerprint,
				displayName = group.displayName,
				ruleId = group.ruleId,
				ids = group.ids,
				text = string.format("可以 4 合 1：%s", group.displayName or group.petId or "宠物"),
			})
		end
	end
	return rows
end

export type Tip = {
	kind: string,
	fingerprint: string,
	text: string,
}

export type Session = {
	dismissed: { [string]: boolean },
	current: Tip?,
	scope: string,
}

function CollectionFeedback.newSession(): Session
	return {
		dismissed = {},
		current = nil,
		scope = CollectionFeedback.PREFERENCE_SCOPE,
	}
end

local function eligibleSet(combineRows: { any }, upgradeRows: { any }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, row in combineRows do
		set[row.fingerprint] = true
	end
	for _, row in upgradeRows do
		set[row.fingerprint] = true
	end
	return set
end

local function firstUndismissed(rows: { any }, dismissed: { [string]: boolean }): any?
	for _, row in rows do
		if dismissed[row.fingerprint] ~= true then
			return row
		end
	end
	return nil
end

function CollectionFeedback.observe(session: Session, prev: any, nextView: any, opts: any): Tip?
	opts = opts or {}
	-- Drop dismissals whose condition is no longer live, so a later return of
	-- the same fingerprint may show again. Hide a current tip if it expired.
	local combineRows = CollectionFeedback.combineOpportunities(if nextView then nextView.combineReady else nil)
	local upgradeRows = CollectionFeedback.upgradeOpportunities(nextView)
	local live = eligibleSet(combineRows, upgradeRows)
	for fp in session.dismissed do
		if live[fp] ~= true then
			session.dismissed[fp] = nil
		end
	end
	if opts.inCombat == true then
		session.current = nil
		return nil
	end

	local hatchConsumed = opts.hatchSuccessConsumed == true
		or (type(opts.hatchSuccessConsumed) == "table" and #opts.hatchSuccessConsumed > 0)
	if hatchConsumed then
		local delta = CollectionFeedback.hatchDelta(prev, nextView)
		local text = CollectionFeedback.hatchText(delta)
		if text ~= nil and delta ~= nil then
			local seq = nil
			if type(opts.hatchSuccessConsumed) == "table" then
				local first = opts.hatchSuccessConsumed[1]
				if type(first) == "table" then
					seq = first.seq or first.requestId
				end
			end
			session.current = {
				kind = "hatch",
				fingerprint = string.format("hatch:%s:%s", tostring(seq or delta.instanceId), tostring(delta.kind)),
				text = text,
			}
			return session.current
		end
	end

	if session.current ~= nil then
		if session.current.kind == "hatch" then
			return session.current
		end
		if live[session.current.fingerprint] == true and session.dismissed[session.current.fingerprint] ~= true then
			return session.current
		end
		session.current = nil
	end

	local combineRow = firstUndismissed(combineRows, session.dismissed)
	if combineRow ~= nil then
		session.current = { kind = "combine", fingerprint = combineRow.fingerprint, text = combineRow.text }
		return session.current
	end
	local upgradeRow = firstUndismissed(upgradeRows, session.dismissed)
	if upgradeRow ~= nil then
		session.current = { kind = "upgrade", fingerprint = upgradeRow.fingerprint, text = upgradeRow.text }
		return session.current
	end
	session.current = nil
	return nil
end

function CollectionFeedback.dismiss(session: Session, nextView: any?): Tip?
	if session.current ~= nil then
		session.dismissed[session.current.fingerprint] = true
		session.current = nil
	end
	if nextView ~= nil then
		return CollectionFeedback.observe(session, nextView, nextView, { hatchSuccessConsumed = false, inCombat = false })
	end
	return nil
end

return CollectionFeedback
