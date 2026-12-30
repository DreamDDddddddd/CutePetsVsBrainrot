--!strict
-- In-flight locks for client mesh/texture creation. Cache only after success.

local ClientAssets = {}

ClientAssets.MAX_TRIES = 3

function ClientAssets.new(): any
	return {
		color = nil,
		colorInflight = false,
		colorError = nil,
		colorTries = 0,
		mesh = nil,
		meshInflight = false,
		meshError = nil,
		meshTries = 0,
		paints = {},
	}
end

local function beginSlot(state: any, readyKey: string, inflightKey: string, triesKey: string, errorKey: string): string
	if state[readyKey] ~= nil then
		return "ready"
	end
	if state[inflightKey] == true then
		return "wait"
	end
	if state[triesKey] >= ClientAssets.MAX_TRIES then
		return "exhausted"
	end
	state[inflightKey] = true
	state[triesKey] += 1
	state[errorKey] = nil
	return "start"
end

function ClientAssets.beginColor(state: any): string
	return beginSlot(state, "color", "colorInflight", "colorTries", "colorError")
end

function ClientAssets.commitColor(state: any, image: any)
	state.color = image
	state.colorInflight = false
	state.colorError = nil
end

function ClientAssets.failColor(state: any, err: any)
	state.color = nil
	state.colorInflight = false
	state.colorError = tostring(err)
end

function ClientAssets.beginMesh(state: any): string
	return beginSlot(state, "mesh", "meshInflight", "meshTries", "meshError")
end

function ClientAssets.commitMesh(state: any, mesh: any)
	state.mesh = mesh
	state.meshInflight = false
	state.meshError = nil
end

function ClientAssets.failMesh(state: any, err: any)
	state.mesh = nil
	state.meshInflight = false
	state.meshError = tostring(err)
end

function ClientAssets.beginPaint(state: any, key: string): string
	local paint = state.paints[key]
	if paint ~= nil and paint.done == true then
		return "ready"
	end
	if paint ~= nil and paint.inflight == true then
		return "wait"
	end
	local tries = if paint ~= nil then paint.tries else 0
	if tries >= ClientAssets.MAX_TRIES then
		return "exhausted"
	end
	state.paints[key] = {
		inflight = true,
		done = false,
		tries = tries + 1,
		error = nil,
	}
	return "start"
end

function ClientAssets.commitPaint(state: any, key: string)
	local paint = state.paints[key] or { tries = 1 }
	paint.inflight = false
	paint.done = true
	paint.error = nil
	state.paints[key] = paint
end

function ClientAssets.failPaint(state: any, key: string, err: any)
	local paint = state.paints[key] or { tries = 1 }
	paint.inflight = false
	paint.done = false
	paint.error = tostring(err)
	state.paints[key] = paint
end

return ClientAssets
