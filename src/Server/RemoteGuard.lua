--!strict
-- Pure helpers for Remote hardening: cooldown table (with per-player cleanup), id-list sanitiser.

local RemoteGuard = {}

local MAX_ID_LEN = 64

function RemoteGuard.newCooldowns(clock: () -> number)
	local last: { [string]: number } = {}
	local self = {}

	function self.allow(userId: number, action: string, gap: number): boolean
		local key = tostring(userId) .. ":" .. action
		local now = clock()
		local previous = last[key]
		if previous and now - previous < gap then
			return false
		end
		last[key] = now
		return true
	end

	function self.clear(userId: number)
		local prefix = tostring(userId) .. ":"
		for key in last do
			if string.sub(key, 1, #prefix) == prefix then
				last[key] = nil
			end
		end
	end

	function self.size(): number
		local n = 0
		for _ in last do
			n += 1
		end
		return n
	end

	return self
end

-- Returns a clean array of non-empty string ids (<=64 chars), or nil if shape is bad / too long.
function RemoteGuard.idList(value: any, maxCount: number): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local out: { string } = {}
	for _, id in value do
		if type(id) ~= "string" or #id == 0 or #id > MAX_ID_LEN then
			return nil
		end
		if #out >= maxCount then
			return nil
		end
		table.insert(out, id)
	end
	return out
end

return RemoteGuard
