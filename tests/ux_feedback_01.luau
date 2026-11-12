--!strict
-- E-UX-FEEDBACK-01 acceptance micro-cases (UX-01 offer clock, UX-02 collection tips).
-- Server side: the real offerRogue / submitCard text is extracted from
-- src/Server/WaveRunner.lua and run with a fake os.clock / os.time / task.wait.
-- Client side: real RogueOffer.reduce, and the real Lobby StatePush text
-- extracted and run with a real CollectionFeedback session.
-- Not Studio, not a render check.
-- Run: lune run tests/ux_feedback_01.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local RogueOffer = require("../src/ReplicatedStorage/Shared/RogueOffer") :: any
local CollectionFeedback = require("../src/ReplicatedStorage/Shared/CollectionFeedback") :: any
local CombineRules = require("../src/ReplicatedStorage/Shared/CombineRules") :: any
local StateView = require("../src/ReplicatedStorage/Shared/StateView") :: any
local StateDiff = require("../src/ReplicatedStorage/Shared/StateDiff") :: any
local SquadPlan = require("../src/ReplicatedStorage/Shared/SquadPlan") :: any
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory") :: any
local constants = require("../src/ReplicatedStorage/Shared/Constants") :: any

local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end

local passed = 0
local function check(ok: boolean, message: string)
	if not ok then
		error("FAIL " .. message, 2)
	end
	passed += 1
end
local function eq(a: any, b: any, message: string)
	if a ~= b then
		error("FAIL " .. message .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
	passed += 1
end
local function case(id: string, text: string)
	print(string.format("[%s] %s", id, text))
end

local function between(src: string, a: string, b: string): string
	local i = string.find(src, a, 1, true)
	check(i ~= nil, "missing start anchor: " .. a)
	local j = string.find(src, b, (i :: number) + #a, true)
	check(j ~= nil, "missing end anchor: " .. b)
	return string.sub(src, i :: number, (j :: number) - 1)
end

----------------------------------------------------------------------
-- UX-01 server side: extracted production offerRogue + submitCard.
----------------------------------------------------------------------
local wr = fs.readFile("src/Server/WaveRunner.lua")
local offerSrc = between(wr, "local function offerRogue(", "\nend\n\nlocal function killEnemy") .. "\nend"
local submitSrc = between(wr, "function WaveRunner.submitCard(", "\nend\n\n-- E-FRONTLINE-BOOST-01") .. "\nend"
check(string.find(offerSrc, "RogueOffer.timedOut", 1, true) ~= nil, "offerRogue uses RogueOffer.timedOut")
check(string.find(offerSrc, "or cards[1]", 1, true) ~= nil, "default stays cards[1]")
check(string.find(wr, "DURATION_SECONDS", 1, true) ~= nil, "WaveRunner uses the shared 12s duration")

local serverChunk = table.concat({
	"local RogueOffer, applyCard, sessions, os, task = ...",
	"local WaveRunner = {}",
	offerSrc,
	submitSrc,
	"return offerRogue, WaveRunner.submitCard",
}, "\n")

type Rig = {
	offer: (session: any, cards: { any }) -> (),
	submit: (card: string, offerId: any) -> boolean,
	session: any,
	applied: { string },
	pushes: { any },
	clock: () -> number,
	hook: (at: number, fn: () -> ()) -> (),
	setNow: (clock: number, unix: number) -> (),
}

local function serverRig(): Rig
	local clock, unix = 0.0, 1000
	local hooks: { { at: number, fn: () -> () } } = {}
	local applied: { string } = {}
	local pushes: { any } = {}
	local player = { UserId = 1 }
	local sessions: any = {}
	local fakeOs = {
		clock = function()
			return clock
		end,
		time = function()
			return unix
		end,
	}
	-- Stand-in for Workspace:GetServerTimeNow. Not the device os.time above.
	RogueOffer._platformReader = function()
		return unix
	end
	local fakeTask = {
		wait = function(dt: number)
			clock += dt
			unix = unix + math.floor(dt) -- coarse unix seconds; skew is part of the model
			for i = #hooks, 1, -1 do
				local h = hooks[i]
				if clock >= h.at - 1e-9 then
					table.remove(hooks, i)
					h.fn()
				end
			end
			return dt
		end,
	}
	local offerRogue, submitCard = luau.load(serverChunk, { debugName = "ux01-server" })(
		RogueOffer,
		function(_session: any, card: any)
			table.insert(applied, card.id)
		end,
		sessions,
		fakeOs,
		fakeTask
	)
	local rig: any = {
		session = nil,
		applied = applied,
		pushes = pushes,
		clock = function()
			return clock
		end,
		setNow = function(c: number, u: number)
			clock, unix = c, u
		end,
		hook = function(at: number, fn: () -> ())
			table.insert(hooks, { at = at, fn = fn })
		end,
	}
	rig.offer = function(session: any, cards: { any })
		rig.session = session
		sessions[player] = session
		offerRogue(player, session, {
			pickRogue = function()
				return cards
			end,
			bundle = { rogue = {}, flags = {} },
			rng = function()
				return 0.5
			end,
			push = function()
				table.insert(pushes, session.public.rogueOffer)
			end,
			log = function() end,
		})
	end
	rig.submit = function(card: string, offerId: any)
		return submitCard(player, card, offerId)
	end
	return rig :: Rig
end

local function freshSession(matchSeq: number): any
	return { public = { status = "fighting" }, matchSeq = matchSeq, mods = {}, cancelled = false }
end

local deck = {
	{ id = "c1", display_name = "首牌甲", detail = "d1" },
	{ id = "c2", display_name = "次牌乙", detail = "d2" },
	{ id = "c3", display_name = "三牌丙", detail = "d3" },
}
local deck2 = {
	{ id = "d1", display_name = "新首牌", detail = "x1" },
	{ id = "d2", display_name = "新次牌", detail = "x2" },
	{ id = "d3", display_name = "新三牌", detail = "x3" },
}

do
	case("R1", "early pick ends the offer; clock stops")
	local rig = serverRig()
	local session = freshSession(7)
	local startedAt = rig.clock()
	local seenOffer: any = nil
	rig.hook(3, function()
		seenOffer = session.public.rogueOffer
		check(rig.submit("c2", seenOffer.offerId), "pick accepted for current offerId")
	end)
	rig.offer(session, deck)
	eq(rig.applied[1], "c2", "R1 picked card applied, not cards[1]")
	check(rig.clock() - startedAt < 12, "R1 server clock stopped early")
	eq(session.public.rogueOffer, nil, "R1 offer cleared at once")
	eq(session.public.status, "fighting", "R1 status back to fighting")
	-- UI side: the next view has no offer, so the slot hides immediately.
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = seenOffer }, 1003)
	eq(slot.visible, true, "R1 visible while offered")
	slot = RogueOffer.reduce(slot, { active = true, status = "fighting", rogueOffer = nil }, 1003)
	eq(slot.visible, false, "R1 hidden on the no-offer view")
	eq(slot.remaining, nil, "R1 no remaining after pick")
	eq(slot.caption, nil, "R1 no caption after pick")
