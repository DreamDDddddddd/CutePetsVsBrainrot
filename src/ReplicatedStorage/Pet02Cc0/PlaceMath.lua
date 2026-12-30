--!strict
-- Pure placement math for the pet_02 CC0 sample. Lune-safe.

local PlaceMath = {}

PlaceMath.GROUND_Y = 0.5 -- Lobby.Floor and combat Lane tops
PlaceMath.MESH_HEIGHT = 3.6
PlaceMath.PET_Z = 18
PlaceMath.BASE_LINE_Z = 46
PlaceMath.BASE_Z = 48
PlaceMath.LANE_Z = 0
-- Model forward is +X. +90 yaw faces -Z (incoming enemies). -90 yaw faces +Z (lobby spawn).
PlaceMath.COMBAT_YAW = 90
PlaceMath.LOBBY_YAW = -90
PlaceMath.CAMERA_Y = 18
PlaceMath.CAMERA_Z = 56
PlaceMath.LOOK_Y = 3
PlaceMath.LOOK_Z = 14

function PlaceMath.groundY(): number
	return PlaceMath.GROUND_Y
end

function PlaceMath.foxHeight(scale: number): number
	return PlaceMath.MESH_HEIGHT * scale
end

function PlaceMath.centerY(groundY: number, scale: number): number
	return groundY + PlaceMath.foxHeight(scale) * 0.5
end

function PlaceMath.scaleFromHost(kind: string, sizeY: number): number
	if kind == "battle" then
		return sizeY / 3.5
	end
	if kind == "display" then
		return sizeY / 3.2
	end
	return 1
end

function PlaceMath.nameplateOffset(hostY: number, scale: number, groundY: number?): number
	local top = (groundY or PlaceMath.GROUND_Y) + PlaceMath.foxHeight(scale)
	return top - hostY + 0.4
end

function PlaceMath.combatYaw(): number
	return PlaceMath.COMBAT_YAW
end

function PlaceMath.lobbyYaw(): number
	return PlaceMath.LOBBY_YAW
end

-- After yaw around Y, model +X maps to (cos, 0, -sin) in Roblox Y-up.
function PlaceMath.forwardAfterYaw(yawDegrees: number): (number, number)
	local yaw = math.rad(yawDegrees)
	return math.cos(yaw), -math.sin(yaw)
end

function PlaceMath.cameraPose(
	focusX: number,
	focusY: number,
	focusZ: number
): (number, number, number, number, number, number)
	return focusX,
		focusY + PlaceMath.CAMERA_Y,
		focusZ + PlaceMath.CAMERA_Z,
		focusX,
		focusY + PlaceMath.LOOK_Y,
		focusZ + PlaceMath.LOOK_Z
end

function PlaceMath.inFrontOfCamera(
	camX: number,
	camY: number,
	camZ: number,
	lookX: number,
	lookY: number,
	lookZ: number,
	px: number,
	py: number,
	pz: number
): boolean
	local fx, fy, fz = lookX - camX, lookY - camY, lookZ - camZ
	local dx, dy, dz = px - camX, py - camY, pz - camZ
	return fx * dx + fy * dy + fz * dz > 0
end

return PlaceMath
