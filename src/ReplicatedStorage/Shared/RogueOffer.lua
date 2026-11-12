--!strict
-- E-UX-FEEDBACK-01 / UX-01: authoritative three-choice offer clock + identity.
-- Duration stays 12 seconds. Default card stays cards[1]. This module does
-- not change pick rules; it only names the metadata the client may display
-- and the checks that reject a late pick against a later offer.
--
-- Clock: the server wait is os.clock() monotonic elapsed against DURATION_SECONDS.
-- That wait is the settlement clock. It is not a value the client can read.
-- The number shown to the player uses Workspace:GetServerTimeNow on both
-- sides. Roblox documents that method as the client's approximation of the
-- server's Unix time, and documents os.time as the device's local clock.
-- Sharing a UTC epoch does not make two os.time readings the same clock.
-- DateTime.now follows the device clock as well, so it is not a substitute.
-- The client must not start a fresh 12s timer when the packet arrives.
-- If GetServerTimeNow is missing, throws (not connected, or no DataModel),
-- or returns a non-finite number, deadline stays nil and the UI says the
-- countdown is unknown. It does not invent a second count from os.time.
-- NaN and infinities are rejected as a defensive boundary. This file does
-- not claim the live engine actually returns those values.
--
-- If deadline or the platform reading is missing, remaining() returns nil.
-- Default-card copy may still be shown when the name is present.

local RogueOffer = {}

RogueOffer.DURATION_SECONDS = 12
RogueOffer.TIME_SOURCE = "Workspace:GetServerTimeNow"

-- A trusted reading is a finite number. NaN fails value == value. Infinities
-- are not inside (-inf, inf). Anything else is "no reading", not zero.
local function finiteUnix(value: any): number?
	if type(value) ~= "number" or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

-- Server and client both call this. A number is a finite GetServerTimeNow reading.
-- nil means that clock is not available; callers must not replace it with os.time.
-- `_platformReader` is only a test stand-in for that same method. It is not
-- consulted as a device clock, and a failure does not fall through to os.time.
function RogueOffer.platformUnix(): number?
	local reader = RogueOffer._platformReader
	if type(reader) ~= "function" then
		reader = function()
			return game:GetService("Workspace"):GetServerTimeNow()
		end
	end
	local ok, value = pcall(reader)
	if not ok then
		return nil
	end
	return finiteUnix(value)
end

function RogueOffer.buildPublic(cards: { any }, offerId: number, nowUnix: number?, matchId: number?, duration: number?): any
	local seconds = if type(duration) == "number" then duration else RogueOffer.DURATION_SECONDS
	local view = {}
	for _, card in cards do
		table.insert(view, {
			id = card.id,
			displayName = card.display_name or card.displayName,
			detail = card.detail,
		})
	end
	local first = cards[1]
	local now = finiteUnix(nowUnix)
	local synced = now ~= nil
	return {
		cards = view,
		offerId = offerId,
		matchId = matchId,
		deadline = if synced then (now :: number) + seconds else nil,
		duration = seconds,
		serverNow = if synced then now else nil,
		timeSource = if synced then RogueOffer.TIME_SOURCE else "unavailable",
		defaultCardId = if first then first.id else nil,
		defaultCardName = if first then (first.display_name or first.displayName) else nil,
	}
end

function RogueOffer.timedOut(startedClock: number, nowClock: number, duration: number?): boolean
	local seconds = if type(duration) == "number" then duration else RogueOffer.DURATION_SECONDS
	return (nowClock - startedClock) >= seconds
end

function RogueOffer.remaining(nowUnix: number?, offer: any): number?
	local now = finiteUnix(nowUnix)
	local deadline = if type(offer) == "table" then finiteUnix(offer.deadline) else nil
	if now == nil or deadline == nil then
		return nil
	end
	return math.max(0, deadline - now)
end