end

do
	case("R2", "timeout adopts this round's cards[1]; shown name == cards[1] name")
	local rig = serverRig()
	local session = freshSession(7)
	local shown: any = nil
	rig.hook(0.05, function()
		shown = session.public.rogueOffer
	end)
	rig.offer(session, deck)
	eq(rig.applied[1], "c1", "R2 default card is cards[1]")
	check(rig.clock() >= 12, "R2 waited the full server 12s")
	check(rig.clock() < 12.5, "R2 did not wait materially longer than 12s")
	eq(shown.defaultCardId, "c1", "R2 offer metadata defaultCardId == cards[1].id")
	eq(shown.defaultCardName, "首牌甲", "R2 offer metadata defaultCardName == cards[1] name")
	eq(shown.deadline, shown.serverNow + 12, "R2 deadline = publish time + 12")
	local caption = RogueOffer.caption(shown, RogueOffer.remaining(shown.serverNow + 4, shown))
	check(string.find(caption, "超时将采用本轮第一张：首牌甲", 1, true) ~= nil, "R2 caption names cards[1]")
	check(string.find(caption, "剩余 8 秒", 1, true) ~= nil, "R2 caption remaining from deadline")
end

do
	case("R3", "consecutive offers: new deadline, no carry-over")
	local rig = serverRig()
	local s1 = freshSession(7)
	local first: any = nil
	rig.hook(0.05, function()
		first = s1.public.rogueOffer
	end)
	rig.offer(s1, deck)
	local s2 = s1 -- same match, next offer
	rig.setNow(rig.clock() + 20, 1000 + 12 + 20)
	local second: any = nil
	rig.hook(rig.clock() + 0.05, function()
		second = s2.public.rogueOffer
	end)
	rig.offer(s2, deck2)
	check(second.offerId > first.offerId, "R3 offerId increases")
	eq(second.matchId, first.matchId, "R3 same matchId")
	check(second.deadline > first.deadline, "R3 deadline is the new one")
	eq(second.deadline, second.serverNow + 12, "R3 new deadline from new publish time")
	eq(second.defaultCardName, "新首牌", "R3 default name is the new cards[1]")
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = first }, first.serverNow + 10)
	eq(slot.remaining, 2, "R3 old offer shows 2s left late in its life")
	slot = RogueOffer.reduce(slot, { active = true, status = "rogue", rogueOffer = second }, second.serverNow + 1)
	eq(slot.remaining, 11, "R3 new offer computed from its own deadline")
	check(string.find(slot.caption, "新首牌", 1, true) ~= nil, "R3 caption has the new first card")
	check(string.find(slot.caption, "首牌甲", 1, true) == nil, "R3 caption has no old card name")
