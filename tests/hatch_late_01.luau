--!strict
-- E-HATCH-LATE-01 / QPP-01: late success after close or timeout must not leave a
-- visible but invalid skip, and must not release a newer hatch cycle.
-- Uses the original Lobby press / skip / close / reset / StatePush / toast
-- callbacks on a deterministic task.delay clock. Does not change economy values.
-- Not launch approval, not Studio PASS. Run: lune run tests/hatch_late_01

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local HatchVfx = require("../src/ReplicatedStorage/Shared/HatchVfx") :: any
local StateDiff = require("../src/ReplicatedStorage/Shared/StateDiff") :: any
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

local function between(src: string, a: string, b: string): string
	local i = string.find(src, a, 1, true)
	check(i ~= nil, "missing start anchor: " .. a)
	local start = (i :: number) + #a
	local j = string.find(src, b, start, true)
	check(j ~= nil, "missing end anchor: " .. b)
	return string.sub(src, start, (j :: number) - 1)
end

----------------------------------------------------------------------
-- Module-level ownership: claimResult is not a longer timer.
----------------------------------------------------------------------
do
	HatchVfx.clear()
	HatchVfx.clearEvents()
	eq(HatchVfx.claimResult(), "none", "empty queue is none")
	check(HatchVfx.tryBegin(), "begin 1")
	eq(HatchVfx.claimResult(), "present", "pending cycle presents")
	HatchVfx.finishCycle()
	HatchVfx.endBusy()
	eq(HatchVfx.claimResult(), "none", "finished cycle is gone")

	check(HatchVfx.tryBegin(), "begin 2")
	HatchVfx.clear() -- abandon, keep the cycle
	eq(HatchVfx.busy, false, "clear releases busy")
	eq(HatchVfx.claimResult(), "absorb", "abandoned cycle is absorbed")
	eq(HatchVfx.claimResult(), "none", "absorbed cycle is consumed")

	check(HatchVfx.tryBegin(), "begin 3")
	local line = HatchVfx.failTimeout()
	eq(line, HatchVfx.TIMEOUT_LINE, "timeout line")
	eq(HatchVfx.claimResult(), "absorb", "timed-out cycle is absorbed")

	check(HatchVfx.tryBegin(), "old")
	HatchVfx.failTimeout()
	check(HatchVfx.tryBegin(), "new")
	eq(HatchVfx.claimResult(), "absorb", "oldest abandoned is absorbed first")
	eq(HatchVfx.pending, true, "newer cycle stays pending after absorb")
	eq(HatchVfx.busy, true, "newer cycle stays busy after absorb")
	eq(HatchVfx.claimResult(), "present", "newer cycle still presents")
	HatchVfx.finishCycle()
	HatchVfx.endBusy()
	HatchVfx.clearEvents()
	print("hatch_late_01 claimResult ok")
end

----------------------------------------------------------------------
-- Original Lobby callbacks + full StatePush, deterministic clock.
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
	"inspect = function() return state, stateRev, openPanel end",
	"}",
}, "\n")

local LINE_A = "抽到 宠物甲 · 体型 大 ×1.8"
local LINE_B = "抽到 宠物乙 · 体型 中 ×1.0"

