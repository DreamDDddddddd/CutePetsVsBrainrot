--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Economy = ImportShared("Economy")

local BaseService = {}

function BaseService.upgrade(profile: any, constants: any): any
	local ok, reason, paid = Economy.tryBaseUpgrade(profile, constants)
	if not ok then
		return { ok = false, reason = reason }
	end
	return { ok = true, paid = paid, baseLevel = profile.base_level }
end

function BaseService.quote(profile: any, constants: any): any
	return Economy.baseUpgradeQuote(profile, constants)
end

return BaseService