end

do
	case("R4", "cancel / back to lobby / reopen leaves nothing behind")
	local offerA = RogueOffer.buildPublic(deck, 1, 5000, 3, 12)
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = offerA }, 5002)
	eq(slot.remaining, 10, "R4 shown")
	slot = RogueOffer.reduce(slot, nil, 5003)
	eq(slot.visible, false, "R4 hidden when match is nil (back to lobby)")
	eq(slot.remaining, nil, "R4 no remaining")
	eq(slot.caption, nil, "R4 no caption")
	slot = RogueOffer.reduce(slot, { active = false, status = "victory" }, 5004)
	eq(slot.visible, false, "R4 hidden on non-rogue status")
	-- reopen: new match, offer id restarts at 1 but matchId is higher
	local offerB = RogueOffer.buildPublic(deck2, 1, 6000, 4, 12)
	slot = RogueOffer.reduce(slot, { active = true, status = "rogue", rogueOffer = offerB }, 6000)
	eq(slot.visible, true, "R4 reopen visible")
	eq(slot.remaining, 12, "R4 reopen starts from its own full deadline")
	check(string.find(slot.caption, "新首牌", 1, true) ~= nil, "R4 reopen shows new cards[1]")
end

do
	case("R5", "late old offer must not revive the previous remaining time")
	local o1 = RogueOffer.buildPublic(deck, 1, 7000, 9, 12)
	local o2 = RogueOffer.buildPublic(deck2, 2, 7012, 9, 12)
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = o2 }, 7014)
	eq(slot.remaining, 10, "R5 on offer 2")
	slot = RogueOffer.reduce(slot, { active = true, status = "rogue", rogueOffer = o1 }, 7015)
	eq(slot.remaining, 10, "R5 stale lower offerId keeps offer-2 slot (no old 12s)")
	eq(slot.showingId, 2, "R5 still showing offer 2")
	-- after the modal closed, a late old push must stay hidden
	local closed = RogueOffer.reduce(slot, { active = true, status = "fighting" }, 7016)
	eq(closed.visible, false, "R5 closed")
	local late = RogueOffer.reduce(closed, { active = true, status = "rogue", rogueOffer = o1 }, 7017)
	eq(late.visible, false, "R5 late same-match old offer stays hidden after close")
	-- an older match arriving late is also dropped
	local oldMatch = RogueOffer.buildPublic(deck, 5, 7018, 8, 12)
	local lateMatch = RogueOffer.reduce(closed, { active = true, status = "rogue", rogueOffer = oldMatch }, 7018)
	eq(lateMatch.visible, false, "R5 older matchId stays hidden")
end

do
	case("R6", "late / wrong-offer pick cannot choose the next round's card")
	local rig = serverRig()
	local session = freshSession(7)
	local firstId = 0
	local results: { boolean } = {}
	rig.hook(0.05, function()
		firstId = session.public.rogueOffer.offerId
	end)
	rig.offer(session, deck) -- times out
	eq(rig.applied[1], "c1", "R6 first offer timed out to cards[1]")
	check(rig.submit("c2", firstId) == false, "R6 pick after the offer ended is refused (not waiting)")
	-- second offer; a late pick for offer 1 arrives mid-wait
	rig.setNow(rig.clock() + 5, 1100)
	rig.hook(rig.clock() + 2, function()
		table.insert(results, rig.submit("d2", firstId))
		table.insert(results, rig.submit("d2", nil))
		table.insert(results, rig.submit("d2", firstId + 5))
	end)
	rig.offer(session, deck2)
	eq(results[1], false, "R6 old offerId refused")
	eq(results[2], false, "R6 missing offerId refused")
	eq(results[3], false, "R6 wrong offerId refused")
	eq(rig.applied[2], "d1", "R6 stale picks did not choose; round timed out to its own cards[1]")
	-- Net layer forwards payload.offerId
	local net = fs.readFile("src/Server/Net.lua")
	check(
		string.find(net, "local offerId = if type(payload) == \"table\" then payload.offerId else nil", 1, true) ~= nil
			and string.find(net, "WaveRunner.submitCard(player, cardId, offerId)", 1, true) ~= nil,
		"R6 Net.PickRogueCard passes payload.offerId to submitCard"
	)
end

