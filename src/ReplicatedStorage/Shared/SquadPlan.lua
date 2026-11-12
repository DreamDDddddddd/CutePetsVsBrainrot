--!strict
-- Fielded squad. At most two Melee. Extra melee are replaced by owned ranged
-- pets in level order, then by any other non-melee still in the roster.
-- A third melee is not used to fill a short squad, so the match can start.

local SquadPlan = {}

local MELEE_LIMIT = 2
local RANGED_CLASS = { Ranged = true, RangedAoE = true, RangedLong = true }

local function compare(a: any, b: any): boolean
	if a.level ~= b.level then
		return a.level > b.level
	end
	return a.instance_id < b.instance_id
end

local function templateOf(bundle: any, instance: any): any
	return bundle.pets.byId[instance.pet_id]
end

local function isPlayable(template: any): boolean
	return template ~= nil and template.enabled == true and template.reserved ~= true
end

local function isMelee(template: any): boolean
	return template.range_class == "Melee"
end

local function isRanged(template: any): boolean
	return RANGED_CLASS[template.range_class] == true
end

local function owned(profile: any, bundle: any): { any }
	local rows = {}
	for _, instance in profile.pets do
		if isPlayable(templateOf(bundle, instance)) then
			table.insert(rows, instance)
		end
	end
	table.sort(rows, compare)
	return rows
end

local function noticeFor(names: { string }, trimmed: boolean): string?
	if not trimmed then
		return nil
	end
	if #names == 0 then
		return "近战位只有2个"
	end
	return "近战位只有2个，已替换为" .. table.concat(names, "、")
end

-- `window` is the squad before the melee cap. Ranged already inside it stay.
-- Open seats are filled from `pool` (sort order), and those names are the "已替换为" list.
local function capMelee(
	window: { any },
	pool: { any },
	bundle: any
): { squad: { any }, notice: string?, replacedNames: { string } }
	local melee = {}
	local others = {}
	for _, instance in window do
		if isMelee(templateOf(bundle, instance)) then
			table.insert(melee, instance)
		else
			table.insert(others, instance)
		end
	end
	if #melee <= MELEE_LIMIT then
		return { squad = window, notice = nil, replacedNames = {} }
	end

	local squad = {}
	local inSquad: { [string]: boolean } = {}
	for index = 1, MELEE_LIMIT do
		local instance = melee[index]
		table.insert(squad, instance)
		inSquad[instance.instance_id] = true
	end
	for _, instance in others do
		table.insert(squad, instance)
		inSquad[instance.instance_id] = true
	end

	local names = {}
	local limit = bundle.constants.SQUAD_SIZE
	local function fill(allow: (any) -> boolean)
		for _, instance in pool do
			if #squad >= limit then
				break
			end
			local template = templateOf(bundle, instance)
			if inSquad[instance.instance_id] ~= true and allow(template) then
				table.insert(squad, instance)
				inSquad[instance.instance_id] = true
				table.insert(names, template.display_name)
			end
		end
	end
	-- Ranged first, in level order. If those run out, any other non-melee
	-- still in the roster fills the open seats. A third melee is never added.
	fill(isRanged)
	fill(function(template)
		return not isMelee(template)
	end)
	table.sort(squad, compare)
	return {
		squad = squad,
		notice = noticeFor(names, true),
		replacedNames = names,
	}
end

local function fromFormation(profile: any, bundle: any, pool: { any }): { any }?
	if type(profile.formation) ~= "table" then
		return nil
	end
	local byId: { [string]: any } = {}
	for _, instance in pool do
		byId[instance.instance_id] = instance
	end
	local picked = {}
	local seen: { [string]: boolean } = {}
	for _, id in profile.formation do
		if type(id) == "string" and seen[id] ~= true and byId[id] ~= nil then
			seen[id] = true
			table.insert(picked, byId[id])
		end
	end
	table.sort(picked, compare)
	local limit = bundle.constants.SQUAD_SIZE
	while #picked > limit do
		table.remove(picked)
	end
	return picked
end

function SquadPlan.resolve(profile: any, bundle: any): { squad: { any }, notice: string?, replacedNames: { string } }
	local pool = owned(profile, bundle)
	local picked = fromFormation(profile, bundle, pool)
	if picked ~= nil then
		return capMelee(picked, pool, bundle)
	end
	local window = {}
	local limit = math.min(bundle.constants.SQUAD_SIZE, #pool)
	for index = 1, limit do
		window[index] = pool[index]
	end
	return capMelee(window, pool, bundle)
end

function SquadPlan.canField(profile: any, bundle: any, instanceId: string): (boolean, string?)
	local found = nil
	for _, instance in profile.pets do
		if instance.instance_id == instanceId then
			found = instance
		end
	end
	local template = if found then templateOf(bundle, found) else nil
	if found == nil or not isPlayable(template) then
		return false, "missing_pet"
	end
	local current = SquadPlan.resolve(profile, bundle)
	for _, instance in current.squad do
		if instance.instance_id == instanceId then
			return true, nil
		end
	end
	if isMelee(template) then
		local meleeCount = 0
		for _, instance in current.squad do
			if isMelee(templateOf(bundle, instance)) then
				meleeCount += 1
			end
		end
		if meleeCount >= MELEE_LIMIT then
			return false, "近战位只有2个"
		end
	end
	if #current.squad >= bundle.constants.SQUAD_SIZE then
		return false, nil
	end
	return true, nil
end

function SquadPlan.tryField(profile: any, bundle: any, instanceId: string): (boolean, string?)
	local ok, reason = SquadPlan.canField(profile, bundle, instanceId)
	if not ok then
		return false, reason
	end
	local current = SquadPlan.resolve(profile, bundle)
	for _, instance in current.squad do
		if instance.instance_id == instanceId then
			return true, nil
		end
	end
	local ids = {}
	for _, instance in current.squad do
		table.insert(ids, instance.instance_id)
	end
	table.insert(ids, instanceId)
	profile.formation = ids
	return true, nil
end

return SquadPlan
