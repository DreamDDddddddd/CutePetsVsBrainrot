--!strict
-- Pure-visual hatch feedback helpers. No gameplay numbers: reads SizeTiers rows only.

local HatchVfx = {}

HatchVfx.POP_PEAK = 1.18
HatchVfx.POP_UP_SECONDS = 0.12
HatchVfx.POP_DOWN_SECONDS = 0.22
HatchVfx.TOAST_SECONDS = 1.3
HatchVfx.BUSY_SECONDS = 1.3
HatchVfx.CONTINUOUS_N = 5 -- EG-05: N1, continuous hatch count the acceptance runs.
HatchVfx.FAIL_TIMEOUT_SECONDS = HatchVfx.BUSY_SECONDS + 0.4 -- EG-08: no reply by then = timeout hint.
HatchVfx.TIMEOUT_LINE = "抽蛋超时，请重试"

HatchVfx.lastEvents = {} :: { { name: string, payload: any, t: number } }
HatchVfx.activeFx = 0
HatchVfx.busy = false
HatchVfx.pending = false -- EG-08: HatchEgg fired, no success/fail reply yet.
-- QPP-01 / E-HATCH-LATE-01: each tryBegin enqueues a cycle. Close or EG-08 timeout
-- abandons it so a late StatePush can update authoritative state without presenting
-- or releasing a newer cycle. clear() abandons; clearEvents() also drops the queue
-- (test isolation). This is ownership, not a longer timer.
local cycles: { { status: string, requestId: string? } } = {}
local MAX_EVENTS = 64
local clientRequestSerial = 0
HatchVfx.lastRequestId = nil :: string?

local function assignRequestId(requestId: any): string
	if
		type(requestId) == "string"
		and #requestId > 0
		and #requestId <= 32
		and string.match(requestId, "^[%w_%-]+$") ~= nil
	then
		return requestId
	end
	clientRequestSerial += 1
	return "h" .. tostring(clientRequestSerial)
end

local function abandonPending()
	for _, cycle in cycles do
		if cycle.status == "pending" then
			cycle.status = "abandoned"
		end
	end
end

local function popOldest(status: string): boolean
	for index, cycle in cycles do
		if cycle.status == status then
			table.remove(cycles, index)
			return true
		end
	end
	return false
end

-- Events: hatch_open, hatch_reveal, hatch_toast, hatch_clear, hatch_begin, hatch_blocked, hatch_ready.
function HatchVfx.emit(name: string, payload: any?)
	local events = HatchVfx.lastEvents
	table.insert(events, { name = name, payload = payload, t = os.clock() })
	if #events > MAX_EVENTS then
		table.remove(events, 1)
	end
end

function HatchVfx.clearEvents()
	table.clear(HatchVfx.lastEvents)
	table.clear(cycles)
end

function HatchVfx.countEvents(name: string): number
	local n = 0
	for _, e in HatchVfx.lastEvents do
		if e.name == name then
			n += 1
		end
	end
	return n
end

-- EG-02: lid-open placeholder (event only; art comes later).
function HatchVfx.openLid(parent: any?, payload: any?)
	HatchVfx.activeFx += 1
	HatchVfx.emit("hatch_open", payload)
end

-- EG-03: reveal moment.
function HatchVfx.reveal(parent: any?, payload: any?)
	HatchVfx.activeFx += 1
	HatchVfx.emit("hatch_reveal", payload)
end

-- EG-04: tier toast; tierText stays the single source of the wording.
function HatchVfx.toastTier(row: any): string
	local text = HatchVfx.tierText(row)
	HatchVfx.emit("hatch_toast", { tierText = text })
	return text
end

-- EG-06: busy lock. A second hatch while busy is blocked, not queued.
function HatchVfx.tryBegin(requestId: any): boolean
	if HatchVfx.busy then
		HatchVfx.emit("hatch_blocked", { reason = "busy" })
		return false
	end
	HatchVfx.busy = true
	HatchVfx.pending = true
	-- requestId is correlation only. Invalid or missing values get a
	-- session-local id. This never changes rewards or prices.
	local id = assignRequestId(requestId)
	HatchVfx.lastRequestId = id
	table.insert(cycles, { status = "pending", requestId = id })
	HatchVfx.emit("hatch_begin", nil)
	return true
end

function HatchVfx.endBusy()
	HatchVfx.busy = false
	HatchVfx.emit("hatch_ready", nil)
end

-- E-GACHA-SHOW-03 / GS2-12: skip the remaining presentation only. Never re-hatches, never touches the
-- server result. Only valid after the server replied (busy and not pending); otherwise ignored.
-- Releases the busy lock so the next hatch may start; a repeat skip is a no-op.
function HatchVfx.skip(): boolean
	if not HatchVfx.busy or HatchVfx.pending then
		HatchVfx.emit("hatch_skip_ignored", { busy = HatchVfx.busy, pending = HatchVfx.pending })
		return false
	end
	HatchVfx.activeFx = 0
	HatchVfx.emit("hatch_skip", nil)
	HatchVfx.endBusy()
	return true