do
	case("R7", "no deadline: no invented client countdown")
	local bare = {
		cards = { { id = "c1", displayName = "首牌甲", detail = "d" } },
		offerId = 1,
		defaultCardName = "首牌甲",
	}
	eq(RogueOffer.remaining(9999, bare), nil, "R7 remaining nil")
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = bare }, 9999)
	eq(slot.remaining, nil, "R7 slot remaining nil")
	eq(slot.clockBound, false, "R7 not clock-bound")
	check(string.find(slot.caption or "", "剩余", 1, true) == nil, "R7 no countdown text")
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	check(string.find(lobby, "PickRogueCard\", { cardId = card.id, offerId = pickOfferId }", 1, true) ~= nil, "R7 Lobby sends offerId")
	check(string.find(lobby, "applyRogueClock()", 1, true) ~= nil, "R7 render drives the modal from applyRogueClock")
	check(string.find(lobby, "modal.Visible = offer ~= nil", 1, true) == nil, "R7 old always-visible modal line is gone")
	check(string.find(lobby, "DURATION_SECONDS", 1, true) == nil, "R7 client does not hold a 12s constant")
	local clockAt = string.find(lobby, "local function applyRogueClock()", 1, true)
	local clockEnd = if clockAt then string.find(lobby, "local function startRogueClock", clockAt, true) else nil
	local clockFn = if clockAt and clockEnd then string.sub(lobby, clockAt, clockEnd - 1) else ""
	check(
		string.find(clockFn, "RogueOffer.platformUnix()", 1, true) ~= nil
			and string.find(clockFn, "os.time()", 1, true) == nil,
		"R7 client reads GetServerTimeNow via platformUnix, not device os.time"
	)
end

----------------------------------------------------------------------
-- UX-02: real StateView.build + CollectionFeedback.
----------------------------------------------------------------------
local pets = cfg("Pets")
local flags: any = {}
for k, v in cfg("FeatureFlags") do
	flags[k] = v
end
local function makeBundle(overrides: any?): any
	local b: any = {
		flags = flags,
		eggPools = cfg("EggPools"),
		pets = pets,
		rarities = cfg("Rarities"),
		qualities = cfg("Qualities"),
		elements = cfg("Elements"),
		sizeTiers = cfg("SizeTiers"),
		fusions = cfg("Fusions"),
		materials = cfg("Materials"),
		gems = cfg("Gems"),
		products = cfg("Products"),
		combine = cfg("PetCombine"),
		constants = constants,
		waves = cfg("Waves"),
	}
	if overrides then
		for k, v in overrides do
			b[k] = v
		end
	end
	return b
end

local rangedIds: { string } = {}
local meleeIds: { string } = {}
for _, t in pets.list do
	if t.enabled == true and t.reserved ~= true then
		if t.range_class == "Melee" then
			table.insert(meleeIds, t.id)
		else
			table.insert(rangedIds, t.id)
		end
	end
