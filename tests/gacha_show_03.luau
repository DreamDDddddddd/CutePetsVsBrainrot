--!strict
-- E-GACHA-SHOW-03: GS2-12 skip refinement, GS2-13 dependency register, GS2-15 no-empty-reward thin regression.
-- Mechanism only. Not launch approval, not legal advice. Studio hand-feel (GS2-14) is NOT covered here.
-- Run: lune run tests/gacha_show_03

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local EggOdds = require("../src/ReplicatedStorage/Shared/EggOdds") :: any
local HatchVfx = require("../src/ReplicatedStorage/Shared/HatchVfx") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local EggService = require("../src/Server/EggService") :: any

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

local SizeTiers = cfg("SizeTiers")
local Products = cfg("Products")
local Pets = cfg("Pets")
local Rarities = cfg("Rarities")
local Qualities = cfg("Qualities")
local EggPools = cfg("EggPools")

local function lcg(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

local function ctx(rng: () -> number, source: string?): any
	return {
		flags = cfg("FeatureFlags"),
		spendSource = source or "gameplay",
		eggPools = EggPools,
		pets = Pets,
		rarities = Rarities,
		qualities = Qualities,
		elements = cfg("Elements"),
		sizeTiers = SizeTiers,
		rng = rng,
	}
end

local function snapshot(p: any): string
	local parts = {
		"tok=" .. p.egg_tokens,
		"pity=" .. tostring(p.pity.starter),
		"sp=" .. tostring(p.size_pity),
		"hatches=" .. p.stats.hatches,
		"n=" .. #p.pets,
	}
	for _, pet in p.pets do
		table.insert(
			parts,
			table.concat({ pet.pet_id, pet.quality_mutation, pet.element_mutation, pet.size_tier, pet.level }, "/")
		)
	end
	return table.concat(parts, "|")
end

local function freshProfile(tokens: number, pity: number, sizePity: number): any
	local p = Factory.new(constants)
	p.egg_tokens = tokens
	p.pity.starter = pity
	p.size_pity = sizePity
	return p
end

-- Hard boundaries untouched.
eq(#fs.readFile("src/ReplicatedStorage/Config/Waves.lua"), 2339, "Waves.lua size")
eq(EggService.SIZE_PITY_FORCE_AT, 14, "force at 14")
eq(EggOdds.SIZE_PITY_CEILING, 15, "ceiling 15")
eq(EggPools.byId.starter.pity.rare_plus_ceiling, 80, "rare pity cap 80 unchanged")

----------------------------------------------------------------------
-- GS2-12: disclosure visible before animation, skip never hides it
----------------------------------------------------------------------
local lobby = fs.readFile("src/Client/Lobby.client.lua")

-- Locate a block of source between two plain markers.
local function between(src: string, startMarker: string, endMarker: string): string
	local s = string.find(src, startMarker, 1, true)
	check(s ~= nil, "marker missing: " .. startMarker)
	local e = string.find(src, endMarker, (s :: number) + #startMarker, true)
	check(e ~= nil, "end marker missing: " .. endMarker)
	return string.sub(src, s :: number, (e :: number) - 1)
end

do
	-- The drawer renders odds + Details at build time, before any hatch press (refreshEggOdds() runs at load).
	local drawerRender = between(lobby, "local function refreshEggOdds()", "\nrefreshEggOdds()\n")
	check(string.find(drawerRender, "EggOdds.view(", 1, true) ~= nil, "drawer renders EggOdds.view")
	check(string.find(drawerRender, "view.petRows", 1, true) ~= nil, "drawer renders petRows")
	check(string.find(drawerRender, "EggOdds.DETAILS_TITLE", 1, true) ~= nil, "drawer has Details entry")
	check(string.find(drawerRender, "HatchVfx", 1, true) == nil, "odds render independent of hatch vfx")
	local firstRender = string.find(lobby, "\nrefreshEggOdds()\n", 1, true)
	local tryBeginAt = string.find(lobby, "HatchVfx.tryBegin()", 1, true)
	check(firstRender ~= nil and tryBeginAt ~= nil and firstRender :: number > 0, "anchors exist")
	-- The hatch button callback is defined before refreshEggOdds, but the first render happens at load, not in it.
	local hatchCallback = between(lobby, "local eggHatchButton = button(", "\nlocal function clearHost")
	check(string.find(hatchCallback, "refreshEggOdds()", 1, true) == nil, "hatch press does not gate the odds render")
	-- Odds/Details are in the same drawer as the hatch button (eggBody host), not a second disclosure.
	check(string.find(lobby, "local eggOddsHost = host(eggBody", 1, true) ~= nil, "odds host in egg drawer")

	-- Skip handler: touches presentation only.
	local skipHandler = between(lobby, "skipHatchButton.MouseButton1Click:Connect(", "\nresetHatchUi = function()")
	check(string.find(skipHandler, "HatchVfx.skip()", 1, true) ~= nil, "skip goes through HatchVfx.skip")
	for _, banned in
		{
			"fire(",
			"HatchEgg",
			"refreshEggOdds",
			"eggDetailsOpen",
			"eggOddsHost",
			"eggPoolHost",
			"clearHost",
			"Destroy",
			"selectedEggPool",
		}
	do
		check(string.find(skipHandler, banned, 1, true) == nil, "skip handler must not touch: " .. banned)
	end
	-- resetHatchUi / toast timers never destroy the odds host either.
	local resetBlock = between(lobby, "resetHatchUi = function()", "local function showHatchToast")
	check(string.find(resetBlock, "eggOddsHost", 1, true) == nil, "reset keeps odds")
	local toastBlock = between(lobby, "local function showHatchToast", 'remotes:WaitForChild("StatePush")')
	check(string.find(toastBlock, "eggOddsHost", 1, true) == nil, "toast keeps odds")

	-- Details toggle is independent state: not reset by hatch/skip paths.
	local detailsWrites = 0
	for _ in string.gmatch(lobby, "eggDetailsOpen = ") do
		detailsWrites += 1
	end
	eq(detailsWrites, 2, "eggDetailsOpen written only by init + Details toggle")

	-- Server side: HatchVfx.skip has no network / pet / token vocabulary.
	local vfxSrc = fs.readFile("src/ReplicatedStorage/Shared/HatchVfx.lua")
	local skipFn = between(vfxSrc, "function HatchVfx.skip()", "-- EG-05: a completed cycle")
	for _, banned in { "FireServer", "HatchEgg", "egg_tokens", "pity", "addPet", "hatch(" } do
		check(string.find(skipFn, banned, 1, true) == nil, "HatchVfx.skip is presentation only: " .. banned)
	end
end

-- Odds table content is the same at every presentation stage (pure function of bundle + counters).
do
	local bundle: any = {
		eggPools = EggPools,
		pets = Pets,
		rarities = Rarities,
		qualities = Qualities,
		sizeTiers = SizeTiers,
	}
	local before = EggOdds.view(bundle, "starter", 3, 5)
	check(#before.petRows > 0 and before.detailsBody ~= "", "rows + details exist before hatch")
	HatchVfx.clear()
	HatchVfx.tryBegin()
	local during = EggOdds.view(bundle, "starter", 3, 5)
	HatchVfx.pending = false
	HatchVfx.skip()
	local after = EggOdds.view(bundle, "starter", 3, 5)
	eq(table.concat(before.lines, "\n"), table.concat(during.lines, "\n"), "odds same during animation")
	eq(table.concat(before.lines, "\n"), table.concat(after.lines, "\n"), "odds same after skip")
	eq(before.detailsBody, after.detailsBody, "details same after skip")
	HatchVfx.clear()
end

-- Client flow model mirroring Lobby: press -> tryBegin -> (server settles once) -> reply -> open/reveal/finish -> release.
-- release = "wait" (BUSY_SECONDS delay fired) or "skip".
local function runFlow(profile: any, rng: () -> number, release: string, extraSkips: number): (any, number)
	HatchVfx.clear()
	HatchVfx.clearEvents()
	local began = HatchVfx.tryBegin()
	check(began, "first press begins")
	-- Second press while busy is blocked (no second settle).
	local second = HatchVfx.tryBegin()
	eq(second, false, "second press blocked while busy")
	local settles = 0
	local before = profile.egg_tokens
	local result = EggService.hatch(profile, "starter", ctx(rng))
	settles += 1
	check(result.ok, "hatch ok")
	-- Skip before the reply is ignored: pending still true here.
	eq(HatchVfx.skip(), false, "skip before reply ignored")
	eq(HatchVfx.busy, true, "still busy after ignored skip")
	-- Reply: lobby StatePush callback.
	HatchVfx.pending = false -- server replied (success path clears via finishCycle)
	HatchVfx.openLid(nil, nil)
	HatchVfx.reveal(nil, nil)
	HatchVfx.finishCycle()
	eq(HatchVfx.busy, true, "busy until release")
	if release == "skip" then
		eq(HatchVfx.skip(), true, "skip releases")
		for _ = 1, extraSkips do
			eq(HatchVfx.skip(), false, "repeat skip is a no-op")
		end
	else
		HatchVfx.endBusy()
	end
	eq(HatchVfx.busy, false, "released")
	eq(HatchVfx.activeFx, 0, "no residual fx (EG-05)")
	eq(before - profile.egg_tokens, EggPools.byId.starter.cost.amount, "charged exactly once")
	eq(HatchVfx.countEvents("hatch_begin"), 1, "one begin")
	eq(HatchVfx.countEvents("hatch_reveal"), 1, "one reveal")
	return result, settles
end

-- Pair test: same seed + same profile, wait vs skip -> identical outcome.
local conditions = {
	{ name = "normal", tokens = 100, pity = 0, sizePity = 0 },
	{ name = "rare pity", tokens = 100, pity = 80, sizePity = 3 },
	{ name = "size force", tokens = 100, pity = 2, sizePity = 14 },
	{ name = "both", tokens = 100, pity = 80, sizePity = 14 },
}
for _, c in conditions do
	for seed = 1, 6 do
		local a = freshProfile(c.tokens, c.pity, c.sizePity)
		local b = freshProfile(c.tokens, c.pity, c.sizePity)
		local ra, sa = runFlow(a, lcg(seed), "wait", 0)
		local rb, sb = runFlow(b, lcg(seed), "skip", 3)
		eq(snapshot(a), snapshot(b), "pair snapshot " .. c.name .. " seed " .. seed)
		eq(ra.pet.pet_id, rb.pet.pet_id, "pair pet " .. c.name)
		eq(ra.size_tier, rb.size_tier, "pair size " .. c.name)
		eq(ra.pity, rb.pity, "pair pity result " .. c.name)
		eq(sa, 1, "one settle (wait)")
		eq(sb, 1, "one settle (skip)")
		eq(#b.pets, 1, "exactly one pet granted after skip " .. c.name)
	end
end

-- Skip then immediately hatch again == waiting then hatching again (5 chained hatches).
do
	local function chain(release: string): string
		local p = freshProfile(100, 0, 0)
		local rng = lcg(42)
		for _ = 1, 5 do
			runFlow(p, rng, release, 1)
		end
		return snapshot(p)
	end
	eq(chain("wait"), chain("skip"), "chained hatches match wait vs skip")
	local p = freshProfile(100, 0, 0)
	local rng = lcg(42)
	for _ = 1, 5 do
		runFlow(p, rng, "skip", 1)
	end
	eq(p.egg_tokens, 100 - 5 * EggPools.byId.starter.cost.amount, "5 hatches charged 5 times, skip never recharges")
	eq(#p.pets, 5, "5 pets, no extra reward from skips")
end

-- Busy-lock semantics: second press during animation is blocked until skip releases it.
do
	HatchVfx.clear()
	HatchVfx.clearEvents()
	check(HatchVfx.tryBegin(), "begin")
	HatchVfx.pending = false
	HatchVfx.finishCycle()
	eq(HatchVfx.tryBegin(), false, "blocked during animation")
	eq(HatchVfx.countEvents("hatch_blocked"), 1, "blocked event")
	check(HatchVfx.skip(), "skip")
	check(HatchVfx.tryBegin(), "next hatch allowed after skip")
	-- Skip with nothing playing (busy=false) is ignored.
	HatchVfx.clear()
	HatchVfx.clearEvents()
	eq(HatchVfx.skip(), false, "skip when idle ignored")
	eq(HatchVfx.countEvents("hatch_skip"), 0, "no skip event when idle")
end

-- EG-08 kept: timeout path never reveals; skip does not mask a failure.
do
	HatchVfx.clear()
	HatchVfx.clearEvents()
	HatchVfx.tryBegin()
	eq(HatchVfx.skip(), false, "skip ignored while waiting for reply")
	local line = HatchVfx.failTimeout()
	eq(line, HatchVfx.TIMEOUT_LINE, "timeout line")
	eq(HatchVfx.countEvents("hatch_reveal"), 0, "no reveal on timeout")
	eq(HatchVfx.busy, false, "released after timeout")
	HatchVfx.clear()
end

-- Lobby wiring: skip bumps busyToken (EG-08 timeout) and toastToken (toast/busy window) so stale timers cannot end a later hatch.
do
	local skipHandler = between(lobby, "skipHatchButton.MouseButton1Click:Connect(", "\nresetHatchUi = function()")
	check(string.find(skipHandler, "busyToken += 1", 1, true) ~= nil, "skip cancels stale busy release")
	check(string.find(skipHandler, "toastToken += 1", 1, true) ~= nil, "skip cancels toast/busy window timer")
	check(string.find(skipHandler, "toast.Visible = false", 1, true) ~= nil, "skip collapses toast")
end

----------------------------------------------------------------------
-- GS2-12 recut: real-timer regression. Original Lobby callbacks (press / skip / showHatchToast / success
-- reply tail) are extracted from source and run on a deterministic task.delay clock. No manual endBusy().
----------------------------------------------------------------------
do
	local luau = require("@lune/luau")
	local function body(src: string, header: string): string
		return string.sub(src, #header + 1)
	end
	local pressHeader =
		'local eggHatchButton = button(eggBody, "抽日常蛋（10 蛋币）", nextOrder(), MINT, function()\n'
	local skipHeader = "skipHatchButton.MouseButton1Click:Connect(function()\n"
	local replyHeader = "\tif fresh ~= nil then\n"
	local pressBody = between(lobby, pressHeader, "end)\n\nlocal function clearHost")
	local skipBody = between(lobby, skipHeader, "end)\n\nresetHatchUi")
	local toastFn = between(lobby, "local function showHatchToast", 'remotes:WaitForChild("StatePush")')
	local replyTail = between(lobby, replyHeader, '\tend\nend)\n\nremotes:WaitForChild("RequestState")')
	local fixture = table.concat({
		"local HatchVfx, env = ...",
		'local state, EggPoolsCfg, selectedEggPool, hint = env.state, env.EggPoolsCfg, "starter", env.hint',
		"local clientHint",
		"local function inCombat() return false end",
		"local busyToken, toastToken = 0, 0",
		"local toast, skipHatchButton, task, fire = env.toast, env.skipButton, env.task, env.fire",
		"local UDim2 = { fromOffset = function(...) return {...} end }",
		"local TweenInfo = { new = function(...) return {...} end }",
		"local Enum = { EasingStyle = { Back = 1 }, EasingDirection = { Out = 1 } }",
		"local TweenService = { Create = function() return { Play = function() end } end }",
		'local fresh = "抽到 测试 · 体型 大 ×1.8"',
		toastFn,
		"return {",
		"press = function()\n" .. body(pressBody, pressHeader) .. "end,",
		"skip = function()\n" .. body(skipBody, skipHeader) .. "end,",
		"reply = function()\n" .. body(replyTail, replyHeader) .. "end,",
		"}",
	}, "\n")

	local function rig(replyDelay: number)
		local now = 0
		local timers: { { at: number, fn: () -> (), done: boolean } } = {}
		local sends = 0
		local env = {
			state = { eggTokens = 1000 },
			EggPoolsCfg = EggPools,
			hint = {},
			toast = { Visible = false },
			skipButton = { Visible = false },
			fire = function(name: string)
				check(name == "HatchEgg", "only HatchEgg is fired")
				sends += 1
			end,
			task = {
				delay = function(dt: number, fn: () -> ())
					table.insert(timers, { at = now + dt, fn = fn, done = false })
				end,
			},
		}
		HatchVfx.clear()
		HatchVfx.clearEvents()
		local h = luau.load(fixture, { debugName = "lobby-callbacks" })(HatchVfx, env)
		local function advance(to: number)
			while true do
				local pick = nil
				for _, t in timers do
					if not t.done and t.at <= to and (pick == nil or t.at < pick.at) then
						pick = t
					end
				end
				if pick == nil then
					break
				end
				pick.done = true
				now = pick.at
				pick.fn()
			end
			now = to
		end
		return h, env, advance, function()
			return sends
		end, replyDelay
	end

	local function visible(env: any): boolean
		return env.toast.Visible == true and env.skipButton.Visible == true
	end

	-- Fast reply (0.20s): presentation 0.20..1.50, busy holds all of it; skip effective at 1.31; next hatch only after.
	do
		local h, env, advance, sends = rig(0.2)
		advance(0)
		h.press()
		eq(sends(), 1, "fast: one HatchEgg")
		advance(0.2)
		h.reply()
		check(visible(env), "fast: toast + skip visible after reply")
		advance(1.31) -- the old click-time 1.3s timer would have released busy here
		check(visible(env), "fast: still visible at 1.31")
		eq(HatchVfx.busy, true, "fast: busy held while skip visible")
		h.press()
		eq(sends(), 1, "fast: second press blocked during presentation")
		eq(HatchVfx.countEvents("hatch_skip"), 0, "fast: no skip yet")
		h.skip()
		eq(HatchVfx.countEvents("hatch_skip"), 1, "fast: skip effective")
		eq(HatchVfx.countEvents("hatch_skip_ignored"), 0, "fast: skip not ignored")
		check(not visible(env) and env.toast.Visible == false, "fast: skip hides toast + button")
		eq(HatchVfx.busy, false, "fast: skip releases busy")
		h.skip()
		eq(HatchVfx.countEvents("hatch_skip"), 1, "fast: repeat skip no-op")
		h.press()
		eq(sends(), 2, "fast: next hatch allowed after valid skip")
		advance(5) -- stale timers must not end the new hatch's lock early or fire anything else
		eq(sends(), 2, "fast: stale timers send nothing")
	end

	-- Fast reply, natural end: busy and toast end together at reply + TOAST_SECONDS.
	do
		local h, env, advance, sends = rig(0.2)
		advance(0)
		h.press()
		advance(0.2)
		h.reply()
		advance(1.49)
		check(visible(env), "natural: visible before window ends")
		h.press()
		eq(sends(), 1, "natural: press blocked before window end")
		advance(0.2 + HatchVfx.TOAST_SECONDS + 0.01)
		check(not visible(env), "natural: toast gone at window end")
		eq(HatchVfx.busy, false, "natural: busy released with toast")
		h.press()
		eq(sends(), 2, "natural: next hatch allowed")
		advance(10)
	end

	-- Slow reply (1.31s, before EG-08 timeout 1.7): request timer must not clear busy while pending.
	do
		local h, env, advance, sends = rig(1.31)
		advance(0)
		h.press()
		advance(1.3)
		eq(HatchVfx.busy, true, "slow: busy still held at 1.30 (pending)")
		eq(HatchVfx.pending, true, "slow: pending at 1.30")
		h.press()
		eq(sends(), 1, "slow: press during pending blocked")
		h.skip() -- pending skip ignored
		eq(HatchVfx.countEvents("hatch_skip_ignored"), 1, "slow: pending skip ignored")
		eq(HatchVfx.countEvents("hatch_skip"), 0, "slow: pending skip not effective")
		advance(1.31)
		h.reply()
		check(visible(env), "slow: toast + skip visible")
		eq(HatchVfx.busy, true, "slow: busy held during presentation")
		h.press()
		eq(sends(), 1, "slow: second press blocked during presentation")
		h.skip()
		eq(HatchVfx.countEvents("hatch_skip"), 1, "slow: skip effective")
		eq(HatchVfx.countEvents("hatch_skip_ignored"), 1, "slow: no new ignored skip")
		check(not visible(env), "slow: skip hides toast + button")
		h.press()
		eq(sends(), 2, "slow: next hatch after valid skip")
		advance(10)
		eq(sends(), 2, "slow: no stray sends")
	end

	-- No reply at all: EG-08 timeout releases, never reveals; skip before then ignored.
	do
		local h, env, advance, sends = rig(0)
		advance(0)
		h.press()
		advance(1.5)
		eq(HatchVfx.busy, true, "timeout: busy held until EG-08")
		advance(HatchVfx.FAIL_TIMEOUT_SECONDS + 0.01)
		eq(HatchVfx.busy, false, "timeout: released by EG-08")
		check(not visible(env), "timeout: nothing revealed")
		eq(HatchVfx.countEvents("hatch_toast"), 0, "timeout: no toast")
		eq(sends(), 1, "timeout: still one send")
		h.press()
		eq(sends(), 2, "timeout: next press allowed")
		advance(10)
	end
	HatchVfx.clear()
end

----------------------------------------------------------------------
-- GS2-13: dependency register (nothing opened, nothing decided)
----------------------------------------------------------------------
do
	local pack = Products.byId.egg_token_pack_small
	check(pack ~= nil, "egg token pack row exists")
	eq(pack.enabled, false, "egg token pack stays disabled")
	eq(pack.roblox_product_id, 0, "egg token pack id 0")
	eq(pack.roblox_gamepass_id, 0, "egg token pack gamepass id 0")
	for _, row in Products.list do
		if row.grants ~= nil and (row.grants.egg_token ~= nil or row.grants.egg_tokens ~= nil) then
			eq(row.enabled, false, "any egg-token grant row stays disabled: " .. row.id)
		end
	end
	local vip = Products.byId.vip
	if vip == nil then
		for _, row in Products.list do
			if row.grants ~= nil and row.grants.vip == true then
				vip = row
			end
		end
	end
	check(vip ~= nil, "vip row found")
	eq(vip.roblox_gamepass_id, 0, "VIP id=0 tripwire (still unwired; producer must rule before wiring)")
	eq(cfg("FeatureFlags").MVP_GEM_REROLL, false, "gem reroll stays closed")
	-- No key / reroll-ticket / voucher economy invented anywhere in src.
	local function scan(dir: string, out: { string })
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path, out)
			elseif string.match(name, "%.luau?$") then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	scan("src", files)
	check(#files > 50, "scanned src tree")
	for _, path in files do
		-- Shared/PaidRandom.lua is the census register itself and names these words as "none".
		if string.find(path, "Shared/PaidRandom.lua", 1, true) ~= nil then
			continue
		end
		local src = fs.readFile(path)
		for _, word in { "egg_key", "hatch_key", "reroll_ticket", "PromptProductPurchase" } do
			check(string.find(src, word, 1, true) == nil, "undecided path invented: " .. word .. " in " .. path)
		end
	end
	-- Skip control did not introduce any purchase vocabulary.
	check(string.find(lobby, "PromptPurchase", 1, true) == nil, "lobby has no purchase prompt")
end

----------------------------------------------------------------------
-- GS2-15: no empty reward thin regression
----------------------------------------------------------------------
local function validReward(p: any, r: any, label: string)
	check(r ~= nil and type(r) == "table", label .. ": result table")
	check(r.ok == true, label .. ": ok")
	check(r.pet ~= nil, label .. ": pet instance")
	local pet = Pets.byId[r.pet.pet_id]
	check(pet ~= nil, label .. ": pet template exists " .. tostring(r.pet.pet_id))
	check(pet.reserved ~= true, label .. ": not a reserved pet")
	check(Rarities.byId[pet.rarity] ~= nil, label .. ": rarity valid")
	check(Qualities.byId[r.pet.quality_mutation] ~= nil, label .. ": quality valid")
	eq(r.quality, r.pet.quality_mutation, label .. ": result quality matches instance")
	check(cfg("Elements").byId[r.pet.element_mutation] ~= nil, label .. ": element valid")
	check(SizeTiers.byId[r.pet.size_tier] ~= nil, label .. ": size tier is a defined row")
	eq(r.size_tier, r.pet.size_tier, label .. ": result size matches instance")
	check(type(r.pet.instance_id) == "string" and r.pet.instance_id ~= "", label .. ": instance id")
	eq(r.pet.level, 1, label .. ": level 1")
	check(p.pets[#p.pets] == r.pet, label .. ": instance actually in bag")
end

do
	local total, rarePlusHits, forcedHits = 0, 0, 0
	-- Normal batch with varied seeds.
	for seed = 1, 200 do
		local p = freshProfile(1000, 0, 0)
		local before = #p.pets
		local r = EggService.hatch(p, "starter", ctx(lcg(seed)))
		validReward(p, r, "normal " .. seed)
		eq(#p.pets, before + 1, "exactly one pet per hatch")
		total += 1
	end
	-- One long run so pity and size pity both organically trigger.
	do
		local p = freshProfile(100000, 0, 0)
		local rng = lcg(7)
		local ceiling = EggPools.byId.starter.pity.rare_plus_ceiling
		for i = 1, 600 do
			local pityBefore = p.pity.starter
			local r = EggService.hatch(p, "starter", ctx(rng))
			validReward(p, r, "run " .. i)
			if r.size_pity_forced then
				forcedHits += 1
				eq(r.size_tier, 3, "forced draw is Large")
			end
			local rarity = Rarities.byId[Pets.byId[r.pet.pet_id].rarity]
			if rarity.rare_plus then
				rarePlusHits += 1
				eq(p.pity.starter, 0, "rare+ resets pity")
			end
			if pityBefore >= ceiling then
				check(rarity.rare_plus, "pity at ceiling yields rare+")
			end
			total += 1
		end
	end
	check(rarePlusHits > 0, "batch covered rare+ hits")
	check(forcedHits > 0, "batch covered size-forced draws")
	-- Explicit guarantee + force cases.
	for _, c in conditions do
		for seed = 1, 20 do
			local p = freshProfile(100, c.pity, c.sizePity)
			local r = EggService.hatch(p, "starter", ctx(lcg(seed * 31)))
			validReward(p, r, c.name .. " " .. seed)
			if c.pity >= 80 then
				check(Rarities.byId[Pets.byId[r.pet.pet_id].rarity].rare_plus, "rare pity case gives rare+")
			end
			if c.sizePity >= 14 then
				eq(r.size_tier, 3, "size force case gives Large")
				eq(r.size_pity_forced, true, "size force flag")
			end
		end
	end
	check(total >= 800, "batch size")
end

-- Failure paths: no reward, no empty pet, nothing charged.
do
	local p = freshProfile(5, 7, 3)
	local before = snapshot(p)
	local r = EggService.hatch(p, "starter", ctx(lcg(1)))
	eq(r.ok, false, "short of tokens fails")
	eq(r.reason, "not_enough_tokens", "reason")
	eq(r.pet, nil, "no pet on failure")
	eq(snapshot(p), before, "failure leaves profile untouched")

	local r2 = EggService.hatch(p, "no_such_pool", ctx(lcg(1)))
	eq(r2.ok, false, "unknown pool fails")
	eq(snapshot(p), before, "unknown pool leaves profile untouched")

	-- Paid-looking source without Policy approval is refused before any change.
	local p3 = freshProfile(100, 0, 0)
	local before3 = snapshot(p3)
	local r3 = EggService.hatch(p3, "starter", ctx(lcg(1), "paid"))
	eq(r3.ok, false, "unapproved paid source refused")
	eq(r3.pet, nil, "no pet")
	eq(snapshot(p3), before3, "refusal leaves profile untouched")
end

print("gacha_show_03 PASS")