function RogueOffer.caption(offer: any, remaining: number?): string?
	if type(offer) ~= "table" then
		return nil
	end
	local name = offer.defaultCardName
	if type(name) ~= "string" or name == "" then
		name = nil
	end
	if remaining == nil then
		if name ~= nil then
			return "倒计时未知 · 超时将采用本轮第一张：" .. name
		end
		return "倒计时未知"
	end
	local shown = math.floor(remaining + 0.5)
	if name ~= nil then
		return string.format("剩余 %d 秒 · 超时将采用本轮第一张：%s", shown, name)
	end
	return string.format("剩余 %d 秒", shown)
end

function RogueOffer.pickBelongs(offer: any, offerId: any): boolean
	if type(offer) ~= "table" or type(offer.offerId) ~= "number" then
		return false
	end
	return offerId == offer.offerId
end

export type ClientSlot = {
	lastMatchId: number?,
	lastOfferId: number?,
	showingId: number?,
	visible: boolean,
	remaining: number?,
	caption: string?,
	clockBound: boolean,
}

function RogueOffer.emptySlot(): ClientSlot
	return {
		lastMatchId = nil,
		lastOfferId = nil,
		showingId = nil,
		visible = false,
		remaining = nil,
		caption = nil,
		clockBound = false,
	}
end

local function staleAgainst(slot: ClientSlot, offer: any): boolean
	local matchId = if type(offer) == "table" then offer.matchId else nil
	local offerId = if type(offer) == "table" then offer.offerId else nil
	if type(matchId) == "number" and type(slot.lastMatchId) == "number" and matchId < slot.lastMatchId then
		return true
	end
	if
		type(matchId) == "number"
		and type(slot.lastMatchId) == "number"
		and matchId == slot.lastMatchId
		and type(offerId) == "number"
		and type(slot.lastOfferId) == "number"
		and offerId < slot.lastOfferId
	then
		return true
	end
	-- No matchId: still reject a lower offerId after we have seen a higher one.
	if
		matchId == nil
		and type(offerId) == "number"
		and type(slot.lastOfferId) == "number"
		and offerId < slot.lastOfferId
	then
		return true
	end
	return false
end

-- Reduce client offer UI against the current match view.
-- A new offerId resets remaining from that offer's deadline (no leftover).
-- A stale (older matchId / older offerId) packet is ignored: the previous
-- visible slot is kept, or stays hidden after cancel / return-to-lobby.
-- lastMatchId / lastOfferId are retained after the modal hides so a late
-- previous-offer push cannot revive the old remaining time. A later match
-- with a higher matchId may start again at offerId 1.
function RogueOffer.reduce(slot: ClientSlot, match: any, nowUnix: number?): ClientSlot
	local nextSlot: ClientSlot = {
		lastMatchId = slot.lastMatchId,
		lastOfferId = slot.lastOfferId,
		showingId = nil,
		visible = false,
		remaining = nil,
		caption = nil,
		clockBound = false,
	}
	local inRogue = type(match) == "table"
		and match.active == true
		and match.status == "rogue"
		and type(match.rogueOffer) == "table"
		and type(match.rogueOffer.cards) == "table"
	if not inRogue then
		return nextSlot
	end
	local offer = match.rogueOffer
	if staleAgainst(slot, offer) then
		if slot.visible == true then
			nextSlot.showingId = slot.showingId
			nextSlot.visible = true
			nextSlot.remaining = slot.remaining
			nextSlot.caption = slot.caption
			nextSlot.clockBound = slot.clockBound
		end
		return nextSlot
	end
	if type(offer.matchId) == "number" then
		nextSlot.lastMatchId = offer.matchId
	end
	if type(offer.offerId) == "number" then
		nextSlot.lastOfferId = offer.offerId
		nextSlot.showingId = offer.offerId
	end
	nextSlot.visible = true
	nextSlot.remaining = RogueOffer.remaining(nowUnix, offer)
	nextSlot.clockBound = nextSlot.remaining ~= nil
	nextSlot.caption = RogueOffer.caption(offer, nextSlot.remaining)
	return nextSlot
end

return RogueOffer
