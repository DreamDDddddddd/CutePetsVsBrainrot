--!strict
-- E-GACHA-SHOW-02: Policy gate (GS2-01..04), indirect-path census (GS2-05/06), codex same-source (GS2-07/08),
-- regression locks (GS2-09..11). Run: lune run tests/gacha_show_02

local fs = require("@lune/fs")

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local EggOdds = require("../src/ReplicatedStorage/Shared/EggOdds") :: any
local PaidRandom = require("../src/ReplicatedStorage/Shared/PaidRandom") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any
local EggService = require("../src/Server/EggService") :: any
local PaidRandomPolicy = require("../src/Server/PaidRandomPolicy") :: any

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

local bundle: any = {
	flags = cfg("FeatureFlags"),
	eggPools = cfg("EggPools"),
	pets = cfg("Pets"),
	rarities = cfg("Rarities"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	sizeTiers = cfg("SizeTiers"),
	fusions = cfg("Fusions"),
	materials = cfg("Materials"),
	gems = cfg("Gems"),
	products = cfg("Products"),
	constants = constants,
}

local function hatchCtx(source: string?, restricted: any): any
	return {
		spendSource = source,
		paidRandomRestricted = restricted,
		flags = bundle.flags,
		eggPools = bundle.eggPools,
		pets = bundle.pets,
		rarities = bundle.rarities,
		qualities = bundle.qualities,
		elements = bundle.elements,
		sizeTiers = bundle.sizeTiers,
		rng = function()
			return 0.001
		end,
	}
end

---------------------------------------------------------------- GS2-01..04 Policy
-- Manual scheduler so every ordering (answer / timeout / late answer) is deterministic.
local clock = 0
local timers: { { at: number, fn: () -> () } } = {}
local logs: { string } = {}
local pending: { [number]: (boolean, any) -> () } = {}
local changes = 0
local mode = "hold" -- hold = capture `done`, answered by the test
local scripted: { ok: boolean, info: any } = { ok = true, info = { ArePaidRandomItemsRestricted = false } }

local function advance(sec: number)
	clock += sec
	local due = {}
	local rest = {}
	for _, t in timers do
		table.insert(if t.at <= clock then due else rest, t)
	end
	timers = rest
	for _, t in due do
		t.fn()
	end
end

local function newPolicy(): any
	timers = {}
	logs = {}
	pending = {}
	changes = 0
	return PaidRandomPolicy.new({
		fetch = function(player: any, done: (boolean, any) -> ())
			if mode == "hold" then
				pending[player.UserId] = done
			else
				done(scripted.ok, scripted.info)
			end
		end,
		spawn = function(fn: () -> ())
			fn()
		end,
		delay = function(sec: number, fn: () -> ())
			table.insert(timers, { at = clock + sec, fn = fn })
		end,
		now = function()
			return clock
		end,
		log = function(line: string)
			table.insert(logs, line)
		end,
		onChange = function()
			changes += 1
		end,
		timeoutSec = 8,
		retrySec = 30,
	})
end

local function lastLog(): string
	return logs[#logs] or ""
end

local player = { UserId = 7 }

-- never asked / pending => restricted
do
	local pol = newPolicy()
	local r, why = pol:isRestricted(player)
	eq(r, true, "never-asked restricted")
	eq(why, "no_query", "never-asked reason")
	check(pending[7] ~= nil, "lazy query started")
	local r2, why2 = pol:isRestricted(player)
	eq(r2, true, "pending restricted")
	eq(why2, "pending", "pending reason")
end

-- injected true -> restricted; injected false -> open
do
	local pol = newPolicy()
	pol:request(player)
	pending[7](true, { ArePaidRandomItemsRestricted = true })
	local r, why = pol:isRestricted(player)
	eq(r, true, "true restricted")
	eq(why, "policy_true", "true reason")

	pol = newPolicy()
	pol:request(player)
	pending[7](true, { ArePaidRandomItemsRestricted = false })
	local r2 = pol:isRestricted(player)
	eq(r2, false, "false opens the gate")
	eq(changes, 1, "onChange fired once")
end

-- failure / bad result / missing field => restricted with a diagnosable log
for _, case in
	{
		{ ok = false, info = "boom", why = "fetch_error" },
		{ ok = true, info = nil, why = "bad_result" },
		{ ok = true, info = {}, why = "missing_field" },
		{ ok = true, info = { ArePaidRandomItemsRestricted = "false" }, why = "missing_field" },
		{
			ok = true,
			info = { ArePaidRandomItemsRestricted = nil, ArePaidRandomItemsRestricted2 = false },
			why = "missing_field",
		},
	}
do
	local pol = newPolicy()
	pol:request(player)
	pending[7](case.ok, case.info)
	local r, why = pol:isRestricted(player)
	eq(r, true, "fail closed " .. case.why)
	eq(why, case.why, "reason " .. case.why)
	check(string.find(lastLog(), case.why, 1, true) ~= nil, "log names " .. case.why)
end

-- timeout => restricted; late `false` must not open
do
	local pol = newPolicy()
	pol:request(player)
	advance(7)
	eq((pol:isRestricted(player)), true, "still pending before timeout")
	advance(2)
	local r, why = pol:isRestricted(player)
	eq(r, true, "timeout restricted")
	eq(why, "timeout", "timeout reason")
	pending[7](true, { ArePaidRandomItemsRestricted = false })
	eq((pol:isRestricted(player)), true, "late false does not open")
	check(string.find(lastLog(), "late_ignored", 1, true) ~= nil, "late callback logged")
end

-- answered in time, then the timer fires: timer must not undo the verdict
do
	local pol = newPolicy()
	pol:request(player)
	pending[7](true, { ArePaidRandomItemsRestricted = false })
	advance(20)
	eq((pol:isRestricted(player)), false, "timer after answer is a no-op")
end

-- stale request id: first query times out, retry opens, then the first (late) true/false cannot flip it
do
	local pol = newPolicy()
	pol:request(player)
	local firstDone = pending[7]
	advance(9)
	advance(30)
	eq((pol:isRestricted(player)), true, "retry window: still restricted on this call")
	local secondDone = pending[7]
	check(secondDone ~= firstDone, "retry issued a new request")
	secondDone(true, { ArePaidRandomItemsRestricted = false })
	eq((pol:isRestricted(player)), false, "retry answer opens")
	firstDone(true, { ArePaidRandomItemsRestricted = true })
	eq((pol:isRestricted(player)), false, "stale request cannot change a newer verdict")
	-- and the other way: a stale false cannot open a newer restricted verdict
	local pol2 = newPolicy()
	pol2:request(player)
	local old = pending[7]
	pol2:request(player)
	pending[7](true, { ArePaidRandomItemsRestricted = true })
	old(true, { ArePaidRandomItemsRestricted = false })
	eq((pol2:isRestricted(player)), true, "stale false cannot open newer restricted")
end

-- forget drops state => restricted again
do
	local pol = newPolicy()
	pol:request(player)
	pending[7](true, { ArePaidRandomItemsRestricted = false })
	pol:forget(player)
	eq((pol:isRestricted(player)), true, "forget => restricted")
end

-- Gate on the server spend path: true / nil / garbage reject without touching profile; false only opens the gate.
local function freshProfile(tokens: number): any
	local p = Factory.new(constants)
	p.egg_tokens = tokens
	return p
end

for _, verdict in { true, "false", 0, "garbage" } do
	local p = freshProfile(100)
	local before = #p.pets
	local r = EggService.hatch(p, "starter", hatchCtx("paid", verdict))
	eq(r.ok, false, "paid + restricted rejects")
	eq(r.reason, "paid_random_restricted", "paid reject reason")
	eq(p.egg_tokens, 100, "no deduction")
	eq(#p.pets, before, "no reward")
	eq(p.stats.hatches, 0, "no hatch counted")
	eq(p.pity.starter, nil, "pity untouched")
	eq(p.size_pity, 0, "size pity untouched")
end
do -- nil verdict from a paid source (forged / missing) also rejects
	local p = freshProfile(100)
	local r = EggService.hatch(p, "starter", hatchCtx("paid", nil))
	eq(r.reason, "paid_random_restricted", "nil verdict restricted")
	eq(p.egg_tokens, 100, "nil verdict no deduction")
	-- unknown source label is treated as paid
	local r2 = EggService.hatch(p, "starter", hatchCtx("voucher", true))
	eq(r2.reason, "paid_random_restricted", "unknown source restricted")
end
do -- false only opens the Policy door: balance / pool checks still apply
	local broke = freshProfile(0)
	local r = EggService.hatch(broke, "starter", hatchCtx("paid", false))
	eq(r.ok, false, "open but broke fails")
	eq(r.reason, "not_enough_tokens", "balance check still runs")
	local rich = freshProfile(100)
	local r2 = EggService.hatch(rich, "starter", hatchCtx("paid", false))
	eq(r2.ok, true, "open + paid + funded works")
	check(rich.egg_tokens < 100, "normal cost charged")
	local closed = EggService.hatch(freshProfile(100), "no_such_pool", hatchCtx("paid", false))
	eq(closed.ok, false, "pool check still runs")
end
do -- free core loop: gameplay-sourced hatch is not gated even when restricted
	local p = freshProfile(100)
	local r = EggService.hatch(p, "starter", hatchCtx("gameplay", true))
	eq(r.ok, true, "gameplay hatch works under restriction")
end
do -- unlabelled / unknown source fails closed: never a free pass through the paid-random gate
	for _, verdict in { true, "false", 0 } do
		local p = freshProfile(100)
		local r = EggService.hatch(p, "starter", hatchCtx(nil, verdict))
		eq(r.ok, false, "nil source blocked, verdict " .. tostring(verdict))
		eq(r.reason, "paid_random_restricted", "nil source reason")
		eq(p.egg_tokens, 100, "nil source: no deduction")
	end
	local noVerdict = EggService.hatch(freshProfile(100), "starter", hatchCtx(nil, nil))
	eq(noVerdict.ok, false, "nil source + nil verdict blocked")
	local open = EggService.hatch(freshProfile(100), "starter", hatchCtx(nil, false))
	eq(open.ok, true, "nil source follows the paid rule: open only on strict false")
end

-- Net wiring: server decides source + verdict; client payload never carries it.
do
	local net = fs.readFile("src/Server/Net.lua")
	check(string.find(net, "spendSource = PaidRandom.SOURCE_GAMEPLAY", 1, true) ~= nil, "Net labels hatch source")
	check(string.find(net, "deps.policy:isRestricted(player)", 1, true) ~= nil, "Net asks the policy")
	check(string.find(net, "paid_random_restricted = PaidRandom.NOTICE", 1, true) ~= nil, "Net reason text")
	local boot = fs.readFile("src/Server/Bootstrap.server.lua")
	check(string.find(boot, "policy:request(player)", 1, true) ~= nil, "Bootstrap requests on join")
	check(string.find(boot, "policy:forget(player)", 1, true) ~= nil, "Bootstrap forgets on leave")
	local mod = fs.readFile("src/Server/PaidRandomPolicy.lua")
	check(string.find(mod, "GetPolicyInfoForPlayerAsync", 1, true) ~= nil, "real PolicyService call")
	check(string.find(mod, "ArePaidRandomItemsRestricted", 1, true) ~= nil, "real field read")
	-- client never reads PolicyService itself
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	check(string.find(lobby, "PolicyService", 1, true) == nil, "client does not query policy")
end

-- StateView mirrors the server verdict; absent => restricted
do
	local p = Factory.new(constants)
	local closed = StateView.build(p, bundle, nil, false, { now = 0 })
	eq(closed.paidRandom.restricted, true, "state default restricted")
	eq(closed.paidRandom.notice, PaidRandom.NOTICE, "state notice")
	local open = StateView.build(p, bundle, nil, false, { now = 0, paidRandomRestricted = false })
	eq(open.paidRandom.restricted, false, "state open")
	eq(EggOdds.scanForbidden({ PaidRandom.NOTICE }), 0, "notice kids clean")
	eq(PaidRandom.NOTICE, "当前不可进行付费随机", "neutral notice text")
end

---------------------------------------------------------------- GS2-05/06 census
local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, out)
		elseif string.match(name, "%.lua$") or string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
end

local function lineOf(text: string, pattern: string): number?
	local at = string.find(text, pattern, 1, true)
	if at == nil then
		return nil
	end
	local _, newlines = string.gsub(string.sub(text, 1, at), "\n", "")
	return newlines + 1
end

local files: { string } = {}
walk("src", files)
check(#files >= 80, "scan covers the whole src tree, files=" .. #files)
local cache: { [string]: string } = {}
for _, path in files do
	cache[path] = fs.readFile(path)
end

local evidenceLines: { string } = {}
local seen: { [string]: boolean } = {}
for _, row in PaidRandom.census do
	seen[row.id] = true
	if row.evidence ~= nil then
		for _, ev in row.evidence do
			local text = cache[ev.file]
			check(text ~= nil, row.id .. " evidence file exists: " .. ev.file)
			local line = lineOf(text, ev.pattern)
			check(line ~= nil, row.id .. " evidence present: " .. ev.pattern)
			table.insert(evidenceLines, string.format("%s -> %s:%d", row.id, ev.file, line :: number))
		end
	end
	if row.scan ~= nil then
		for _, pattern in row.scan do
			for path, text in cache do
				if path == "src/ReplicatedStorage/Shared/PaidRandom.lua" then
					continue -- the census itself names the patterns
				end
				check(
					string.find(text, pattern, 1, true) == nil,
					row.id .. " N/A violated: " .. pattern .. " in " .. path
				)
			end
		end
	end
end
for _, id in { "egg_token_pack_small", "gem_reroll", "key_or_ticket", "robux_currency_to_hatch", "vip_token_bonus" } do
	check(seen[id] == true, "census row " .. id)
end

-- Receipt handler still grants nothing; the pack stays closed.
do
	local pack = bundle.products.byId.egg_token_pack_small
	eq(pack.enabled, false, "pack stays disabled")
	eq(pack.roblox_product_id, 0, "pack id stays 0")
	local mp = cache["src/Server/MarketplaceStub.lua"]
	check(string.find(mp, "egg_tokens", 1, true) ~= nil, "VIP path is the only token write here")
	local receiptAt = string.find(mp, "ProcessReceipt = function", 1, true) :: number
	local receiptBody = string.sub(mp, receiptAt, receiptAt + 220)
	check(string.find(receiptBody, "egg_tokens", 1, true) == nil, "receipt grants no tokens")
	check(string.find(receiptBody, "NotProcessedYet", 1, true) ~= nil, "receipt still NotProcessedYet")
	eq(bundle.flags.MVP_GEM_REROLL, false, "reroll flag closed")
	-- Only gameplay/VIP code writes egg_tokens upward; list the writers so a new one fails this test.
	local writers: { string } = {}
	for path, text in cache do
		if
			path ~= "src/ReplicatedStorage/Shared/PaidRandom.lua"
			and string.find(text, "egg_tokens +=", 1, true) ~= nil
		then
			table.insert(writers, path)
		end
	end
	table.sort(writers)
	eq(
		table.concat(writers, ","),
		"src/Server/DropService.lua,src/Server/MarketplaceStub.lua,src/Server/WaveRunner.lua",
		"egg_tokens credit sites unchanged"
	)
end

-- VIP is the one mixed-source row. Prove its paid entry is unwired today, and trip if config ever wires it
-- before the producer decides whether VIP token bonuses count as paid random (not decided here).
do
	local vip = bundle.products.byId.vip
	eq(
		vip.roblox_gamepass_id,
		0,
		"VIP gamepass id must stay 0 until the producer rules on VIP token bonus vs paid random; update census first"
	)
	local mp = cache["src/Server/MarketplaceStub.lua"]
	-- grants only reachable behind: id ~= 0 (attach / syncOwnership), Studio-only devGrant, or an already-saved vip flag
	local attachAt = string.find(mp, "function MarketplaceStub.attach", 1, true) :: number
	local gateAt = string.find(mp, "if passId ~= 0 and deps.flags.MVP_VIP == true then", attachAt, true) :: number
	local purchaseAt = string.find(mp, "PromptGamePassPurchaseFinished:Connect", attachAt, true) :: number
	check(gateAt < purchaseAt, "purchase event is connected only inside the id ~= 0 branch")
	local syncAt = string.find(mp, "function MarketplaceStub.syncOwnership", 1, true) :: number
	local earlyAt = string.find(mp, "if passId == 0 or deps.flags.MVP_VIP ~= true then", syncAt, true) :: number
	local ownsAt = string.find(mp, "UserOwnsGamePassAsync", syncAt, true) :: number
	check(earlyAt < ownsAt, "ownership lookup sits after the id == 0 early return")
	local earlyBody = string.sub(mp, earlyAt, ownsAt)
	check(string.find(earlyBody, "return\n", 1, true) ~= nil, "id == 0 branch returns")
	check(
		string.find(
			string.sub(earlyBody, 1, string.find(earlyBody, "return\n", 1, true) :: number),
			"grantVip",
			1,
			true
		) == nil,
		"id == 0 branch grants nothing"
	)
	local grantFiles: { string } = {}
	for path, text in cache do
		if string.find(text, "grantVip(", 1, true) ~= nil then
			table.insert(grantFiles, path)
		end
		if path ~= "src/Server/MarketplaceStub.lua" then
			for _, api in { "PromptGamePassPurchase", "UserOwnsGamePassAsync" } do
				check(string.find(text, api, 1, true) == nil, path .. " must not touch " .. api)
			end
		end
	end
	table.sort(grantFiles)
	eq(
		table.concat(grantFiles, ","),
		"src/Server/MarketplaceStub.lua,src/Server/ProfileService.lua",
		"VIP grant sites unchanged (stub + saved-flag reload)"
	)
	local net = cache["src/Server/Net.lua"]
	check(
		string.find(net, "MarketplaceStub.devGrant(profile, bundle.products.byId.vip, studio, bundle.flags)", 1, true)
			~= nil,
		"devGrant gets the Studio flag"
	)
	check(string.find(net, "local studio = RunService:IsStudio()", 1, true) ~= nil, "studio flag comes from RunService")
end

---------------------------------------------------------------- GS2-07/08 codex
local pityCases = { { 0, 0 }, { 40, 5 }, { 80, 0 }, { 0, 14 }, { 80, 14 } }
local checked = 0
for _, pet in bundle.pets.list do
	for _, pair in pityCases do
		local codex = EggOdds.codex(bundle, pet.id, pair[1], pair[2])
		eq(codex.forbiddenHits, 0, "codex kids clean " .. pet.id)
		for _, src in codex.sources do
			local nowView = EggOdds.view(bundle, src.poolId, pair[1], pair[2])
			local baseView = EggOdds.view(bundle, src.poolId, 0, 0)
			local row = nil
			for _, r in nowView.petRows do
				if r.id == pet.id then
					row = r
				end
			end
			local baseRow = nil
			for _, r in baseView.petRows do
				if r.id == pet.id then
					baseRow = r
				end
			end
			-- identical to the pre-hatch row, not recomputed
			local function same(a: any, b: any, what: string)
				eq(a == nil, b == nil, what .. " presence")
				if a ~= nil then
					eq(a.line, b.line, what .. " line")
					eq(a.pctText, b.pctText, what .. " pct")
					eq(a.weight, b.weight, what .. " weight")
				end
			end
			same(src.current, row, "current row " .. pet.id .. "/" .. src.poolId)
			same(src.base, baseRow, "base row")
			if row ~= nil then
				eq(src.currentLine, row.line, "pct/rounding identical to hatch drawer")
			else
				check(string.find(src.currentLine, EggOdds.ZERO_LABEL, 1, true) ~= nil, "zero says 本蛋不出")
			end
			eq(src.sizeBar, nowView.sizeBar, "size condition identical")
			eq(src.dynamic, nowView.dynamicNote ~= nil, "dynamic flag identical")
			checked += 1
		end
	end
end
check(checked > 20, "codex compared against view, n=" .. checked)

-- Multi-pool: listed per pool, never merged; pools not listing the pet are absent; unlisted pet invents nothing.
do
	local seenMulti = false
	for _, pet in bundle.pets.list do
		local codex = EggOdds.codex(bundle, pet.id, 0, 0)
		local ids: { [string]: boolean } = {}
		for _, src in codex.sources do
			check(ids[src.poolId] == nil, "pool listed once")
			ids[src.poolId] = true
		end
		for _, info in EggOdds.poolList(bundle.eggPools) do
			local pool = bundle.eggPools.byId[info.id]
			local listed = false
			for _, entry in pool.entries do
				if entry.pet_id == pet.id and pet.reserved ~= true then
					listed = true
				end
			end
			eq(ids[info.id] == true, listed, "source pools match EggPools " .. pet.id .. "/" .. info.id)
		end
		if #codex.sources >= 2 then
			seenMulti = true
		end
		if #codex.sources == 0 then
			check(table.find(codex.lines, EggOdds.CODEX_NONE) ~= nil, "no source says so")
			for _, line in codex.lines do
				check(string.find(line, "%d%%") == nil, "no invented % for unlisted pet")
			end
		end
	end
	check(seenMulti, "at least one pet appears in several pools in config")
	local ghost = EggOdds.codex(bundle, "no_such_pet", 0, 0)
	eq(#ghost.sources, 0, "unknown pet has no sources")
end

-- Base vs current labelled; dynamic adds the same notes as the drawer.
do
	local starterPet = bundle.eggPools.byId.starter.entries[1].pet_id
	local flat = EggOdds.codex(bundle, starterPet, 0, 0)
	check(table.find(flat.lines, EggOdds.CODEX_BASE .. "  " .. flat.sources[1].base.line) ~= nil, "base line present")
	for _, line in flat.lines do
		check(string.find(line, EggOdds.CODEX_NOW, 1, true) == nil, "no 当前 block when nothing is dynamic")
	end
	local soft = EggOdds.codex(bundle, starterPet, 80, 14)
	check(table.find(soft.lines, EggOdds.DYNAMIC_NOTE) ~= nil, "dynamic note shown")
	check(table.find(soft.lines, "大档进度 14/15") ~= nil, "size condition shown")
end

-- No second weight→% path: codex source text contains no weight math of its own, and Lobby reuses it.
do
	local src = cache["src/ReplicatedStorage/Shared/EggOdds.lua"]
	local at = string.find(src, "function EggOdds.codex", 1, true) :: number
	local codexSrc = string.sub(src, at)
	for _, banned in { "adjustWeight", "formatPct", "/ total", "* 100", "weight /" } do
		check(string.find(codexSrc, banned, 1, true) == nil, "codex has no own conversion: " .. banned)
	end
	check(string.find(codexSrc, "EggOdds.view(", 1, true) ~= nil, "codex calls view")
	local lobby = cache["src/Client/Lobby.client.lua"]
	check(string.find(lobby, "EggOdds.codex(", 1, true) ~= nil, "pets drawer calls codex")
	check(string.find(lobby, "oddsPityInputs()", 1, true) ~= nil, "same pity inputs helper")
	local count = 0
	for _ in string.gmatch(lobby, "oddsPityInputs%(%)") do
		count += 1
	end
	check(count >= 3, "egg drawer and codex share inputs")
	for _, path in files do
		if path ~= "src/ReplicatedStorage/Shared/EggOdds.lua" then
			check(
				string.find(cache[path], "function .*adjustWeight", 1) == nil or path == "src/Server/EggService.lua",
				"no extra adjustWeight copy: " .. path
			)
		end
	end
	-- codex sits in the pets drawer, not the fuse drawer
	local fuseA = string.find(lobby, "-- Fuse drawer", 1, true) :: number
	local fuseB = string.find(lobby, "-- More drawer", 1, true) :: number
	local fuseSection = string.sub(lobby, fuseA, fuseB - 1)
	check(string.find(fuseSection, "codex", 1, true) == nil, "fuse drawer has no codex")
	check(string.find(fuseSection, "EggOdds", 1, true) == nil, "fuse drawer has no EggOdds")
	local petsAt = string.find(lobby, "refreshPetCodex", 1, true) :: number
	check(petsAt < fuseA, "codex panel defined before fuse drawer")
end

---------------------------------------------------------------- GS2-09..11 locks
do
	local texts: { string } = { PaidRandom.NOTICE }
	for _, v in
		{ EggOdds.CODEX_TITLE, EggOdds.CODEX_POOL_NOTE, EggOdds.CODEX_BASE, EggOdds.CODEX_NOW, EggOdds.CODEX_NONE }
	do
		table.insert(texts, v)
	end
	for _, row in PaidRandom.census do
		table.insert(texts, row.chain)
	end
	eq(EggOdds.scanForbidden(texts), 0, "new strings kids clean")
	local net = cache["src/Server/Net.lua"]
	local at = string.find(net, "paid_random_restricted", 1, true)
	check(at ~= nil, "reason registered")
	for _, bad in { "快抽", "别错过", "保证", "必出" } do
		check(string.find(PaidRandom.NOTICE, bad, 1, true) == nil, "notice has no " .. bad)
	end
	-- fuse regression: no % table, no pity access
	for _, path in
		{ "src/ReplicatedStorage/Shared/TraitFuse.lua", "src/Server/FuseService.lua", "src/Server/CombineService.lua" }
	do
		check(string.find(cache[path], "EggOdds", 1, true) == nil, path .. " no EggOdds")
		check(string.find(cache[path], "size_pity", 1, true) == nil, path .. " no size_pity")
		check(string.find(cache[path], ".pity", 1, true) == nil, path .. " no pity")
		check(string.find(cache[path], "PaidRandom", 1, true) == nil, path .. " no paid-random hook")
	end
	-- config untouched
	local waves = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
	eq(#waves, 2339, "Waves.lua size")
	eq(bundle.sizeTiers.byId[1].weight, 60, "w1")
	eq(bundle.sizeTiers.byId[2].weight, 30, "w2")
	eq(bundle.sizeTiers.byId[3].weight, 10, "w3")
	eq(EggService.SIZE_PITY_FORCE_AT, 14, "14")
	eq(EggOdds.SIZE_PITY_CEILING, 15, "15")
	eq(bundle.eggPools.byId.starter.entries[1].weight, 300, "pet weight")
	eq(bundle.qualities.byId.Normal.egg_weight, 92, "quality weight")
	eq(bundle.eggPools.byId.starter.pity.rare_plus_ceiling, 80, "rare pity cap")
end

print("evidence:")
for _, line in evidenceLines do
	print("  " .. line)
end
print(string.format("scanned %d files; codex comparisons %d", #files, checked))
print("gacha_show_02 ok")
