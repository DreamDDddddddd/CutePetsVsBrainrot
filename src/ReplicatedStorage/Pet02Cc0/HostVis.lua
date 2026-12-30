--!strict
-- Host cube hide / fox show rules for the pet_02 CC0 sample.
-- DisplayBaseService restores lobby parts from LobbyTransparency after combat.
-- The fox overlay must stay visible after the cube host is hidden.

local HostVis = {}

local function attr(part: any, name: string): any
	return part:GetAttribute(name)
end

local function setAttr(part: any, name: string, value: any)
	part:SetAttribute(name, value)
end

-- Remember the pre-hide transparency once. Never rewrite an existing restore value to 1.
function HostVis.hideHost(part: any)
	if attr(part, "LobbyTransparency") == nil then
		setAttr(part, "LobbyTransparency", part.Transparency)
	end
	setAttr(part, "Pet02Cc0HostHidden", true)
	part.Transparency = 1
end

-- After the cube is hidden, the fox mesh itself stays opaque.
function HostVis.foxTransparencyAfterHide(_host: any): number
	return 0
end

-- Original lobby visibility, not the Transparency hideHost just wrote.
function HostVis.hostOriginallyShown(part: any): boolean
	local stored = attr(part, "LobbyTransparency")
	if type(stored) == "number" then
		return stored < 1
	end
	if attr(part, "Pet02Cc0HostHidden") == true then
		return true
	end
	return part.Transparency < 1
end

function HostVis.shouldShowDisplayFox(part: any, inCombat: boolean): boolean
	if inCombat then
		return false
	end
	if attr(part, "PetId") ~= "pet_02" then
		return false
	end
	return HostVis.hostOriginallyShown(part)
end

-- Restore the cube only after the fox overlay is gone. Combat dressing stays hidden separately.
function HostVis.restoreHost(part: any)
	setAttr(part, "Pet02Cc0HostHidden", false)
	setAttr(part, "Pet02Cc0Active", false)
	local stored = attr(part, "LobbyTransparency")
	if type(stored) == "number" then
		part.Transparency = stored
	else
		part.Transparency = 0
	end
end

return HostVis