end

-- EG-05: a completed cycle (open+reveal+toast) reclaims its fx so continuous hatching never piles up.
function HatchVfx.finishCycle()
	HatchVfx.activeFx = 0
	HatchVfx.pending = false
	popOldest("pending")
	HatchVfx.emit("hatch_finish", nil)
end

-- A failure reply that belongs to the still-pending cycle: drop that cycle only.
function HatchVfx.resolveFail()
	HatchVfx.pending = false
	popOldest("pending")
end

-- Bind a newly observed result to a client cycle.
-- When requestId is present, match that cycle only: seq/FIFO order is not
-- request identity (QPP-03). When requestId is omitted, keep the legacy
-- oldest-cycle path for last-line StatePush and existing unit tests.
-- "present": cycle is still waiting; caller should run the normal toast/fail UI.
-- "absorb": cycle was cancelled or timed out; apply state only, do not present
--           and do not bump tokens / endBusy on a newer cycle.
-- "none": no matching cycle is waiting (e.g. historical sync, or an id with
--         no in-flight request).
function HatchVfx.claimResult(requestId: any): string
	if type(requestId) == "string" and requestId ~= "" then
		for index, cycle in cycles do
			if cycle.requestId == requestId then
				if cycle.status == "pending" then
					return "present"
				end
				table.remove(cycles, index)
				return "absorb"
			end
		end
		return "none"
	end
	if #cycles == 0 then
		return "none"
	end
	if cycles[1].status == "pending" then
		return "present"
	end
	table.remove(cycles, 1)
	return "absorb"
end

-- EG-08: no success/fail reply in time. Returns the hint, or nil if already resolved. Never opens/reveals.
function HatchVfx.failTimeout(): string?
	if not HatchVfx.pending then
		return nil
	end
	abandonPending()
	HatchVfx.pending = false
	HatchVfx.activeFx = 0
	HatchVfx.noteBlocked("timeout")
	HatchVfx.endBusy()
	return HatchVfx.TIMEOUT_LINE
end

function HatchVfx.noteBlocked(reason: string)
	HatchVfx.emit("hatch_blocked", { reason = reason })
end

-- Net.lua REASONS strings a hatch can push (plus the client timeout line).
HatchVfx.FAIL_MARKERS = {
	"蛋币不够",
	"抽蛋太快",
	"宠物太多了",
	"这个蛋池还没开",
	"抽蛋未开放",
	"蛋池是空的",
	"请求无效",
	"抽蛋超时",
}

-- EG-07/06/08: server failure lines (not enough tokens / too fast) that must show a hint, never a reveal.
function HatchVfx.isFailLine(line: any): boolean
	if type(line) ~= "string" then
		return false
	end
	for _, marker in HatchVfx.FAIL_MARKERS do
		if string.find(line, marker, 1, true) ~= nil then
			return true
		end
	end
	return false
end

-- Last log line if it is a fail line and new vs the previous snapshot.
function HatchVfx.newFailLine(prevLog: { any }?, log: { any }?): string?
	if log == nil or #log == 0 then
		return nil
	end
	local last = log[#log]
	if not HatchVfx.isFailLine(last) then
		return nil
	end
	if prevLog ~= nil and #prevLog == #log and prevLog[#prevLog] == last then
		return nil
	end
	return last :: string
end

-- EG-09: drawer close / reset. EG-05: activeFx never piles up past a clear.
function HatchVfx.clear()
	abandonPending()
	HatchVfx.busy = false
	HatchVfx.pending = false
	HatchVfx.activeFx = 0
	HatchVfx.emit("hatch_clear", nil)
end

-- "大 · ×1.8" style tier hint for logs / toast.
function HatchVfx.tierText(row: any): string
	return string.format("体型 %s ×%.1f", row.display_name, row.display_scale)
end

-- E-SIZE-VALUE-01 / ST-13: economy wording only (bigger = more valuable).
-- Never imply HP / damage. Tier text above is unchanged (tests + parseLogLine pin it).
HatchVfx.VALUE_HINT = "更大更值钱"
function HatchVfx.valueHint(): string
	return HatchVfx.VALUE_HINT
end

-- Returns the tier hint if the line is a hatch log line ("抽到 ... · 体型 X ×s"), else nil.
function HatchVfx.parseLogLine(line: any): string?
	if type(line) ~= "string" or string.sub(line, 1, 6) ~= "抽到" then
		return nil
	end
	local hint = string.match(line, "体型 [^·]+")
	return hint
end

-- Last hatch line in a log if it is new vs the previous log snapshot.
function HatchVfx.newHatchLine(prevLog: { any }?, log: { any }?): string?
	if log == nil or #log == 0 then
		return nil
	end
	local last = log[#log]
	if HatchVfx.parseLogLine(last) == nil then
		return nil
	end
	if prevLog ~= nil and #prevLog == #log and prevLog[#prevLog] == last then
		return nil
	end
	return last :: string
end

return HatchVfx
