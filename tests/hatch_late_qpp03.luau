--!strict
-- E-HATCH-LATE-01 / QPP-03: attack the premise that a server receipt seq
-- is the client's request identity. seq is result order only; it cannot
-- prove that a given client cycle has a corresponding result.
-- Production path: real Net-equivalent HatchEgg handling (profile may be
-- absent) -> StateView.build -> StateDiff -> capture -> wire deep copy ->
-- the original Lobby StatePush. Association must come from the FireServer
-- requestId, never a hand-fed pairing.
-- Not launch approval, not Studio PASS, not a final playtest package.
-- Run: lune run tests/hatch_late_qpp03

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local HatchVfx = require("../src/ReplicatedStorage/Shared/HatchVfx") :: any
local StateDiff = require("../src/ReplicatedStorage/Shared/StateDiff") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local EggService = require("../src/Server/EggService") :: any
local RemoteGuard = require("../src/Server/RemoteGuard") :: any
local EggPools = require("../src/ReplicatedStorage/Config/EggPools") :: any

local function check(ok: boolean, message: string)
	if not ok then
		error(message, 2)
	end
end
local function eq(a: any, b: any, message: string)
	if a ~= b then
		error(message .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local SizeTiers = cfg("SizeTiers")
local bundle: any = {
	flags = cfg("FeatureFlags"),
	eggPools = EggPools,
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	sizeTiers = SizeTiers,
	fusions = cfg("Fusions"),
	materials = cfg("Materials"),
	gems = cfg("Gems"),
	products = cfg("Products"),
	constants = constants,
}

local HATCH_BUSY = "抽蛋太快了，请稍候"
local START_TOKENS = constants.STARTER_TOKENS

local function between(src: string, a: string, b: string): string
	local i = string.find(src, a, 1, true)
	check(i ~= nil, "missing start anchor: " .. a)
	local start = (i :: number) + #a
	local j = string.find(src, b, start, true)
	check(j ~= nil, "missing end anchor: " .. b)
	return string.sub(src, start, (j :: number) - 1)
end

local function deepCopy(value: any, seen: any?): any
	if type(value) ~= "table" then
		return value
	end
	local memo = seen or {}
	if memo[value] ~= nil then
		return memo[value]
	end
	local copy = {}
	memo[value] = copy
	for k, v in value do
		copy[deepCopy(k, memo)] = deepCopy(v, memo)
	end
	return copy
end

local function wireCopy(payload: any): any
	return deepCopy(payload)
end

local function captureLast(view: any): any
	if type((StateDiff :: any).capture) == "function" then
		return (StateDiff :: any).capture(view)
	end
	return view
end

----------------------------------------------------------------------
-- Premise observation (locked): FIFO claim of the oldest cycle treats the
-- next server result as belonging to a request that produced no result.
-- This is the QPP-03 counterexample to "seq is request identity."
----------------------------------------------------------------------
do
	HatchVfx.clear()
	HatchVfx.clearEvents()
	check(HatchVfx.tryBegin(), "premise A begin")
	eq(HatchVfx.failTimeout() ~= nil, true, "premise A honest timeout")
	check(HatchVfx.tryBegin(), "premise B begin")
	eq(HatchVfx.claimResult(), "absorb", "FIFO assigns the next result to abandoned A, not pending B")
	eq(HatchVfx.pending, true, "after FIFO absorb, B is still pending (the QPP-03 false-timeout setup)")
	HatchVfx.clear()
	HatchVfx.clearEvents()
	print("qpp03-premise: FIFO seq/order is not client request identity (characterization locked)")
end

----------------------------------------------------------------------
-- Lobby original callbacks (complete StatePush).
----------------------------------------------------------------------
local lobby = fs.readFile("src/Client/Lobby.client.lua")
local pressHeader =
	'local eggHatchButton = button(eggBody, "抽日常蛋（10 蛋币）", nextOrder(), MINT, function()\n'
local skipHeader = "skipHatchButton.MouseButton1Click:Connect(function()\n"
local pressBody = between(lobby, pressHeader, "end)\n\nlocal function clearHost")
local skipBody = between(lobby, skipHeader, "end)\n\nresetHatchUi")
local toastFn = between(lobby, "local function showHatchToast", 'remotes:WaitForChild("StatePush")')
local resetFn = between(lobby, "resetHatchUi = function()", "\nend\n\nlocal function showHatchToast")
local inCombatFn = between(lobby, "local function inCombat(): boolean\n", "\nend\n\nlocal function closeAllPanels")
local syncFn = between(lobby, "syncUi = function()\n", "\nend\n\n-- Egg drawer")
local closeBody = between(
	lobby,
	"close.MouseButton1Click:Connect(function()\n",
	'\tend)\n\tlocal body = Instance.new("ScrollingFrame")'
)
local statePushFn = between(
	lobby,
	'remotes:WaitForChild("StatePush").OnClientEvent:Connect(function(payload)\n',
	'\nend)\n\nremotes:WaitForChild("RequestState"):FireServer()'
)

local fixture = table.concat({
	"local HatchVfx, env = ...",
	"local state = env.state",
	"local stateRev = env.stateRev",
	"local StateDiff = env.StateDiff",
	"local EggPoolsCfg = env.EggPoolsCfg",
	'local selectedEggPool = "starter"',
	"local hint = env.hint",
	"local clientHint",
	"local lastHatchSeq, hatchReceiptsAdopted = 0, false",
	"local busyToken, toastToken = 0, 0",
	"local toast, skipHatchButton, task, fire = env.toast, env.skipButton, env.task, env.fire",
	"local remotes = env.remotes",
	'local openPanel = "egg"',
	"local drawers = { egg = { Visible = true }, pets = { Visible = false } }",
	"local navButtons = { egg = {}, pets = {} }",
	"local startButton, navBar = {}, {}",
	'local GOLD, CREAM = "gold", "cream"',
	"local LobbyZones = { ctaVisible = function() return true end }",
	"local function setCtaPulse() end",
	"local function closeAllPanels() openPanel = nil end",
	"local render = env.render",
	"local UDim2 = { fromOffset = function(...) return { ... } end }",
	"local TweenInfo = { new = function(...) return { ... } end }",
	"local Enum = { EasingStyle = { Back = 1 }, EasingDirection = { Out = 1 } }",
	"local TweenService = { Create = function() return { Play = function() end } end }",
	"local function inCombat(): boolean\n" .. inCombatFn .. "\nend",
	"local function syncUi()\n" .. syncFn .. "\nend",
	"local function resetHatchUi()\n" .. resetFn .. "\nend",
	"local function showHatchToast" .. toastFn,
	"return {",
	"press = function()\n" .. pressBody .. "\nend,",
	"skip = function()\n" .. skipBody .. "\nend,",
	"close = function()\n" .. closeBody .. "\nend,",
	"nav = function(name: string)\n",
	"\topenPanel = if openPanel == name then nil else name\n",
	"\tsyncUi()\n",
	"end,",
	"statepush = function(payload)\n" .. statePushFn .. "\nend,",
	"inspect = function() return state, stateRev, openPanel, clientHint end",
	"}",
}, "\n")

local function hatchCtx(rng: () -> number): any
	return {
		flags = bundle.flags,
		spendSource = "gameplay",
		eggPools = bundle.eggPools,
		pets = bundle.pets,
		rarities = bundle.rarities,
		qualities = bundle.qualities,
		elements = bundle.elements,
		sizeTiers = SizeTiers,
		rng = rng,
	}
end

local function formatSuccess(result: any): string
	local template = bundle.pets.byId[result.pet.pet_id]
	local quality = bundle.qualities.byId[result.quality]
	local element = bundle.elements.byId[result.element]
	local tierRow = bundle.sizeTiers.rowOf(result.size_tier)
	return string.format(
		"抽到 %s · %s · %s · %s · %s",
		template.display_name,
		quality.display_name,
		element.display_name,
		HatchVfx.tierText(tierRow),
		HatchVfx.valueHint()
	)
end

local function appendResult(profile: any, kind: string, line: string, requestId: any)
	if type((Factory :: any).appendHatchResult) == "function" then
		(Factory :: any).appendHatchResult(profile, kind, line, requestId)
		return
	end
	Factory.pushLog(profile, line)
end

-- Production-equivalent HatchEgg handler (Net.lua): allow() first, then
-- profile==nil returns with no receipt; handled requests append a receipt
-- carrying the client requestId when the helper accepts it.
local function session(opts: any?)
	local options = opts or {}
	local profile = Factory.new(constants)
	local last: any = nil
	local rev = 0
	local clock = 0
	local ready = options.ready ~= false
	local guard = RemoteGuard.newCooldowns(function()
		return clock
	end)
	local rngState = 11
	local function rng(): number
		rngState = (rngState * 1103515245 + 12345) % 2147483648
		return rngState / 2147483648
	end
	local lastFire: any = nil
	local lastHandle: any = nil
	local scriptedLine: string? = nil
	local function push(forceFull: boolean?): any?
		if not ready then
			return nil
		end
		local view = StateView.build(profile, bundle, nil, false, { now = 0 })
		local payload: any = nil
		if forceFull == true or last == nil then
			rev += 1
			payload = { full = true, view = view, rev = rev }
		else
			local patch = StateDiff.diff(last, view)
			if patch == nil then
				return nil
			end
			rev += 1
			payload = { full = false, patch = patch, rev = rev }
		end
		last = captureLast(view)
		return wireCopy(payload)
	end
	local function handle(poolId: any, requestId: any): any
		lastFire = { poolId = poolId, requestId = requestId }
		-- Same order as Net.lua: allow() even if the profile is not ready.
		if not guard.allow(1, "hatch", 0.35) then
			if ready then
				appendResult(profile, "fail", HATCH_BUSY, requestId)
				lastHandle = { handled = true, ok = false, reason = "hatch_busy", requestId = requestId }
				return lastHandle
			end
			lastHandle = { handled = false, ok = false, reason = "hatch_busy", requestId = requestId }
			return lastHandle
		end
		if not ready then
			lastHandle = { handled = false, ok = false, reason = "no_profile", requestId = requestId }
			return lastHandle
		end
		local id = if type(poolId) == "string" and poolId ~= "" then poolId else "starter"
		if scriptedLine ~= nil then
			local line = scriptedLine
			scriptedLine = nil
			profile.egg_tokens -= 10
			Factory.addPet(profile, {
				pet_id = "cotton_sheep",
				quality_mutation = "Normal",
				element_mutation = "None",
				size_tier = 3,
				level = 1,
			})
			appendResult(profile, "success", line, requestId)
			lastHandle = { handled = true, ok = true, requestId = requestId, line = line }
			return lastHandle
		end
		local result = EggService.hatch(profile, id, hatchCtx(rng))
		if result.ok then
			local line = formatSuccess(result)
			appendResult(profile, "success", line, requestId)
			lastHandle = { handled = true, ok = true, requestId = requestId, line = line }
			return lastHandle
		end
		appendResult(profile, "fail", result.reason or "fail", requestId)
		lastHandle = { handled = true, ok = false, reason = result.reason, requestId = requestId }
		return lastHandle
	end
	return {
		profile = profile,
		setClock = function(t: number)
			clock = t
		end,
		clock = function(): number
			return clock
		end,
		ready = function(): boolean
			return ready
		end,
		load = function()
			ready = true
		end,
		unload = function()
			ready = false
		end,
		push = push,
		handle = handle,
		lastFire = function(): any
			return lastFire
		end,
		lastHandle = function(): any
			return lastHandle
		end,
		setScriptedLine = function(line: string)
			scriptedLine = line
		end,
		seedHistory = function(kind: string, line: string, count: number)
			for _ = 1, count do
				appendResult(profile, kind, line, nil)
			end
		end,
	}
end

local function visible(env: any): boolean
	return env.toast.Visible == true and env.skipButton.Visible == true
end

local function receiptSeqs(view: any): { number }
	local list = {}
	local receipts = if type(view) == "table" then view.hatchReceipts else nil
	if type(receipts) ~= "table" then
		return list
	end
	for _, receipt in receipts do
		if type(receipt) == "table" and type(receipt.seq) == "number" then
			table.insert(list, receipt.seq)
		end
	end
	table.sort(list)
	return list
end

local function rig(svc: any)
	local now = 0
	local timers: { { at: number, fn: () -> () } } = {}
	local sends = 0
	local requests = 0
	local renders = 0
	local env = {
		state = nil,
		stateRev = nil,
		StateDiff = StateDiff,
		EggPoolsCfg = EggPools,
		hint = {},
		toast = { Visible = false, Text = "" },
		skipButton = { Visible = false },
		render = function()
			renders += 1
		end,
		fire = function(name: string, poolId: any, requestId: any)
			check(name == "HatchEgg", "only HatchEgg is fired")
			sends += 1
			-- Real wire: the same arguments the original press handed FireServer
			-- go into the Net-equivalent handler. No invented pairing.
			svc.setClock(now)
			svc.handle(poolId, requestId)
		end,
		remotes = {
			WaitForChild = function(_, name: string)
				check(name == "RequestState", "only RequestState is requested")
				return {
					FireServer = function()
						requests += 1
					end,
				}
			end,
		},
		task = {
			delay = function(dt: number, fn: () -> ())
				table.insert(timers, { at = now + dt, fn = fn })
			end,
		},
	}
	HatchVfx.clear()
	HatchVfx.clearEvents()
	local h = luau.load(fixture, { debugName = "hatch-late-qpp03-callbacks" })(HatchVfx, env)
	local function advance(to: number)
		while true do
			local idx = nil
			local at = math.huge
			for i, timer in timers do
				if timer.at <= to and timer.at < at then
					idx = i
					at = timer.at
				end
			end
			if idx == nil then
				break
			end
			local timer = table.remove(timers, idx :: number)
			now = timer.at
			svc.setClock(now)
			timer.fn()
		end
		now = to
		svc.setClock(now)
	end
	return h, env, advance, function()
		return sends, requests, renders, now
	end
end

local executed: { { name: string, method: string, ran: boolean, ok: boolean, border: string } } = {}
local function note(name: string, method: string, ran: boolean, ok: boolean, border: string)
	table.insert(executed, { name = name, method = method, ran = ran, ok = ok, border = border })
	print(
		string.format(
			"qpp03-case %s ran=%s ok=%s method=%s border=%s",
			name,
			tostring(ran),
			tostring(ok),
			method,
			border
		)
	)
end

----------------------------------------------------------------------
-- QPP-03: unready A, no receipt, honest timeout, empty first full, then B.
----------------------------------------------------------------------
do
	local name = "unready-A-then-B-success"
	local method = "profile nil on A (no receipt), EG-08, load + empty full, B success via real fire args"
	local svc = session({ ready = false })
	local h, env, advance, counts = rig(svc)
	eq(svc.push(), nil, "QPP-03 no packet before profile load")
	h.press()
	local handledA = svc.lastHandle()
	eq(handledA.handled, false, "QPP-03 A unhandled")
	eq(#svc.profile.pets, 0, "QPP-03 A invented no reward")
	eq(HatchVfx.pending, true, "QPP-03 A pending")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	eq(HatchVfx.busy, false, "QPP-03 A honest timeout allowed")
	eq(env.hint.Text, HatchVfx.TIMEOUT_LINE, "QPP-03 A timeout hint")
	svc.load()
	advance(1.8)
	local baseline = svc.push(true)
	check(baseline ~= nil and baseline.full == true, "QPP-03 first full after load")
	eq(#receiptSeqs(baseline.view), 0, "QPP-03 first full has empty receipts; A was not invented")
	eq(baseline.view.eggTokens, START_TOKENS, "QPP-03 baseline tokens")
	h.statepush(baseline)
	advance(2.0)
	h.press()
	local handledB = svc.lastHandle()
	eq(handledB.handled, true, "QPP-03 B handled")
	eq(handledB.ok, true, "QPP-03 B success")
	eq(#svc.profile.pets, 1, "QPP-03 server pet")
	eq(svc.profile.egg_tokens, START_TOKENS - 10, "QPP-03 server debit")
	local delta = svc.push()
	check(delta ~= nil and delta.full == false, "QPP-03 B delta")
	check(delta.patch.hatchReceipts ~= nil or delta.patch.log ~= nil, "QPP-03 B result is on the wire")
	advance(2.1)
	h.statepush(delta)
	local state = h.inspect()
	eq(state.eggTokens, START_TOKENS - 10, "QPP-03 client tokens")
	eq(#state.pets, 1, "QPP-03 client pet (reward not lost)")
	eq(HatchVfx.pending, false, "QPP-03 B pending consumed; A's abandoned must not swallow B")
	check(visible(env), "QPP-03 B presents toast+skip")
	eq(HatchVfx.busy, true, "QPP-03 B busy during presentation")
	local blockedAfterB = HatchVfx.countEvents("hatch_blocked")
	advance(3.7)
	eq(HatchVfx.pending, false, "QPP-03 B still consumed at 3.7s")
	eq(HatchVfx.busy, false, "QPP-03 B toast window ended naturally")
	eq(HatchVfx.countEvents("hatch_blocked"), blockedAfterB, "QPP-03 B must not fire a second EG-08 at 3.7s")
	note(name, method, true, true, "QA timeline 0/1.7/1.8/2.0/2.1/3.7; no invented A receipt, no reorder")
end

----------------------------------------------------------------------
-- Same setup, B is a rate-limit / business fail rather than a success.
----------------------------------------------------------------------
do
	local name = "unready-A-then-B-fail"
	local method = "unready A timeout + empty full, then a handled fail for B"
	local svc = session({ ready = false })
	local h, env, advance, counts = rig(svc)
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	svc.load()
	h.statepush(svc.push(true))
	-- Drive a handled fail: drain tokens so B cannot afford the hatch.
	svc.profile.egg_tokens = 0
	advance(2.0)
	h.press()
	local handledB = svc.lastHandle()
	eq(handledB.handled, true, "B fail is a handled result")
	eq(handledB.ok, false, "B did not succeed")
	eq(#svc.profile.pets, 0, "B fail grants no pet")
	local payload = svc.push()
	check(payload ~= nil, "B fail still emits a packet")
	h.statepush(payload)
	eq(HatchVfx.pending, false, "B fail consumed, not swallowed by A")
	eq(HatchVfx.busy, false, "B fail released busy")
	check(not visible(env), "B fail is not a success toast")
	note(name, method, true, true, "handled fail after unready A; still no invented A receipt")
end

----------------------------------------------------------------------
-- First full already contains the active request's result (no prior empty baseline).
----------------------------------------------------------------------
do
	local name = "first-full-contains-active-result"
	local method = "load, press B before any StatePush; first packet is a full that includes seq1"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	-- Profile is ready but the client has not yet received a baseline.
	h.press()
	eq(svc.lastHandle().handled, true, "active hatch handled before first push")
	local full = svc.push(true)
	check(full ~= nil and full.full == true, "first packet is full")
	local seqs = receiptSeqs(full.view)
	check(#seqs >= 1, "first full carries the active receipt")
	h.statepush(full)
	eq(HatchVfx.pending, false, "active result in the first full is consumed, not adopted away")
	check(visible(env), "active first-full result presents")
	eq(#h.inspect().pets, 1, "reward applied")
	note(name, method, true, true, "must not treat first snapshot as a blanket historical adopt")
end

----------------------------------------------------------------------
-- First full with historical receipts must not replay them.
----------------------------------------------------------------------
do
	local name = "first-full-history-not-replayed"
	local method = "seed two historical receipts, first full, no client cycle"
	local svc = session({ ready = true })
	svc.seedHistory("success", "抽到 历史 · 体型 大 ×1.8", 2)
	local h, env, advance, counts = rig(svc)
	local full = svc.push(true)
	check(#receiptSeqs(full.view) == 2, "history present on first full")
	h.statepush(full)
	eq(HatchVfx.pending, false, "no cycle was waiting")
	check(not visible(env), "historical receipts are not replayed as a toast")
	note(name, method, true, true, "baseline adopt of unmatched history, no present")
end

----------------------------------------------------------------------
-- Several unhandled cycles must not steal a later handled result.
----------------------------------------------------------------------
do
	local name = "multiple-unhandled-then-B"
	local method = "two unready presses time out, load, empty full, then B success"
	local svc = session({ ready = false })
	local h, env, advance, counts = rig(svc)
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS + 0.01)
	eq(HatchVfx.busy, false, "A1 timed out")
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS * 2 + 0.2)
	eq(HatchVfx.busy, false, "A2 timed out")
	svc.load()
	h.statepush(svc.push(true))
	h.press()
	eq(svc.lastHandle().ok, true, "B handled")
	h.statepush(svc.push())
	eq(HatchVfx.pending, false, "B not swallowed by either leftover A")
	check(visible(env), "B presents")
	eq(#h.inspect().pets, 1, "one reward")
	note(name, method, true, true, "two no-result cycles, one later handled receipt")
end

----------------------------------------------------------------------
-- Close/timeout A, B already started, late A must not take B; B's own result presents.
-- (A was handled; its late packet arrives after B started.)
----------------------------------------------------------------------
do
	local name = "late-A-after-B-started"
	local method = "handled A, timeout, press B, deliver A then B on the wire"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	eq(svc.lastHandle().ok, true, "A handled")
	local payloadA = svc.push()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	h.press()
	eq(svc.lastHandle().ok, true, "B handled")
	local payloadB = svc.push()
	h.statepush(payloadA)
	eq(HatchVfx.pending, true, "late A absorbed, B still pending")
	eq(HatchVfx.busy, true, "B lock held")
	check(not visible(env), "late A does not present over B")
	h.statepush(payloadB)
	eq(HatchVfx.pending, false, "B consumed")
	check(visible(env), "B presents")
	eq(#h.inspect().pets, 2, "both rewards applied")
	note(name, method, true, true, "send-order packets; identity, not FIFO offset")
end

----------------------------------------------------------------------
-- Prior matrix, all on the real fire->handle->push->wire->StatePush path.
----------------------------------------------------------------------
do
	local name = "normal-delta-success"
	local method = "ready baseline, press (auto handle), delta, original StatePush"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	eq(svc.lastHandle().ok, true, "S1 handled")
	local payload = svc.push()
	check(payload ~= nil and payload.full == false, "S1 delta")
	check(payload.patch.log ~= nil or payload.patch.hatchReceipts ~= nil, "S1 carries result")
	advance(0.2)
	h.statepush(payload)
	eq(h.inspect().eggTokens, START_TOKENS - 10, "S1 tokens")
	eq(#h.inspect().pets, 1, "S1 pet")
	eq(HatchVfx.pending, false, "S1 consumed")
	check(visible(env), "S1 presents")
	advance(0.2 + HatchVfx.TOAST_SECONDS - 0.01)
	eq(HatchVfx.busy, true, "S1 still busy")
	advance(0.2 + HatchVfx.TOAST_SECONDS + 0.01)
	eq(HatchVfx.busy, false, "S1 natural release")
	check(env.hint.Text ~= HatchVfx.TIMEOUT_LINE, "S1 no false timeout")
	note(name, method, true, true, "default delta after a single successful HatchEgg")
end

do
	local name = "log-only-rate-limit-fail"
	local method = "second press inside 0.35s hits allow(); fail receipt on the wire"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	h.statepush(svc.push())
	h.skip()
	svc.setClock(0.05)
	advance(0.05)
	h.press()
	eq(svc.lastHandle().reason, "hatch_busy", "rate-limit")
	eq(#svc.profile.pets, 1, "no second pet")
	eq(svc.profile.egg_tokens, START_TOKENS - 10, "no second debit")
	local failPayload = svc.push()
	check(failPayload ~= nil, "fail packet emitted")
	h.statepush(failPayload)
	eq(HatchVfx.pending, false, "fail consumed")
	eq(HatchVfx.busy, false, "fail released")
	check(not visible(env), "fail is not a success toast")
	note(name, method, true, true, "0.35s hatch_busy; no invented success")
end

do
	local name = "merged-two-results-full"
	local method = "close-abandon handled A, rate-limit B, one full carries both receipts"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	eq(svc.lastHandle().ok, true, "A success")
	h.close()
	h.nav("egg")
	advance(0.05)
	h.press()
	eq(svc.lastHandle().reason, "hatch_busy", "B busy")
	local full = svc.push(true)
	h.statepush(full)
	eq(h.inspect().eggTokens, START_TOKENS - 10, "reward kept")
	eq(#h.inspect().pets, 1, "one pet")
	eq(HatchVfx.pending, false, "both receipts consumed")
	eq(HatchVfx.busy, false, "no leftover busy")
	check(not visible(env), "abandoned A leaves no dead skip; B is a fail")
	note(name, method, true, true, "one full, two receipts, identity not last-line")
end

do
	local name = "identical-text-12-line-cap"
	local method = "12 identical historical lines, 13th identical uses the fire requestId"
	local svc = session({ ready = true })
	local line = "抽到 重复 · 体型 大 ×1.8"
	svc.seedHistory("success", line, 12)
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	svc.setScriptedLine(line)
	h.press()
	eq(svc.lastHandle().ok, true, "13th handled")
	local payload = svc.push()
	check(payload ~= nil, "13th delta sent")
	h.statepush(payload)
	eq(HatchVfx.pending, false, "13th identical+truncated result consumed")
	check(visible(env), "13th presents")
	eq(#h.inspect().log, 12, "display log stays capped at 12")
	note(name, method, true, true, "request identity, not last-equals-last log text")
end

do
	local name = "close-then-late-delta-success"
	local method = "press+handle, close, deliver the real success delta"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	local payload = svc.push()
	h.close()
	h.nav("egg")
	advance(0.2)
	h.statepush(payload)
	eq(#h.inspect().pets, 1, "reward kept")
	check(not visible(env), "no dead skip")
	eq(HatchVfx.pending, false, "abandoned cycle absorbed by its own result")
	note(name, method, true, true, "late success is a real delayed delta")
end

do
	local name = "timeout-then-late-delta-success"
	local method = "EG-08, then the already-handled success delta"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	local payload = svc.push()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	eq(HatchVfx.busy, false, "timeout released")
	h.statepush(payload)
	eq(#h.inspect().pets, 1, "reward kept")
	check(not visible(env), "no dead skip")
	eq(HatchVfx.pending, false, "absorbed")
	note(name, method, true, true, "late delta must not false-present")
end

do
	local name = "duplicate-full-and-stale-rev"
	local method = "success, skip, repeat full, then older rev"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	h.statepush(svc.push())
	h.skip()
	local reveals = HatchVfx.countEvents("hatch_reveal")
	h.statepush(svc.push(true))
	eq(HatchVfx.countEvents("hatch_reveal"), reveals, "repeat full does not re-present")
	local state, rev = h.inspect()
	local keptPets, keptRev = #state.pets, rev
	h.statepush({ full = true, rev = 1, view = { eggTokens = 80, log = { "初始" }, pets = {} } })
	state, rev = h.inspect()
	eq(rev, keptRev, "stale rev ignored")
	eq(#state.pets, keptPets, "pets not rewound")
	note(name, method, true, true, "idempotent consume; stale full rejected")
end

do
	local name = "gap-then-full-resync"
	local method = "consumed success, non-consecutive delta, RequestState, full"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	h.statepush(svc.push())
	h.skip()
	local reveals = HatchVfx.countEvents("hatch_reveal")
	local _, requests = counts()
	h.statepush({ full = false, rev = 99, patch = { coins = 1 } })
	local _, requests2 = counts()
	eq(requests2, requests + 1, "gap asks for full")
	h.statepush(svc.push(true))
	eq(HatchVfx.countEvents("hatch_reveal"), reveals, "resync does not replay")
	eq(#h.inspect().pets, 1, "pets kept")
	note(name, method, true, true, "rev-gap RequestState; unmatched history not replayed")
end

do
	local name = "old-timer-isolation"
	local method = "success+skip, new press, advance inside the new EG-08 window"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	h.statepush(svc.push())
	h.skip()
	local _, _, _, t0 = counts()
	h.press()
	eq(HatchVfx.pending, true, "new pending")
	advance(t0 + 1.3)
	eq(HatchVfx.pending, true, "old timers do not clear the new cycle")
	eq(counts(), 2, "no extra send")
	note(name, method, true, true, "GS2-12 timer token control")
end

do
	local name = "unhandled-request-honest-timeout"
	local method = "ready baseline but handler forced off; press, no receipt, EG-08"
	local svc = session({ ready = true })
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	svc.unload()
	h.press()
	eq(svc.lastHandle().handled, false, "no server handle")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS + 0.01)
	eq(HatchVfx.busy, false, "honest timeout")
	eq(#svc.profile.pets, 0, "no invented reward")
	svc.load()
	eq(svc.push(), nil, "no packet; nothing changed after reload")
	note(name, method, true, true, "unhandled requests do not invent receipts")
end

----------------------------------------------------------------------
-- Bounded receipt ring: dropped history is gone; do not claim infinite recall.
----------------------------------------------------------------------
do
	local name = "bounded-receipt-ring-drops-history"
	local method = "33 handled results with no client view; first full keeps 32, seq 1 is gone"
	local svc = session({ ready = true })
	local cap = (Factory :: any).HATCH_RECEIPT_CAP or 32
	local line = "抽到 环 · 体型 大 ×1.8"
	svc.seedHistory("success", line, cap + 1)
	local h, env, advance, counts = rig(svc)
	local full = svc.push(true)
	local seqs = receiptSeqs(full.view)
	eq(#seqs, cap, "ring holds the cap, not cap+1")
	eq(seqs[1], 2, "oldest seq 1 was dropped")
	eq(seqs[#seqs], cap + 1, "newest seq is kept")
	h.statepush(full)
	check(not visible(env), "dropped+remaining history is not replayed")
	note(name, method, true, true, "bounded cache is not infinite completeness; seq1 cannot be recovered from the ring")
end

print("hatch_late_qpp03 matrix complete")
for _, row in executed do
	if not row.ok then
		error("matrix row not ok: " .. row.name, 2)
	end
end
print("hatch_late_qpp03 ok")
