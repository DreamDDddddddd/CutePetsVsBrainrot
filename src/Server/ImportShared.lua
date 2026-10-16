--!strict
-- Resolves a ReplicatedStorage/Shared module from the server, and from the Luau CLI tests.

local function ImportShared(name: string): any
	if script ~= nil then
		local replicated = game:GetService("ReplicatedStorage")
		local sharedFolder = replicated:WaitForChild("Shared")
		return require(sharedFolder:WaitForChild(name))
	end
	return require("../ReplicatedStorage/Shared/" .. name)
end

return ImportShared
