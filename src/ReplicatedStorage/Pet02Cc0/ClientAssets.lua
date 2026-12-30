--!strict
-- In-flight locks for client mesh/texture creation. Cache only after success.
-- Exhausted slots recover after a cooldown so a later retry can start again.

local ClientAssets = {}

ClientAssets.MAX_TRIES = 3
ClientAssets.COOLDOWN = 2

function ClientAssets.new(): any
	return {
		color = nil,
		colorInflight = false,
		colorError = nil,
		colorTries = 0,
		colorCoolUntil = 0,
		mesh = nil,
		meshInflight = false,
		meshError = nil,
		meshTries = 0,
		meshCoolUntil = 0,
		paints = {},
		meshWaiters = {},
		colorWaiters = {},
		liveVisuals = {},
	}
end

function ClientAssets.markLive(state: any, visual: any)
	state.liveVisuals[visual] = true
end

function ClientAssets.isLive(state: any, visual: any): boolean
	return state.liveVisuals[visual] == true
end

function ClientAssets.dropLive(state: any, visual: any)
	state.liveVisuals[visual] = nil
	state.paints[visual] = nil
end

function ClientAssets.waitMesh(state: any, waiter: any)
	state.meshWaiters[waiter] = true
end

function ClientAssets.waitColor(state: any, waiter: any)
	state.colorWaiters[waiter] = true
end

function ClientAssets.takeMeshWaiters(state: any): { any }
	local list = {}
	for waiter in state.meshWaiters do
		table.insert(list, waiter)
	end
	state.meshWaiters = {}
	return list
end

function ClientAssets.takeColorWaiters(state: any): { any }
	local list = {}
	for waiter in state.colorWaiters do
		table.insert(list, waiter)
	end
	state.colorWaiters = {}
	return list
end

-- Wake or resync only a host that is still bound and still tagged.
function ClientAssets.shouldWakeHost(bound: boolean, tagged: boolean, parented: boolean): boolean
	return bound == true and tagged == true and parented == true
end

function ClientAssets.dropWaiter(state: any, waiter: any)
	state.meshWaiters[waiter] = nil
	state.colorWaiters[waiter] = nil
end

local function beginSlot(
	state: any,
	readyKey: string,
	inflightKey: string,
	triesKey: string,
	errorKey: string,
	coolKey: string,
	now: number
): string
	if state[readyKey] ~= nil then
		return "ready"
	end
	if state[inflightKey] == true then
		return "wait"
	end
	if state[triesKey] >= ClientAssets.MAX_TRIES then
		if now < (state[coolKey] or 0) then
			return "exhausted"
		end
		state[triesKey] = 0
	end
	state[inflightKey] = true
	state[triesKey] += 1
	state[errorKey] = nil
	return "start"
end

function ClientAssets.beginColor(state: any, now: number?): string
	return beginSlot(state, "color", "colorInflight", "colorTries", "colorError", "colorCoolUntil", now or 0)
end

function ClientAssets.commitColor(state: any, image: any)
	state.color = image
	state.colorInflight = false
	state.colorError = nil
	state.colorTries = 0
end

function ClientAssets.failColor(state: any, err: any, now: number?)
	state.color = nil
	state.colorInflight = false
	state.colorError = tostring(err)
	if state.colorTries >= ClientAssets.MAX_TRIES then
		state.colorCoolUntil = (now or 0) + ClientAssets.COOLDOWN
	end
end

function ClientAssets.beginMesh(state: any, now: number?): string
	return beginSlot(state, "mesh", "meshInflight", "meshTries", "meshError", "meshCoolUntil", now or 0)
end

function ClientAssets.commitMesh(state: any, mesh: any)
	state.mesh = mesh
	state.meshInflight = false
	state.meshError = nil
	state.meshTries = 0
end

function ClientAssets.failMesh(state: any, err: any, now: number?)
	state.mesh = nil
	state.meshInflight = false
	state.meshError = tostring(err)
	if state.meshTries >= ClientAssets.MAX_TRIES then
		state.meshCoolUntil = (now or 0) + ClientAssets.COOLDOWN
	end
end

function ClientAssets.beginPaint(state: any, key: any, now: number?): string
	local paint = state.paints[key]
	if paint ~= nil and paint.done == true then
		return "ready"
	end
	if paint ~= nil and paint.inflight == true then
		return "wait"
	end
	local tries = if paint ~= nil then paint.tries else 0
	local coolUntil = if paint ~= nil then paint.coolUntil or 0 else 0
	if tries >= ClientAssets.MAX_TRIES then
		if (now or 0) < coolUntil then
			return "exhausted"
		end
		tries = 0
	end
	state.paints[key] = {
		inflight = true,
		done = false,
		tries = tries + 1,
		error = nil,
		coolUntil = 0,
	}
	return "start"
end

function ClientAssets.commitPaint(state: any, key: any): boolean
	if state.liveVisuals[key] ~= true or state.paints[key] == nil then
		return false
	end
	local paint = state.paints[key]
	paint.inflight = false
	paint.done = true
	paint.error = nil
	state.paints[key] = paint
	return true
end

function ClientAssets.failPaint(state: any, key: any, err: any, now: number?): boolean
	if state.liveVisuals[key] ~= true then
		return false
	end
	local paint = state.paints[key] or { tries = 1 }
	paint.inflight = false
	paint.done = false
	paint.error = tostring(err)
	if paint.tries >= ClientAssets.MAX_TRIES then
		paint.coolUntil = (now or 0) + ClientAssets.COOLDOWN
	end
	state.paints[key] = paint
	return true
end

function ClientAssets.releasePaint(state: any, key: any)
	state.paints[key] = nil
	state.liveVisuals[key] = nil
end

function ClientAssets.paintCount(state: any): number
	local n = 0
	for _ in state.paints do
		n += 1
	end
	return n
end

return ClientAssets
