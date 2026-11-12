--!strict
-- UX-TIME-01: the offer countdown uses Workspace:GetServerTimeNow, not device os.time.
-- Settlement stays on the server os.clock for 12 seconds and cards[1].
-- Run: lune run tests/ux_time_01.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local RogueOffer = require("../src/ReplicatedStorage/Shared/RogueOffer")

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

local function between(src: string, a: string, b: string): string
	local i = string.find(src, a, 1, true)
	check(i ~= nil, "missing start anchor: " .. a)
	local j = string.find(src, b, (i :: number) + #a, true)
	check(j ~= nil, "missing end anchor: " .. b)
	return string.sub(src, i :: number, (j :: number) - 1)
end

local clockMod = fs.readFile("src/ReplicatedStorage/Shared/RogueOffer.lua")
local platformSrc = between(clockMod, "function RogueOffer.platformUnix()", "function RogueOffer.buildPublic")
check(string.find(platformSrc, "GetServerTimeNow()", 1, true) ~= nil, "platformUnix calls GetServerTimeNow")
check(string.find(platformSrc, "os.time()", 1, true) == nil, "platformUnix does not read device os.time")

local wr = fs.readFile("src/Server/WaveRunner.lua")
local offerSrc = between(wr, "local function offerRogue(", "\nend\n\nlocal function killEnemy") .. "\nend"
check(string.find(offerSrc, "RogueOffer.platformUnix()", 1, true) ~= nil, "offer publishes from platformUnix")
check(string.find(offerSrc, "os.time()", 1, true) == nil, "offer does not read os.time")
check(string.find(offerSrc, "RogueOffer.timedOut", 1, true) ~= nil, "settlement still uses timedOut")
check(string.find(offerSrc, "or cards[1]", 1, true) ~= nil, "default stays cards[1]")
check(string.find(offerSrc, "DURATION_SECONDS", 1, true) ~= nil, "duration stays the shared 12s")

local lobby = fs.readFile("src/Client/Lobby.client.lua")
local clockSrc = between(lobby, "local function applyRogueClock()", "local function startRogueClock")
check(string.find(clockSrc, "RogueOffer.platformUnix()", 1, true) ~= nil, "Lobby clock calls platformUnix")
check(string.find(clockSrc, "os.time()", 1, true) == nil, "Lobby clock does not call os.time")
check(string.find(clockSrc, "DURATION_SECONDS", 1, true) == nil, "Lobby does not restart a local 12s")

local serverChunk = table.concat({
	"local RogueOffer, applyCard, sessions, os, task = ...",
	offerSrc,
	"return offerRogue",
}, "\n")
local clientChunk = "local state, rogueSlot, modal, modalClock, RogueOffer = ...\n" .. clockSrc .. "\nreturn applyRogueClock\n"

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

type Env = {
	offer: (session: any, cards: { any }) -> (),
	submit: (card: string, offerId: any) -> boolean,
	show: () -> (any, string),
	setPlatform: (n: number) -> (),
	setDevice: (n: number) -> (),
	setConnected: (ok: boolean) -> (),
	platform: () -> number,
	device: () -> number,
	clock: () -> number,
	applied: { string },
	hook: (at: number, fn: () -> ()) -> (),
}

local function env(): Env
	local clock, platform, device = 0.0, 1000.0, 1000.0
	local connected = true
	local applied: { string } = {}
	local hooks: { { at: number, fn: () -> () } } = {}
	local sessions: any = {}
	local player = { UserId = 1 }
	RogueOffer._platformReader = function()
		if not connected then
			error("GetServerTimeNow requires a connected client")
		end
		return platform
	end
	local fakeOs = {
		clock = function()
			return clock
		end,
		time = function()
			return device
		end,
	}
	local fakeTask = {
		wait = function(dt: number)
			clock += dt
			platform += dt
			device += dt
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
	local offerRogue = luau.load(serverChunk, { debugName = "ux-time-server" })(RogueOffer, function(_session: any, card: any)
		table.insert(applied, card.id)
	end, sessions, fakeOs, fakeTask)
	local state: any = { match = nil }
	local modal = { Visible = false }
	local modalClock = { Text = "" }
	local applyRogueClock = luau.load(clientChunk, { debugName = "ux-time-client" })(
		state,
		RogueOffer.emptySlot(),
		modal,
		modalClock,
		RogueOffer
	)
	local api: any = {
		applied = applied,
		clock = function()
			return clock
		end,
		platform = function()
			return platform
		end,
		device = function()
			return device
		end,
		setPlatform = function(n: number)
			platform = n
		end,
		setDevice = function(n: number)
			device = n
		end,
		setConnected = function(ok: boolean)
			connected = ok
		end,
		hook = function(at: number, fn: () -> ())
			table.insert(hooks, { at = at, fn = fn })
		end,
		show = function()
			state.match = sessions[player] and sessions[player].public or state.match
			local current = applyRogueClock()
			return current, modalClock.Text
		end,
		offer = function(session: any, cards: { any })
			sessions[player] = session
			state.match = session.public
			offerRogue(player, session, {
				pickRogue = function()
					return cards
				end,
				bundle = { rogue = {}, flags = {} },
				rng = function()
					return 0.5
				end,
				push = function()
					state.match = session.public
				end,
				log = function() end,
			})
		end,
		submit = function(card: string, offerId: any)
			local session = sessions[player]
			if session == nil or session.waiting ~= true or type(card) ~= "string" then
				return false
			end
			if not RogueOffer.pickBelongs(session.public and session.public.rogueOffer, offerId) then
				return false
			end
			session.chosenCard = card
			session.waiting = false
			return true
		end,
	}
	return api :: Env
end

local function fresh(matchSeq: number): any
	return { public = { active = true, status = "fighting", matchSeq = matchSeq }, matchSeq = matchSeq, mods = {}, cancelled = false }
end

do
	local e = env()
	local session = fresh(7)
	local seen: any = nil
	local fastRemain, slowRemain, onTime
	e.hook(3, function()
		check(e.clock() >= 3 and e.clock() < 3.2, "callback runs about 3s after publish")
		e.setPlatform(1003)
		seen = session.public.rogueOffer
		local slot, text = e.show()
		onTime = { remaining = slot.remaining, text = text, platform = e.platform(), device = e.device() }
		e.setDevice(1033)
		local fast = e.show()
		fastRemain = fast.remaining
		e.setDevice(973)
		local slow = e.show()
		slowRemain = slow.remaining
		e.setDevice(e.platform())
	end)
	e.offer(session, deck)
	eq(seen.serverNow, 1000, "published at platform unix 1000")
	eq(seen.deadline, 1012, "deadline is platform now + 12")
	eq(seen.timeSource, "Workspace:GetServerTimeNow", "numeric deadline is labeled with the platform source")
	eq(seen.defaultCardId, "c1", "default card is cards[1]")
	eq(onTime.platform, 1003, "three seconds of server time elapsed before delivery")
	eq(onTime.remaining, 9, "shared clock shows 9s left, not a restarted 12s")
	check(string.find(onTime.text, "剩余 9 秒", 1, true) ~= nil, "caption shows 9")
	eq(fastRemain, 9, "device clock 30s fast still shows 9, not 0")
	eq(slowRemain, 9, "device clock 30s slow still shows 9, not 39")
	eq(e.applied[1], "c1", "no pick: settlement still uses cards[1]")
	check(e.clock() >= 12 and e.clock() < 12.5, "settlement still waits the server 12s")
end

do
	local e = env()
	e.setConnected(false)
	local session = fresh(7)
	local seen: any = nil
	e.hook(0.05, function()
		seen = session.public.rogueOffer
		e.setDevice(1000)
		local slot, text = e.show()
		eq(slot.remaining, nil, "unavailable clock does not invent a remaining time")
		eq(slot.clockBound, false, "unavailable clock is not bound")
		check(string.find(text, "倒计时未知", 1, true) ~= nil, "unavailable clock says unknown")
		check(string.find(text, "剩余", 1, true) == nil, "unavailable clock has no numeric countdown")
		check(string.find(text, "首牌甲", 1, true) ~= nil, "default card name still shown")
		e.setDevice(5000)
		local again, againText = e.show()
		eq(again.remaining, nil, "a wild device os.time still does not create a countdown")
		check(string.find(againText, "剩余", 1, true) == nil, "skewed device clock still has no numeric countdown")
	end)
	e.offer(session, deck)
	eq(seen.deadline, nil, "server does not publish a device deadline when GetServerTimeNow throws")
	eq(seen.timeSource, "unavailable", "source is unavailable")
	eq(seen.serverNow, nil, "serverNow is not a device timestamp")
	eq(e.applied[1], "c1", "unavailable display clock still settles to cards[1]")
	check(e.clock() >= 12, "unavailable display clock does not change the 12s wait")
end

do
	local e = env()
	local session = fresh(7)
	e.hook(1, function()
		local offer = session.public.rogueOffer
		check(e.submit("c2", offer.offerId) == true, "early pick accepted")
		session.public.rogueOffer = nil
		session.public.status = "fighting"
		local slot, text = e.show()
		eq(slot.visible, false, "pick clears the modal")
		eq(text, "", "pick clears the caption")
	end)
	e.offer(session, deck)
	eq(e.applied[1], "c2", "early pick applies the chosen card, not cards[1]")
	check(e.clock() < 12, "early pick does not wait out the 12s")
end

do
	local e = env()
	local session = fresh(8)
	local first: any = nil
	e.hook(0.05, function()
		first = session.public.rogueOffer
	end)
	e.offer(session, deck)
	local afterFirst = e.platform()
	e.setPlatform(afterFirst)
	local second: any = nil
	e.hook(e.clock() + 0.05, function()
		second = session.public.rogueOffer
	end)
	e.offer(session, deck2)
	check(second.offerId > first.offerId, "consecutive offer id increases")
	eq(second.deadline, second.serverNow + 12, "new deadline is its own platform now + 12")
	check(second.deadline ~= first.deadline, "new deadline is not the previous one")
	eq(second.defaultCardName, "新首牌", "new cards[1] name")
	local slot = RogueOffer.reduce(RogueOffer.emptySlot(), { active = true, status = "rogue", rogueOffer = second }, second.serverNow)
	check(math.abs(slot.remaining - 12) < 0.01, "new offer remaining is its own 12s, not the previous leftover")
	check(string.find(slot.caption, "剩余 12 秒", 1, true) ~= nil, "new offer shows its own full window")
	check(string.find(slot.caption, "新首牌", 1, true) ~= nil, "caption names the new first card")
	check(string.find(slot.caption, "首牌甲", 1, true) == nil, "caption drops the old first card")
end

do
	local e = env()
	local session = fresh(9)
	session.rogueOfferSeq = 1
	e.hook(0.05, function()
		local current = session.public.rogueOffer
		e.setPlatform(current.serverNow)
		local _, text = e.show()
		check(string.find(text, "剩余 12 秒", 1, true) ~= nil, "current offer shows 12 from its deadline")
		session.public.rogueOffer = {
			cards = current.cards,
			offerId = current.offerId - 1,
			matchId = current.matchId,
			deadline = current.serverNow + 12,
			serverNow = current.serverNow - 30,
			defaultCardName = "旧首牌",
			timeSource = current.timeSource,
		}
		local stale, staleText = e.show()
		eq(stale.showingId, current.offerId, "late lower offer does not replace the current id")
		check(string.find(staleText, "旧首牌", 1, true) == nil, "late offer does not rewrite the caption")
		session.public.status = "fighting"
		session.public.rogueOffer = nil
		local closed, closedText = e.show()
		eq(closed.visible, false, "return to lobby hides the modal")
		eq(closedText, "", "return to lobby clears the caption")
		session.public.status = "rogue"
		session.public.rogueOffer = {
			cards = current.cards,
			offerId = 1,
			matchId = current.matchId,
			deadline = 99999,
			serverNow = 99987,
			defaultCardName = "旧首牌",
		}
		local late, lateText = e.show()
		eq(late.visible, false, "late offer after leaving stays hidden")
		eq(lateText, "", "late offer after leaving does not restore a countdown")
	end)
	e.offer(session, deck)
end

-- Real Workspace:GetServerTimeNow dispatch. _platformReader stays unset.
do
	RogueOffer._platformReader = nil
	local reading: any = 1000
	local install = luau.load("return function(dm)\n\tgame = dm\nend", { debugName = "install-datamodel" })()
	install({
		GetService = function(_self, name: string)
			if name ~= "Workspace" then
				error("unexpected service " .. tostring(name))
			end
			return {
				GetServerTimeNow = function()
					return reading
				end,
			}
		end,
	})
	check(type(RogueOffer._platformReader) ~= "function", "dispatch case does not install _platformReader")
	local offer = RogueOffer.buildPublic(deck, 1, 1000, 7, 12)
	eq(offer.deadline, 1012, "finite server now still publishes deadline 1012")
	local function show()
		return RogueOffer.reduce(RogueOffer.emptySlot(), {
			active = true,
			status = "rogue",
			rogueOffer = offer,
		}, RogueOffer.platformUnix())
	end
	reading = 1003
	local synced = show()
	eq(synced.remaining, 9, "real method at t3 shows 9")
	eq(synced.clockBound, true, "finite method reading is bound")
	local function unknown(label: string, value: any)
		reading = value
		local slot = show()
		eq(slot.remaining, nil, label .. " remaining is nil")
		eq(slot.clockBound, false, label .. " clock is not bound")
		check(string.find(slot.caption, "倒计时未知", 1, true) ~= nil, label .. " says unknown")
		check(string.find(slot.caption or "", "剩余", 1, true) == nil, label .. " has no numeric countdown")
		local built = RogueOffer.buildPublic(deck, 1, value, 7, 12)
		eq(built.deadline, nil, label .. " buildPublic does not publish a deadline")
		eq(built.serverNow, nil, label .. " buildPublic does not publish serverNow")
		eq(built.timeSource, "unavailable", label .. " buildPublic marks the source unavailable")
	end
	unknown("NaN", 0 / 0)
	unknown("+inf", math.huge)
	unknown("-inf", -math.huge)
	reading = 1006
	local recovered = show()
	eq(recovered.remaining, 6, "finite reading after non-finite shows 6, not a restarted 12")
	eq(recovered.clockBound, true, "recovered finite reading is bound")
	check(string.find(recovered.caption, "剩余 6 秒", 1, true) ~= nil, "recovered caption is 6 seconds")

	reading = 0 / 0
	local clock = 0.0
	local applied: { string } = {}
	local sessions: any = {}
	local player = { UserId = 4 }
	local published: any = nil
	local offerRogue = luau.load(serverChunk, { debugName = "nonfinite-server" })(RogueOffer, function(_session: any, card: any)
		table.insert(applied, card.id)
	end, sessions, {
		clock = function()
			return clock
		end,
		time = function()
			return 99999
		end,
	}, {
		wait = function(dt: number)
			clock += dt
			if published == nil then
				published = sessions[player].public.rogueOffer
			end
			return dt
		end,
	})
	local session = fresh(4)
	sessions[player] = session
	offerRogue(player, session, {
		pickRogue = function()
			return deck
		end,
		bundle = { rogue = {}, flags = {} },
		rng = function()
			return 0.5
		end,
		push = function() end,
		log = function() end,
	})
	eq(published.deadline, nil, "server offer with NaN does not publish a deadline")
	eq(published.serverNow, nil, "server offer with NaN does not publish device time")
	eq(applied[1], "c1", "NaN display clock still settles to cards[1]")
	check(clock >= 12 and clock < 12.5, "NaN display clock does not change the 12s os.clock wait")
end

print(string.format("ux_time_01 ok (%d checks)", passed))
