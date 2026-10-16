--!strict

local Gate = {}

function Gate.on(flags: { [string]: any }, name: string): boolean
	return flags[name] == true
end

function Gate.row(flags: { [string]: any }, row: any): boolean
	if type(row) ~= "table" then
		return false
	end
	if row.enabled == false then
		return false
	end
	local flagName = row.flag
	if flagName ~= nil and flags[flagName] ~= true then
		return false
	end
	return true
end

return Gate