end
check(#rangedIds >= 2, "fixture: at least two ranged pets")

local function addPet(profile: any, petId: string, level: number, quality: string?, element: string?)
	return Factory.addPet(profile, {
		pet_id = petId,
		quality_mutation = quality or "Normal",
		element_mutation = element or "fire",
		level = level,
	})
end

local function view(profile: any, bundle: any): any
	return StateView.build(profile, bundle, nil, false, nil)
end

local function textOf(tip: any): string
	return if tip then tip.text else ""
end

do
	case("H1", "new vs already-owned copy; no power words")
	local bundle = makeBundle()
	local profile = Factory.new(constants)
	profile.coins = 0
	addPet(profile, rangedIds[1], 5)
	local prev = view(profile, bundle)
	addPet(profile, rangedIds[2], 1)
	local afterNew = view(profile, bundle)
	local d1 = CollectionFeedback.hatchDelta(prev, afterNew)
	eq(d1.kind, "new_species", "H1 new species kind")
	local t1 = CollectionFeedback.hatchText(d1)
	check(string.find(t1, "新收集", 1, true) ~= nil, "H1 new text says 新收集")
	addPet(profile, rangedIds[2], 1)
	local afterDup = view(profile, bundle)
	local d2 = CollectionFeedback.hatchDelta(afterNew, afterDup)
	eq(d2.kind, "already_owned", "H1 duplicate kind")
	local t2 = CollectionFeedback.hatchText(d2)
	check(string.find(t2, "已拥有", 1, true) ~= nil, "H1 dup text says 已拥有")
	check(t1 ~= t2, "H1 texts differ")
	for _, text in { t1, t2 } do
		check(not CollectionFeedback.containsPowerClaim(text), "H1 no power claim: " .. text)
	end
	check(CollectionFeedback.containsPowerClaim("变强了"), "H1 filter catches 变强")
	check(CollectionFeedback.containsPowerClaim("战力 +1"), "H1 filter catches 战力")
	check(CollectionFeedback.containsPowerClaim("DPS 5"), "H1 filter catches DPS")
	check(CollectionFeedback.containsPowerClaim("更强"), "H1 filter catches 更强")
end

do
	case("H2", "fieldable vs fielded; full squad new pet is not 'fielded' / 'fieldable'")
	local bundle = makeBundle()
	local profile = Factory.new(constants)
	for i = 1, constants.SQUAD_SIZE do
		addPet(profile, rangedIds[(i % #rangedIds) + 1], 10 + i)
	end
	local prev = view(profile, bundle)
	eq(prev.squadCount, constants.SQUAD_SIZE, "H2 squad is full")
	local newbie = addPet(profile, rangedIds[1], 1)
	local full = view(profile, bundle)
	check(full.squad[newbie.instance_id] ~= true, "H2 new pet not in squad (auto-field order untouched)")
	check(full.fieldable[newbie.instance_id] ~= true, "H2 not fieldable when full")
	local text = CollectionFeedback.hatchText(CollectionFeedback.hatchDelta(prev, full))
	check(string.find(text, "未上阵", 1, true) ~= nil, "H2 says 未上阵")
	check(string.find(text, "可上阵", 1, true) == nil, "H2 does not say 可上阵")
	check(string.find(text, "已上阵", 1, true) == nil, "H2 does not say 已上阵")
	check(not CollectionFeedback.containsPowerClaim(text), "H2 no power claim")
	-- a seat is open -> auto-field puts it in; text says 已上阵 and then 可上阵 only when open but not in
	local roomy = Factory.new(constants)
	addPet(roomy, rangedIds[1], 3)
	local rprev = view(roomy, bundle)
	local fresh = addPet(roomy, rangedIds[2], 1)
	local rnext = view(roomy, bundle)
	local rtext = CollectionFeedback.hatchText(CollectionFeedback.hatchDelta(rprev, rnext))
	check(rnext.squad[fresh.instance_id] == true, "H2 roomy squad auto-fields the new pet")
	check(string.find(rtext, "已上阵", 1, true) ~= nil, "H2 roomy says 已上阵")
	-- fieldable but not fielded wording
	local synthetic = CollectionFeedback.hatchText({
		kind = "new_species",
		displayName = "甲",
		fielded = false,
		canField = true,
		fieldChanged = false,
	})
	check(string.find(synthetic, "可上阵，未上阵", 1, true) ~= nil, "H2 fieldable-not-fielded wording")
	local changed = CollectionFeedback.hatchText({
		kind = "new_species",
		displayName = "甲",
		fielded = false,
		canField = false,
		fieldChanged = true,
	})
	check(string.find(changed, "上阵名单有变化", 1, true) ~= nil, "H2 squad change reported separately")
end

-- shared builder: two upgrade-affordable + one combine-ready lobby view
local function lobbyProfile(bundle: any, coins: number)
	local profile = Factory.new(constants)
	profile.coins = coins
	local pets4 = {}
	for _ = 1, 4 do
		table.insert(pets4, addPet(profile, rangedIds[1], 1, "Normal", "fire"))
	end
	return profile, pets4
end

do
	case("H3", "lobby tips appear: upgrade, combine, new pet (hatch)")
	local bundle = makeBundle()
	local rich, _ = lobbyProfile(bundle, 1000000)
	local session = CollectionFeedback.newSession()
	local v = view(rich, bundle)
	local tip = CollectionFeedback.observe(session, v, v, { inCombat = false })
	check(tip ~= nil, "H3 a tip shows")
	eq(tip.kind, "combine", "H3 combine has priority and shows")
	check(string.find(tip.text, "4 合 1", 1, true) ~= nil, "H3 combine text")
	local session2 = CollectionFeedback.newSession()
	local solo = Factory.new(constants)
	solo.coins = 1000000
	addPet(solo, rangedIds[1], 1)
	local sv = view(solo, bundle)
	local upgrade = CollectionFeedback.observe(session2, sv, sv, { inCombat = false })
	eq(upgrade.kind, "upgrade", "H3 upgrade tip")
	check(string.find(upgrade.text, "金币可升级", 1, true) ~= nil, "H3 upgrade text")
	local session3 = CollectionFeedback.newSession()
	local before = view(solo, bundle)
	addPet(solo, rangedIds[2], 1)
	local after = view(solo, bundle)
	local hatch = CollectionFeedback.observe(session3, before, after, { hatchSuccessConsumed = { { seq = 1, requestId = "r1" } }, inCombat = false })
	eq(hatch.kind, "hatch", "H3 hatch tip")
	check(string.find(hatch.text, "新收集", 1, true) ~= nil, "H3 hatch text 新收集")
	for _, t in { tip.text, upgrade.text, hatch.text } do
		check(not CollectionFeedback.containsPowerClaim(t), "H3 no power words: " .. t)
	end
	-- combat suppresses everything
	local session4 = CollectionFeedback.newSession()
	eq(CollectionFeedback.observe(session4, v, v, { inCombat = true }), nil, "H3 no tip in combat")
end

do
	case("H4", "close dedupes the same fingerprint")
	local bundle = makeBundle()
	local profile = Factory.new(constants)
	profile.coins = 1000000
	addPet(profile, rangedIds[1], 1)
	local v = view(profile, bundle)
	local session = CollectionFeedback.newSession()
	local tip = CollectionFeedback.observe(session, v, v, { inCombat = false })
	check(tip ~= nil, "H4 shown")
	local fp = tip.fingerprint
	CollectionFeedback.dismiss(session, v)
	eq(session.current, nil, "H4 closed")
	for _ = 1, 3 do
		local again = CollectionFeedback.observe(session, v, view(profile, bundle), { inCombat = false })
		eq(again, nil, "H4 same condition does not re-pop")
	end
	-- a different condition (another pet) is a different fingerprint and may show
	addPet(profile, rangedIds[2], 1)
	local v2 = view(profile, bundle)
	local other = CollectionFeedback.observe(session, v, v2, { inCombat = false })
	check(other ~= nil and other.fingerprint ~= fp, "H4 a different fingerprint is allowed")
	eq(CollectionFeedback.PREFERENCE_SCOPE, "session", "H4 scope is session")
	eq(CollectionFeedback.PREFERENCE_STORE, "client-memory", "H4 store is client memory")
	-- dismissal lives only in the session table, never in the profile
	check(profile.flags.ux_tip_dismissed == nil, "H4 nothing written into profile.flags")
	-- new session (rejoin) starts clean
	local rejoin = CollectionFeedback.newSession()
	check(CollectionFeedback.observe(rejoin, v, v, { inCombat = false }) ~= nil, "H4 new session shows it again")
end

do
	case("H5", "coins no longer enough -> upgrade tip withdrawn")
	local bundle = makeBundle()
	local profile = Factory.new(constants)
	addPet(profile, rangedIds[1], 1)
	local cost = view(Factory.new(constants), bundle) and nil
	profile.coins = 1000000
	local session = CollectionFeedback.newSession()
	local rich = view(profile, bundle)
	local tip = CollectionFeedback.observe(session, rich, rich, { inCombat = false })
	eq(tip.kind, "upgrade", "H5 shown while affordable")
	local price = rich.pets[1].nextLevelCost
	check(type(price) == "number" and price > 0, "H5 live quote exists")
	profile.coins = price - 1
	local poor = view(profile, bundle)
	eq(CollectionFeedback.observe(session, rich, poor, { inCombat = false }), nil, "H5 withdrawn when short by 1")
	eq(session.current, nil, "H5 current cleared")
	profile.coins = price
	local exact = view(profile, bundle)
	check(CollectionFeedback.observe(session, poor, exact, { inCombat = false }) ~= nil, "H5 back at exactly the quote")
	local _ = cost
end

do
	case("H6", "combine material consumed -> combine tip withdrawn")
	local bundle = makeBundle()
	local profile, four = lobbyProfile(bundle, 0)
	local session = CollectionFeedback.newSession()
	local ready = view(profile, bundle)
	eq(#ready.combineReady, 1, "H6 combineReady has the group")
	local tip = CollectionFeedback.observe(session, ready, ready, { inCombat = false })
	eq(tip.kind, "combine", "H6 combine tip shown")
	-- consume one material through the production combine path pieces
	Factory.removePet(profile, four[1].instance_id)
	local after = view(profile, bundle)
	eq(#after.combineReady, 0, "H6 combineReady empty after consumption")
	eq(CollectionFeedback.observe(session, ready, after, { inCombat = false }), nil, "H6 tip withdrawn")
	-- pet consumed after a dismissal drops the dismissal too, so a re-formed group can show again
	local p2, four2 = lobbyProfile(bundle, 0)
	local s2 = CollectionFeedback.newSession()
	local v2 = view(p2, bundle)
	CollectionFeedback.observe(s2, v2, v2, { inCombat = false })
	CollectionFeedback.dismiss(s2, v2)
	Factory.removePet(p2, four2[1].instance_id)
	local broken = view(p2, bundle)
	CollectionFeedback.observe(s2, v2, broken, { inCombat = false })
	addPet(p2, rangedIds[1], 1, "Normal", "fire")
	local rebuilt = view(p2, bundle)
	check(CollectionFeedback.observe(s2, broken, rebuilt, { inCombat = false }) ~= nil, "H6 re-formed group may show once more")
end

do
	case("H7", "tip is non-modal: source wiring + logical non-blocking")
	local lobby = fs.readFile("src/Client/Lobby.client.lua")
	local tipDef = between(lobby, 'lobbyTip.Name = "LobbyLightTip"', "lobbyTipText")
	check(string.find(tipDef, "Visible = false", 1, true) ~= nil, "H7 hidden by default")
	check(string.find(tipDef, "ZIndex = 12", 1, true) ~= nil, "H7 tip ZIndex is below the 30 modal")
	check(string.find(lobby, "lobbyTip.Active", 1, true) == nil and string.find(lobby, "Modal = true", 1, true) == nil, "H7 tip does not sink input")
	local sync = between(lobby, "syncUi = function()", "\nend\n\n-- Egg drawer")
	check(string.find(sync, "lobbyTip", 1, true) == nil, "H7 syncUi/CTA/nav logic does not read the tip")
	local combat = between(lobby, "local function inCombat(): boolean", "\nend\n\nlocal function closeAllPanels")
	check(string.find(combat, "lobbyTip", 1, true) == nil, "H7 combat gating does not read the tip")
	local obs = between(lobby, "local function observeLobbyTips", "\nend\n")
	check(string.find(obs, "inCombat = inCombat()", 1, true) ~= nil, "H7 observeLobbyTips uses the real inCombat upvalue")
	local obsAt = string.find(lobby, "local function observeLobbyTips", 1, true) :: number
	local combatAt = string.find(lobby, "local function inCombat(): boolean", 1, true) :: number
	check(obsAt > combatAt, "H7 observeLobbyTips defined after inCombat (no forward-reference global)")
	-- production StatePush: tips follow views; the push never blocks (no yield on tip)
	local spHeader = 'remotes:WaitForChild("StatePush").OnClientEvent:Connect(function(payload)\n'
	local sp = string.sub(
		between(lobby, spHeader, '\nend)\n\nremotes:WaitForChild("RequestState"):FireServer()'),
		#spHeader + 1
	)
	check(string.find(sp, 'type(observeLobbyTips) == "function"', 1, true) ~= nil, "H7 StatePush nil-guards observeLobbyTips")
	check(string.find(sp, "HatchVfx.tryBegin()", 1, true) == nil, "H7 tryBegin stays in the press handler, not StatePush")
	check(string.find(lobby, "HatchVfx.tryBegin()", 1, true) ~= nil, "H7 literal HatchVfx.tryBegin() kept")

	-- Run the real StatePush text with a live tip session, in lobby and in combat.
	local session = CollectionFeedback.newSession()
	local bundle = makeBundle()
	local profile = Factory.new(constants)
	profile.coins = 1000000
	addPet(profile, rangedIds[1], 1)
	local inMatch = false
	local shown: any = nil
	local renders = 0
	local fixture = table.concat({
		"local env = ...",
		"local state, stateRev = nil, nil",
		"local StateDiff, remotes, HatchVfx = env.StateDiff, env.remotes, env.HatchVfx",
		"local lastHatchSeq, hatchReceiptsAdopted, busyToken, clientHint = 0, false, 0, nil",
		"local function render() env.render() end",
		"local function showHatchToast() end",
		"local observeLobbyTips = env.observeLobbyTips",
		"return { push = function(payload)\n" .. sp .. "\nend, get = function() return state end }",
	}, "\n")
	local env = {
		StateDiff = StateDiff,
		render = function()
			renders += 1
		end,
		remotes = {
			WaitForChild = function()
				return { FireServer = function() end }
			end,
		},
		HatchVfx = {
			claimResult = function()
				return "present"
			end,
			openLid = function() end,
			reveal = function() end,
			finishCycle = function() end,
			noteBlocked = function() end,
			resolveFail = function() end,
			endBusy = function() end,
			isFailLine = function()
				return false
			end,
			newHatchLine = function()
				return nil
			end,
			newFailLine = function()
				return nil
			end,
		},
		observeLobbyTips = function(prevView: any, nextView: any, consumed: any)
			shown = CollectionFeedback.observe(session, prevView, nextView, { hatchSuccessConsumed = consumed, inCombat = inMatch })
		end,
	}
	local h = luau.load(fixture, { debugName = "ux02-statepush" })(env)
	local function full(rev: number): any
		local v = view(profile, bundle)
		return { full = true, rev = rev, view = v }
	end
	h.push(full(1))
	check(shown ~= nil and shown.kind == "upgrade", "H7 StatePush -> upgrade tip in lobby")
	check(renders >= 1, "H7 render still called (tip does not replace the main path)")
	inMatch = true
	h.push(full(2))
	eq(shown, nil, "H7 tip withdrawn on combat view")
	-- without observeLobbyTips (older fixtures) StatePush must still work
	env.observeLobbyTips = nil :: any
	local h2 = luau.load(fixture, { debugName = "ux02-statepush-noobs" })(env)
	h2.push(full(1))
	check(h2.get() ~= nil, "H7 StatePush works when observeLobbyTips is absent")
end

do
	case("H8", "eligibility follows the live quote / rule / flag / canField")
	-- upgrade: change the real price function
	local profile = Factory.new(constants)
	profile.coins = 100
	addPet(profile, rangedIds[1], 1)
	local cheap = makeBundle({
		constants = setmetatable({
			upgradeCost = function()
				return 40
			end,
		}, { __index = constants }),
	})
	local dear = makeBundle({
		constants = setmetatable({
			upgradeCost = function()
				return 4000
			end,
		}, { __index = constants }),
	})
	local cv = view(profile, cheap)
	eq(cv.pets[1].nextLevelCost, 40, "H8 view quote == production upgradeCost")
	eq(#CollectionFeedback.upgradeOpportunities(cv), 1, "H8 cheap quote -> opportunity")
	local dv = view(profile, dear)
	eq(dv.pets[1].nextLevelCost, 4000, "H8 dear quote tracked")
	eq(#CollectionFeedback.upgradeOpportunities(dv), 0, "H8 dear quote -> none")
	-- a max-level pet has no quote and no hard-coded filter is needed
	local top = Factory.new(constants)
	top.coins = 1e9
	addPet(top, rangedIds[1], constants.MAX_LEVEL)
	eq(#CollectionFeedback.upgradeOpportunities(view(top, makeBundle())), 0, "H8 max-level pet: no quote -> none")

	-- combine: rule row flips (ANY_LEVEL -> ALL_MAX) and flag off
	local p, _ = lobbyProfile(makeBundle(), 0)
	eq(#view(p, makeBundle()).combineReady, 1, "H8 current rule: level-1 group is ready")
	local strictRules = {
		list = {},
		byId = {},
	}
	for _, rule in cfg("PetCombine").list do
		local copy = table.clone(rule)
		copy.require_max_level = true
		table.insert(strictRules.list, copy)
	end
	local strict = makeBundle({ combine = strictRules })
	eq(#view(p, strict).combineReady, 0, "H8 ALL_MAX rule -> same group not ready")
	local atMax = Factory.new(constants)
	for _ = 1, 4 do
		addPet(atMax, rangedIds[1], constants.MAX_LEVEL, "Normal", "fire")
	end
	eq(#view(atMax, strict).combineReady, 1, "H8 ALL_MAX rule -> max-level group ready")
	local off = table.clone(flags)
	off.MVP_COMBINE_GOLD = false
	eq(#view(p, makeBundle({ flags = off })).combineReady, 0, "H8 flag off -> not ready")
	-- the ready list agrees with the server-side evaluator
	local ready = view(p, makeBundle()).combineReady[1]
	local picked, why = CombineRules.collectPets(p, ready.ids)
	check(picked ~= nil, "H8 collectPets " .. tostring(why))
	local judged = CombineRules.evaluate(picked :: any, {
		flags = flags,
		rules = cfg("PetCombine"),
		qualities = cfg("Qualities"),
		pets = pets,
		constants = constants,
	})
	eq(judged.ok, true, "H8 server evaluate agrees with the tip")

	-- fieldable == SquadPlan.canField (same function, same answer)
	local fp = Factory.new(constants)
	for i = 1, constants.SQUAD_SIZE + 1 do
		addPet(fp, rangedIds[(i % #rangedIds) + 1], 20 - i)
	end
	local fv = view(fp, makeBundle())
	for _, pet in fp.pets do
		local can = SquadPlan.canField(fp, makeBundle(), pet.instance_id)
		local expect = can and fv.squad[pet.instance_id] ~= true
		eq(fv.fieldable[pet.instance_id] == true, expect, "H8 fieldable mirrors canField for " .. pet.instance_id)
	end
	-- no change to auto-field order: resolve is untouched by building the view
	local before = SquadPlan.resolve(fp, makeBundle())
	view(fp, makeBundle())
	local afterPlan = SquadPlan.resolve(fp, makeBundle())
	for i, inst in before.squad do
		eq(afterPlan.squad[i].instance_id, inst.instance_id, "H8 auto-field order unchanged")
	end
end

print(string.format("ux_feedback_01 ok (%d checks)", passed))
