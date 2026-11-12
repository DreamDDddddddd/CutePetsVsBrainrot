--!strict
-- E-UX-FEEDBACK-01 / UX-01: authoritative three-choice offer clock + identity.
-- Duration stays 12 seconds. Default card stays cards[1]. This module does
-- not change pick rules; it only names the metadata the client may display
-- and the checks that reject a late pick against a later offer.
--
-- Clock: the server wait is os.clock() monotonic elapsed against DURATION_SECONDS.
-- The public deadline is os.time() + DURATION_SECONDS taken at the same instant
-- the offer is published. The client shows max(0, deadline - os.time()).
-- It must not start a local 12s timer from packet arrival (that would be a
-- fake countdown if the push is late). Residual client/server os.time skew
-- is a platform limit, not a substitute clock.
--
-- If deadline or offer identity is missing, remaining() returns nil and the
-- UI must not invent a countdown. Default-card copy may still be shown when
-- the name is present.

local RogueOffer = {}

RogueOffer.DURATION_SECONDS = 12

function RogueOffer.buildPublic(cards: { any }, offerId: number, nowUnix: number, matchId: number?, duration: number?): any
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
	return {
		cards = view,
		offerId = offerId,
		matchId = matchId,
		deadline = nowUnix + seconds,
		duration = seconds,
		serverNow = nowUnix,
		defaultCardId = if first then first.id else nil,
		defaultCardName = if first then (first.display_name or first.displayName) else nil,
	}
end

function RogueOffer.timedOut(startedClock: number, nowClock: number, duration: number?): boolean
	local seconds = if type(duration) == "number" then duration else RogueOffer.DURATION_SECONDS
	return (nowClock - startedClock) >= seconds
end

function RogueOffer.remaining(nowUnix: number, offer: any): number?
	if type(offer) ~= "table" or type(offer.deadline) ~= "number" or type(nowUnix) ~= "number" then
		return nil
	end
	return math.max(0, offer.deadline - nowUnix)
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
			return "超时将采用本轮第一张：" .. name
		end
		return nil
	end
	if name ~= nil then
		return string.format("剩余 %d 秒 · 超时将采用本轮第一张：%s", remaining, name)
	end
	return string.format("剩余 %d 秒", remaining)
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
function RogueOffer.reduce(slot: ClientSlot, match: any, nowUnix: number): ClientSlot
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
