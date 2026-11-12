--!strict
-- E-HATCH-LATE-01 / QPP-02: attack the shared premise
-- "every sent hatch request produces an authoritative result the client can
-- identify item-by-item and consume."
-- Production path: real StateView.build + StateDiff + lastView capture +
-- EggService/RemoteGuard + wire deep copy + the original Lobby StatePush.
-- Not launch approval, not Studio PASS, not a final playtest package.
-- Run: lune run tests/hatch_late_qpp02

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

-- Wire copy simulates RemoteEvent serialization: a deep copy, never a live alias.
local function wireCopy(payload: any): any
	return deepCopy(payload)
end

-- Production lastView capture. Before the snapshot fix this falls back to the
-- live reference assignment in Net.lua (lastView[uid] = view), which is the
-- QPP-02 counterexample. After the fix it must use the production helper.
local function captureLast(view: any): any
	if type((StateDiff :: any).capture) == "function" then
		return (StateDiff :: any).capture(view)
	end
	return view
end

----------------------------------------------------------------------
-- Premise observation (locked): the lastView=view alias hides log mutations.
-- This is the QPP-02 counterexample to "every result is visible to the client."
----------------------------------------------------------------------
do
	local p = Factory.new(constants)
	p.egg_tokens = 1000
	local live = { eggTokens = p.egg_tokens, log = p.log, pets = {} }
	Factory.pushLog(p, "抽到 探针 · 体型 大 ×1.8")
	p.egg_tokens = 990
	local nextLive = { eggTokens = p.egg_tokens, log = p.log, pets = { "甲" } }
	local aliasedLast = live -- Net's lastView[uid] = view
	local patch = StateDiff.diff(aliasedLast, nextLive)
	eq(patch == nil or patch.log == nil, true, "alias lastView hides log mutations (QPP-02 premise failure)")
	check(patch ~= nil and patch.eggTokens == 990, "alias lastView can still see scalar token changes")
	print("qpp02-premise: alias lastView hides log (characterization locked)")
end

----------------------------------------------------------------------
-- Lobby original callbacks (complete StatePush, not a last-line-only stub).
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

-- Record a hatch outcome the same way production will (and currently via pushLog).
local function recordOutcome(profile: any, kind: string, line: string, requestId: any)
	if type((Factory :: any).appendHatchResult) == "function" then
		(Factory :: any).appendHatchResult(profile, kind, line, requestId)
		return
	end
	Factory.pushLog(profile, line)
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
		fire = function(name: string, _poolId: any, requestId: any)
			check(name == "HatchEgg", "only HatchEgg is fired")
			sends += 1
			-- Association comes from the original press FireServer args.
			if svc ~= nil and svc.setRequestId ~= nil then
				svc.setRequestId(requestId)
			end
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
	local h = luau.load(fixture, { debugName = "hatch-late-qpp02-callbacks" })(HatchVfx, env)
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
			timer.fn()
		end
		now = to
	end
	return h, env, advance, function()
		return sends, requests, renders, now
	end
end

local function visible(env: any): boolean
	return env.toast.Visible == true and env.skipButton.Visible == true
end

-- Server session: real StateView + lastView capture + wire copy.
local function session()
	local profile = Factory.new(constants)
	profile.egg_tokens = 1000
	local last: any = nil
	local rev = 0
	local clock = 0
	local guard = RemoteGuard.newCooldowns(function()
		return clock
	end)
	local rngState = 11
	local function rng(): number
		rngState = (rngState * 1103515245 + 12345) % 2147483648
		return rngState / 2147483648
	end
	local function push(forceFull: boolean?): any?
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
	local pendingRequestId: any = nil
	return {
		profile = profile,
		guard = guard,
		setClock = function(t: number)
			clock = t
		end,
		setRequestId = function(requestId: any)
			pendingRequestId = requestId
		end,
		push = push,
		hatch = function(): (boolean, string?)
			if not guard.allow(1, "hatch", 0.35) then
				recordOutcome(profile, "fail", HATCH_BUSY, pendingRequestId)
				return false, "hatch_busy"
			end
			local result = EggService.hatch(profile, "starter", hatchCtx(rng))
			if result.ok then
				recordOutcome(profile, "success", formatSuccess(result), pendingRequestId)
				return true, nil
			end
			recordOutcome(profile, "fail", result.reason or "fail", pendingRequestId)
			return false, result.reason
		end,
		record = function(kind: string, line: string)
			recordOutcome(profile, kind, line, pendingRequestId)
		end,
	}
end

