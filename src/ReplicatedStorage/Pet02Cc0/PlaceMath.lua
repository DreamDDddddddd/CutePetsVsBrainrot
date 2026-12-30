--!strict
-- Pure placement math for the pet_02 CC0 sample. Lune-safe.

local PlaceMath = {}

PlaceMath.GROUND_Y = 0.5 -- Lobby.Floor and combat Lane tops
PlaceMath.SPAWN_TOP_Y = 1.5 -- Lobby.Spawn top: Position Y=1, Size Y=1
PlaceMath.SPAWN_MIN_X = -4
PlaceMath.SPAWN_MAX_X = 4
PlaceMath.SPAWN_MIN_Z = 14
PlaceMath.SPAWN_MAX_Z = 22
PlaceMath.MESH_HEIGHT = 3.6
PlaceMath.PET_Z = 18
PlaceMath.BASE_LINE_Z = 46
PlaceMath.BASE_Z = 48
PlaceMath.LANE_Z = 0
-- Model forward is +X. +90 yaw faces -Z (incoming enemies). -90 yaw faces +Z (lobby spawn).
PlaceMath.COMBAT_YAW = 90
PlaceMath.LOBBY_YAW = -90
PlaceMath.CAMERA_Y = 22
PlaceMath.CAMERA_Z = 62
PlaceMath.LOOK_Y = 2
PlaceMath.LOOK_Z = 34
-- Combat yaw +90 maps local foot X half-span to world X. Measured envelope ≈ 0.461 at scale 1.
PlaceMath.FOOT_HALF_X = 0.48
PlaceMath.SPAWN_EDGE_PAD = 0.02
PlaceMath.FOV_Y = 70
PlaceMath.ASPECT = 16 / 9
PlaceMath.FRUSTUM_MARGIN = 0.9

function PlaceMath.groundY(): number
	return PlaceMath.GROUND_Y
end

-- Combat inner slots stand on the Spawn pad (top 1.5). Everything else uses Floor/Lane 0.5.
-- Shift a combat visual so the scaled foot envelope stays on the Spawn pad.
function PlaceMath.combatVisualX(slotX: number, scale: number): number
	local half = PlaceMath.FOOT_HALF_X * scale
	local limit = 4 - PlaceMath.SPAWN_EDGE_PAD
	local x = slotX
	if x + half > limit then
		x = limit - half
	end
	if x - half < -limit then
		x = -limit + half
	end
	return x
end

function PlaceMath.supportY(x: number, z: number, inCombat: boolean): number
	if
		inCombat
		and x >= PlaceMath.SPAWN_MIN_X
		and x <= PlaceMath.SPAWN_MAX_X
		and z >= PlaceMath.SPAWN_MIN_Z
		and z <= PlaceMath.SPAWN_MAX_Z
	then
		return PlaceMath.SPAWN_TOP_Y
	end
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

local function norm(x: number, y: number, z: number): (number, number, number)
	local len = math.sqrt(x * x + y * y + z * z)
	if len < 1e-8 then
		return 0, 0, -1
	end
	return x / len, y / len, z / len
end

-- Perspective frustum test. Vertical FOV 70°, aspect 16:9. ndc in [-margin, margin].
function PlaceMath.inFrustum(
	camX: number,
	camY: number,
	camZ: number,
	lookX: number,
	lookY: number,
	lookZ: number,
	px: number,
	py: number,
	pz: number,
	margin: number?
): boolean
	local fx, fy, fz = norm(lookX - camX, lookY - camY, lookZ - camZ)
	-- right = forward × worldUp
	local rx, ry, rz = fy * 0 - fz * 1, fz * 0 - fx * 0, fx * 1 - fy * 0
	rx, ry, rz = norm(rx, ry, rz)
	-- up = right × forward
	local ux = ry * fz - rz * fy
	local uy = rz * fx - rx * fz
	local uz = rx * fy - ry * fx
	local dx, dy, dz = px - camX, py - camY, pz - camZ
	local depth = dx * fx + dy * fy + dz * fz
	if depth <= 0.05 then
		return false
	end
	local halfV = math.rad(PlaceMath.FOV_Y * 0.5)
	local halfH = math.atan(math.tan(halfV) * PlaceMath.ASPECT)
	local ndcX = ((dx * rx + dy * ry + dz * rz) / depth) / math.tan(halfH)
	local ndcY = ((dx * ux + dy * uy + dz * uz) / depth) / math.tan(halfV)
	local limit = margin or PlaceMath.FRUSTUM_MARGIN
	return math.abs(ndcX) <= limit and math.abs(ndcY) <= limit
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
	return PlaceMath.inFrustum(camX, camY, camZ, lookX, lookY, lookZ, px, py, pz, 1)
end

return PlaceMath