local function rig()
	local now = 0
	local timers: { { at: number, fn: () -> () } } = {}
	local sends = 0
	local requests = 0
	local renders = 0
	local env = {
		state = { eggTokens = 1000, log = { "初始" }, pets = {} },
		stateRev = 1,
		StateDiff = StateDiff,
		EggPoolsCfg = EggPools,
		hint = {},
		toast = { Visible = false, Text = "" },
		skipButton = { Visible = false },
		render = function()
			renders += 1
		end,
		fire = function(name: string)
			check(name == "HatchEgg", "only HatchEgg is fired")
			sends += 1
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
	local h = luau.load(fixture, { debugName = "hatch-late-01-callbacks" })(HatchVfx, env)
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

local function viewA(): any
	return { eggTokens = 990, log = { "初始", LINE_A }, pets = { "甲" } }
end
local function viewAB(): any
	return { eggTokens = 980, log = { "初始", LINE_A, LINE_B }, pets = { "甲", "乙" } }
end

-- A: close while pending, then late success. Rewards apply; no dead skip; next press is a new hatch.
do
	local h, env, advance, counts = rig()
	h.press()
	local sends = counts()
	eq(sends, 1, "A: one send")
	advance(0.1)
	h.close()
	h.nav("egg")
	advance(0.2)
	h.statepush({ full = true, rev = 2, view = viewA() })
	local _, rev, panel = h.inspect()
	local state = h.inspect()
	eq(state.eggTokens, 990, "A: late success keeps tokens")
	eq(state.log[2], LINE_A, "A: late success keeps log")
	eq(state.pets[1], "甲", "A: late success keeps pet")
	eq(rev, 2, "A: rev applied")
	eq(panel, "egg", "A: drawer reopened")
	check(not visible(env), "A: no toast/skip after cancelled cycle")
	eq(HatchVfx.busy, false, "A: not busy")
	eq(HatchVfx.pending, false, "A: not pending")
	eq(HatchVfx.countEvents("hatch_reveal"), 0, "A: no reveal after cancel")
	eq(HatchVfx.countEvents("hatch_toast"), 0, "A: no toast event")
	h.skip()
	eq(HatchVfx.countEvents("hatch_skip"), 0, "A: skip is a no-op when nothing is shown")
	sends = counts()
	h.press()
	local sends2 = counts()
	eq(sends2, 2, "A: a later press is a new request, not a mid-toast double send")
	eq(HatchVfx.pending, true, "A: new request is pending")
	check(not visible(env), "A: still no leftover toast")
	print("hatch_late_01 close-then-late-success ok")
end

-- B: EG-08 timeout, then late success. Timeout still reveals nothing; late success applies state only.
do
	local h, env, advance, counts = rig()
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	eq(HatchVfx.busy, false, "B: timeout released busy")
	eq(HatchVfx.countEvents("hatch_reveal"), 0, "B: timeout does not reveal")
	check(not visible(env), "B: nothing shown at timeout")
	advance(1.8)
	h.statepush({ full = true, rev = 2, view = viewA() })
	local state = h.inspect()
	eq(state.eggTokens, 990, "B: late success keeps tokens")
	eq(state.pets[1], "甲", "B: late success keeps pet")
	check(not visible(env), "B: no dead toast/skip after timeout")
	eq(HatchVfx.busy, false, "B: still not busy")
	eq(HatchVfx.countEvents("hatch_reveal"), 0, "B: late success does not reveal a cancelled cycle")
	h.skip()
	local sends = counts()
	eq(sends, 1, "B: skip does not send")
	eq(env.toast.Visible, false, "B: skip does not invent a toast")
	h.press()
	sends = counts()
	eq(sends, 2, "B: new press allowed after absorbed late success")
	print("hatch_late_01 timeout-then-late-success ok")
end

-- C: timeout, new request, old success then new success. Old callback must not release the new cycle.
do
	local h, env, advance, counts = rig()
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	h.press()
	local sends = counts()
	eq(sends, 2, "C: second request sent")
	eq(HatchVfx.busy, true, "C: new request busy")
	eq(HatchVfx.pending, true, "C: new request pending")
	h.statepush({ full = true, rev = 2, view = viewA() })
	local state, rev = h.inspect()
	eq(state.eggTokens, 990, "C: old success still applied")
	eq(state.pets[1], "甲", "C: old pet kept")
	eq(rev, 2, "C: rev 2 applied")
	eq(HatchVfx.busy, true, "C: new cycle still busy")
	eq(HatchVfx.pending, true, "C: new cycle still pending")
	check(not visible(env), "C: old success does not show toast during new request")
	h.skip()
	eq(HatchVfx.countEvents("hatch_skip_ignored") >= 1, true, "C: skip ignored while new request pending")
	sends = counts()
	h.press()
	eq(counts(), sends, "C: press blocked while new request pending")
	h.statepush({ full = true, rev = 3, view = viewAB() })
	state, rev = h.inspect()
	eq(state.eggTokens, 980, "C: new success applied")
	eq(#state.pets, 2, "C: both pets kept")
	eq(rev, 3, "C: rev 3")
	check(visible(env), "C: new success presents toast+skip")
	eq(HatchVfx.busy, true, "C: presentation holds busy")
	eq(HatchVfx.pending, false, "C: pending cleared for presentation")
	h.press()
	eq(counts(), sends, "C: press blocked during presentation")
	h.skip()
	eq(HatchVfx.countEvents("hatch_skip"), 1, "C: skip effective on the new cycle")
	check(not visible(env), "C: skip hides toast")
	eq(HatchVfx.busy, false, "C: skip releases busy")
	print("hatch_late_01 interleave-old-then-new ok")
end

-- D: close, reopen, new request; same ownership as C.
do
	local h, env, advance, counts = rig()
	h.press()
	advance(0.1)
	h.close()
	h.nav("egg")
	h.press()
	eq(counts(), 2, "D: second send")
	h.statepush({ full = true, rev = 2, view = viewA() })
	eq(HatchVfx.pending, true, "D: new cycle still pending")
	check(not visible(env), "D: old success absorbed")
	local state = h.inspect()
	eq(state.pets[1], "甲", "D: reward kept")
	h.statepush({ full = true, rev = 3, view = viewAB() })
	check(visible(env), "D: new success presents")
	eq(#h.inspect().pets, 2, "D: both rewards kept")
	h.skip()
	eq(HatchVfx.busy, false, "D: skip releases")
	print("hatch_late_01 close-interleave ok")
end

-- E: stale full revision must not rewind or re-present.
do
	local h, env, advance, counts = rig()
	h.press()
	advance(0.2)
	h.statepush({ full = true, rev = 3, view = viewAB() })
	local state, rev = h.inspect()
	eq(rev, 3, "E: jump to rev 3")
	eq(#state.pets, 2, "E: two pets")
	check(visible(env), "E: current cycle presented")
	h.skip()
	local reveals = HatchVfx.countEvents("hatch_reveal")
	h.statepush({ full = true, rev = 2, view = viewA() })
	state, rev = h.inspect()
	eq(rev, 3, "E: stale rev 2 does not rewind")
	eq(#state.pets, 2, "E: pets not dropped")
	eq(state.eggTokens, 980, "E: tokens not rewound")
	eq(HatchVfx.countEvents("hatch_reveal"), reveals, "E: stale full does not re-present")
	check(not visible(env), "E: stale full does not revive toast")
	eq(counts(), 1, "E: no extra send")
	print("hatch_late_01 stale-revision ok")
end

-- F: late fail for an abandoned cycle must not end a newer request.
do
	local h, env, advance, counts = rig()
	h.press()
	advance(HatchVfx.FAIL_TIMEOUT_SECONDS)
	h.press()
	h.statepush({
		full = true,
		rev = 2,
		view = { eggTokens = 1000, log = { "初始", "蛋币不够" }, pets = {} },
	})
	eq(HatchVfx.busy, true, "F: new cycle still busy after old fail")
	eq(HatchVfx.pending, true, "F: new cycle still pending after old fail")
	local sends = counts()
	h.press()
	eq(counts(), sends, "F: press still blocked")
	check(not visible(env), "F: fail does not show toast")
	print("hatch_late_01 late-fail-does-not-release-new ok")
end

-- G: normal success still presents; skip after reply still works; pending skip ignored.
do
	local h, env, advance, counts = rig()
	h.press()
	h.skip()
	eq(HatchVfx.countEvents("hatch_skip"), 0, "G: pending skip ignored")
	eq(HatchVfx.pending, true, "G: still pending")
	advance(0.2)
	h.statepush({ full = true, rev = 2, view = viewA() })
	check(visible(env), "G: toast+skip visible")
	eq(HatchVfx.busy, true, "G: busy during presentation")
	h.press()
	eq(counts(), 1, "G: press blocked during presentation")
	h.skip()
	eq(HatchVfx.countEvents("hatch_skip"), 1, "G: skip effective")
	check(not visible(env), "G: skip hides")
	eq(HatchVfx.busy, false, "G: skip releases")
	print("hatch_late_01 pending-skip-and-disclosure-guards ok")
end

print("hatch_late_01 ok")