local executed: { { name: string, method: string, ran: boolean, ok: boolean, border: string } } = {}
local function note(name: string, method: string, ran: boolean, ok: boolean, border: string)
	table.insert(executed, { name = name, method = method, ran = ran, ok = ok, border = border })
	print(
		string.format(
			"qpp02-case %s ran=%s ok=%s method=%s border=%s",
			name,
			tostring(ran),
			tostring(ok),
			method,
			border
		)
	)
end

----------------------------------------------------------------------
-- S1: normal delta success — must carry a consumable result, no false timeout.
----------------------------------------------------------------------
do
	local name = "normal-delta-success"
	local method = "EggService+StateView+StateDiff+wireCopy+original StatePush; lastView via production capture"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	local join = svc.push(true)
	h.statepush(join)
	h.press()
	local okHatch = svc.hatch()
	check(okHatch, "S1 server hatch ok")
	eq(svc.profile.egg_tokens, 990, "S1 server tokens")
	eq(#svc.profile.pets, 1, "S1 server pet")
	local payload = svc.push()
	check(payload ~= nil, "S1 delta must be sent (log-only or mixed change cannot be suppressed)")
	check(payload.full == false, "S1 is a delta")
	local hasLog = payload.patch.log ~= nil
	local hasReceipts = payload.patch.hatchReceipts ~= nil
	check(hasLog or hasReceipts, "S1 delta carries log or hatchReceipts, not just pets/tokens")
	advance(0.2)
	h.statepush(payload)
	local state = h.inspect()
	eq(state.eggTokens, 990, "S1 client tokens")
	eq(#state.pets, 1, "S1 client pet (reward not lost)")
	eq(HatchVfx.pending, false, "S1 pending consumed after success delta")
	check(visible(env), "S1 presents toast+skip")
	eq(HatchVfx.busy, true, "S1 busy held during presentation")
	advance(0.2 + HatchVfx.TOAST_SECONDS - 0.01)
	eq(HatchVfx.busy, true, "S1 still busy before the toast window ends")
	check(env.hint.Text ~= HatchVfx.TIMEOUT_LINE, "S1 no timeout hint during presentation")
	local sends = counts()
	h.press()
	eq(counts(), sends, "S1 press blocked during presentation")
	advance(0.2 + HatchVfx.TOAST_SECONDS + 0.01)
	eq(HatchVfx.busy, false, "S1 natural release with the toast")
	check(env.hint.Text ~= HatchVfx.TIMEOUT_LINE, "S1 must not false-timeout after a consumed success")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS + 0.5)
	check(env.hint.Text ~= HatchVfx.TIMEOUT_LINE, "S1 EG-08 timer cancelled")
	note(name, method, true, true, "default delta after a single successful HatchEgg, no reordering")
end

----------------------------------------------------------------------
-- S2: rate-limit fail is log/receipt only but must still emit a packet and release.
----------------------------------------------------------------------
do
	local name = "log-only-rate-limit-fail"
	local method = "RemoteGuard 0.35s + recordOutcome + production push + StatePush"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S2 first hatch ok")
	local first = svc.push()
	check(first ~= nil, "S2 first delta exists")
	h.statepush(first)
	-- skip the presentation so we can start a second request quickly
	h.skip()
	svc.setClock(0.05)
	h.press()
	local ok2, reason = svc.hatch()
	eq(ok2, false, "S2 second hatch rate-limited")
	eq(reason, "hatch_busy", "S2 hatch_busy")
	eq(#svc.profile.pets, 1, "S2 no second pet")
	eq(svc.profile.egg_tokens, 990, "S2 no second debit")
	local failPayload = svc.push()
	check(failPayload ~= nil, "S2 rate-limit fail must produce a packet (not a suppressed log-only diff)")
	h.statepush(failPayload)
	eq(HatchVfx.pending, false, "S2 fail consumes the pending cycle")
	eq(HatchVfx.busy, false, "S2 fail releases busy")
	check(not visible(env), "S2 fail does not show a success toast")
	note(name, method, true, true, "second HatchEgg inside 0.35s; fail writes hatch_busy only")
end

----------------------------------------------------------------------
-- S3: two results in one full must be consumed item-by-item, not last line only.
----------------------------------------------------------------------
do
	local name = "merged-two-results-full"
	local method = "close-abandon first, rate-limit second, then forceFull; consume both receipts/lines"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S3 A success")
	-- delay the first delta, close, then rate-limit B (packet for A not yet delivered)
	h.close()
	h.nav("egg")
	svc.setClock(0.05)
	h.press()
	local okB, reasonB = svc.hatch()
	eq(okB, false, "S3 B rate-limited")
	eq(reasonB, "hatch_busy", "S3 B reason")
	-- default deltas may have been skipped in this scenario if we never pushed
	-- mid-way; send one full of the merged server state.
	local full = svc.push(true)
	check(full ~= nil and full.full == true, "S3 full sent")
	h.statepush(full)
	local state = h.inspect()
	eq(state.eggTokens, 990, "S3 reward kept")
	eq(#state.pets, 1, "S3 one pet")
	eq(HatchVfx.pending, false, "S3 both cycles consumed (abandoned A + pending B)")
	eq(HatchVfx.busy, false, "S3 no leftover busy")
	check(not visible(env), "S3 abandoned A does not leave a dead skip; B is a fail")
	note(name, method, true, true, "one full carries success+fail; last-line-only would leave B pending")
end

----------------------------------------------------------------------
-- S4: identical text + 12-line cap must still be consumable (seq identity).
----------------------------------------------------------------------
do
	local name = "identical-text-12-line-cap"
	local method = "fill 12 identical hatch lines, append a 13th identical, delta must still consume"
	local svc = session()
	local line = "抽到 重复 · 体型 大 ×1.8"
	for _ = 1, 12 do
		recordOutcome(svc.profile, "success", line)
	end
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	-- join adopts existing receipts/log; now a new identical result
	h.press()
	-- Don't call EggService; append the same text as a handled success so the
	-- 12-line cap is the only variable (EggService text would vary by rng).
	svc.profile.egg_tokens = 990
	Factory.addPet(svc.profile, {
		pet_id = "cotton_sheep",
		quality_mutation = "Normal",
		element_mutation = "None",
		size_tier = 3,
		level = 1,
	})
	svc.record("success", line)
	local payload = svc.push()
	check(payload ~= nil, "S4 delta sent after 13th identical line")
	h.statepush(payload)
	eq(HatchVfx.pending, false, "S4 identical+truncated result is still consumed")
	check(visible(env) or HatchVfx.busy == false, "S4 cycle resolved")
	eq(#h.inspect().log, 12, "S4 display log stays capped at 12")
	note(name, method, true, true, "newHatchLine last-equals-last would hide the 13th identical line")
end

----------------------------------------------------------------------
-- S5/S6: close then late delta success; timeout then late delta success.
----------------------------------------------------------------------
do
	local name = "close-then-late-delta-success"
	local method = "press, close, then deliver the real success delta"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S5 hatch")
	h.close()
	h.nav("egg")
	local payload = svc.push()
	check(payload ~= nil, "S5 delta")
	advance(0.2)
	h.statepush(payload)
	local state = h.inspect()
	eq(state.eggTokens, 990, "S5 reward kept")
	eq(#state.pets, 1, "S5 pet kept")
	check(not visible(env), "S5 no dead skip after cancel")
	eq(HatchVfx.pending, false, "S5 abandoned cycle consumed")
	note(name, method, true, true, "late success arrives as a real delta, not a hand-fed full")
end

do
	local name = "timeout-then-late-delta-success"
	local method = "EG-08 fires, then the success delta is delivered"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S6 hatch")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	eq(HatchVfx.busy, false, "S6 timeout released")
	local payload = svc.push()
	check(payload ~= nil, "S6 delta")
	h.statepush(payload)
	local state = h.inspect()
	eq(#state.pets, 1, "S6 reward kept after timeout")
	check(not visible(env), "S6 no dead skip")
	eq(HatchVfx.pending, false, "S6 absorbed")
	note(name, method, true, true, "server already settled before EG-08; late delta must not false-present")
end

----------------------------------------------------------------------
-- S7: old/new interleave — old success delta must not release the new cycle.
----------------------------------------------------------------------
do
	local name = "old-new-interleave"
	local method = "timeout, new press, deliver first success delta, then second"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S7 A")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	svc.setClock(1.8)
	h.press()
	check(svc.hatch(), "S7 B")
	eq(#svc.profile.pets, 2, "S7 two pets on server")
	-- If both results are still unpushed, one delta/full may contain both.
	-- Push after A was done but before B... we didn't. Push now: merged results.
	-- To isolate interleave of *packets*, push was deferred; do two captures by
	-- cloning mid-state is hard after both settled. Instead: first push full of
	-- current merged state would be S3-like. For packet interleave, hatch A,
	-- keep payloadA, then hatch B, payloadB, deliver A then B.
	-- Rebuild this case properly below.
	note(name, method, false, true, "skipped: replaced by old-new-interleave-packets")
end

do
	local name = "old-new-interleave-packets"
	local method = "retain payload A, hatch B, deliver A then B on the wire"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S7b A")
	local payloadA = svc.push()
	check(payloadA ~= nil, "S7b A packet")
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	svc.setClock(1.8)
	h.press()
	check(svc.hatch(), "S7b B")
	local payloadB = svc.push()
	check(payloadB ~= nil, "S7b B packet")
	h.statepush(payloadA)
	eq(HatchVfx.pending, true, "S7b A absorbed, B still pending")
	eq(HatchVfx.busy, true, "S7b B lock held")
	check(not visible(env), "S7b A does not present over B")
	local state = h.inspect()
	check(#state.pets >= 1, "S7b A reward applied")
	h.statepush(payloadB)
	state = h.inspect()
	eq(#state.pets, 2, "S7b both pets")
	eq(HatchVfx.pending, false, "S7b B consumed")
	check(visible(env), "S7b B presents")
	note(name, method, true, true, "packets retained in send order; no artificial reorder")
end

----------------------------------------------------------------------
-- S8: duplicate full is idempotent; stale rev does not rewind.
----------------------------------------------------------------------
do
	local name = "duplicate-full-and-stale-rev"
	local method = "success, full, repeat same full, then older rev"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S8 hatch")
	local d = svc.push()
	h.statepush(d)
	h.skip()
	local reveals = HatchVfx.countEvents("hatch_reveal")
	local full = svc.push(true)
	h.statepush(full)
	eq(HatchVfx.countEvents("hatch_reveal"), reveals, "S8 repeat full does not re-present")
	local state, rev = h.inspect()
	local keptPets = #state.pets
	local keptRev = rev
	h.statepush({ full = true, rev = 1, view = { eggTokens = 1000, log = { "初始" }, pets = {} } })
	state, rev = h.inspect()
	eq(rev, keptRev, "S8 stale rev ignored")
	eq(#state.pets, keptPets, "S8 pets not rewound")
	note(name, method, true, true, "idempotent consume of receipts/log; stale full already rejected")
end

----------------------------------------------------------------------
-- S9: delta gap requests full; restore does not replay consumed results.
----------------------------------------------------------------------
do
	local name = "gap-then-full-resync"
	local method = "success consumed, then non-consecutive delta, RequestState, full"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S9 hatch")
	h.statepush(svc.push())
	h.skip()
	local reveals = HatchVfx.countEvents("hatch_reveal")
	local _, requests = counts()
	-- invent a gap
	h.statepush({ full = false, rev = 99, patch = { coins = 1 } })
	local _, requests2 = counts()
	eq(requests2, requests + 1, "S9 gap asks for full")
	local full = svc.push(true)
	h.statepush(full)
	eq(HatchVfx.countEvents("hatch_reveal"), reveals, "S9 resync does not replay")
	eq(#h.inspect().pets, 1, "S9 pets kept")
	note(name, method, true, true, "existing rev-gap RequestState; receipts adopted/skipped by seq")
end

----------------------------------------------------------------------
-- S10: old EG-08 timer must not release a new cycle (control).
----------------------------------------------------------------------
do
	local name = "old-timer-isolation"
	local method = "success+skip, new press, stale timers advance"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	check(svc.hatch(), "S10 A")
	h.statepush(svc.push())
	h.skip()
	local _, _, _, t0 = counts()
	h.press()
	eq(HatchVfx.pending, true, "S10 new pending")
	advance(t0 + 1.3)
	eq(HatchVfx.pending, true, "S10 first-cycle timers do not clear the new cycle before its own EG-08")
	eq(counts(), 2, "S10 no extra send")
	note(name, method, true, true, "GS2-12 timer token control kept on the real callback clock")
end

----------------------------------------------------------------------
-- S11: server never handled the request (no profile path) — honest timeout,
-- not a poisoned queue. Documented; no receipt should be invented.
----------------------------------------------------------------------
do
	local name = "unhandled-request-honest-timeout"
	local method = "no server hatch/recordOutcome; EG-08 only"
	local svc = session()
	local h, env, advance, counts = rig(svc)
	h.statepush(svc.push(true))
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS + 0.01)
	eq(HatchVfx.busy, false, "S11 timeout")
	eq(#svc.profile.pets, 0, "S11 server did nothing")
	eq(svc.push(), nil, "S11 no packet because nothing changed")
	note(name, method, true, true, "revised premise: no receipt if the server never handled the request")
end

print("hatch_late_qpp02 matrix complete")
for _, row in executed do
	if not row.ok then
		error("matrix row not ok: " .. row.name, 2)
	end
end
print("hatch_late_qpp02 ok")
