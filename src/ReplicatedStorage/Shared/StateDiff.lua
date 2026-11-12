--!strict
-- PERF-STATEPUSH-01: top-level delta for StatePush views.
-- patch = { key = newValue, ..., _del = { "removedKey", ... }? }
local StateDiff = {}

local DEL = "_del"

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end
	local ta = type(a)
	if ta ~= type(b) then
		return false
	end
	if ta == "number" then
		return a ~= a and b ~= b -- NaN
	end
	if ta ~= "table" then
		return false
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

StateDiff.deepEqual = deepEqual

-- Independent snapshot of a StatePush view (or any diffable table).
-- Net must store lastView as a capture: assigning the live view aliases
-- StateView fields that still point at mutable profile data (QPP-02).
function StateDiff.clone(value: any, seen: { [any]: any }?): any
	if type(value) ~= "table" then
		return value
	end
	local memo = seen or {}
	local existing = memo[value]
	if existing ~= nil then
		return existing
	end
	local copy = {}
	memo[value] = copy
	for k, v in value do
		copy[StateDiff.clone(k, memo)] = StateDiff.clone(v, memo)
	end
	return copy
end

function StateDiff.capture(view: any): any
	return StateDiff.clone(view)
end

function StateDiff.diff(prev: any, next: any): any?
	local patch: any = {}
	local dirty = false
	for k, v in next do
		if not deepEqual(prev[k], v) then
			patch[k] = v
			dirty = true
		end
	end
	local removed = {}
	for k in prev do
		if next[k] == nil then
			table.insert(removed, k)
		end
	end
	if #removed > 0 then
		patch[DEL] = removed
		dirty = true
	end
	if not dirty then
		return nil
	end
	return patch
end

function StateDiff.apply(base: any, patch: any): any
	local merged: any = {}
	for k, v in base do
		merged[k] = v
	end
	for k, v in patch do
		if k ~= DEL then
			merged[k] = v
		end
	end
	local removed = patch[DEL]
	if type(removed) == "table" then
		for _, k in removed do
			merged[k] = nil
		end
	end
	return merged
end

-- Rough payload size: key/string lengths + 8 per number/bool.
function StateDiff.estimateSize(t: any): number
	local ty = type(t)
	if ty == "string" then
		return #t
	elseif ty ~= "table" then
		return 8
	end
	local n = 0
	for k, v in t do
		n += StateDiff.estimateSize(k) + StateDiff.estimateSize(v)
	end
	return n
end

return StateDiff
