--!strict
-- E-GACHA-SHOW-02 (GS2-01..04): per-player paid-random-items restriction, server side only.
-- Fail closed: anything that is not a clean boolean `false` from the platform counts as restricted.
-- Late answers (after timeout, or after a newer request) never change the current verdict.

local PaidRandomPolicy = {}

-- Engineer-chosen numbers (GS2-04 leaves them to the build). Written into the land notes.
PaidRandomPolicy.TIMEOUT_SEC = 8
PaidRandomPolicy.RETRY_SEC = 30

export type Entry = {
	status: string, -- "pending" | "restricted" | "open"
	reason: string,
	reqId: number,
	at: number,
	failed: boolean,
}

local Policy = {}
Policy.__index = Policy

local function defaultLog(line: string)
	print("[PaidRandomPolicy] " .. line)
end

local function defaultFetch(player: any, done: (boolean, any) -> ())
	local ok, info = pcall(function()
		return game:GetService("PolicyService"):GetPolicyInfoForPlayerAsync(player)
	end)
	done(ok, info)
end

-- opts: fetch(player, done), spawn(fn), delay(sec, fn), now(), log(line), onChange(player), timeoutSec, retrySec
function PaidRandomPolicy.new(opts: any?): any
	local o = opts or {}
	local self = {
		_fetch = o.fetch or defaultFetch,
		_spawn = o.spawn or function(fn: () -> ())
			task.spawn(fn)
		end,
		_delay = o.delay or function(sec: number, fn: () -> ())
			task.delay(sec, fn)
		end,
		_now = o.now or os.clock,
		_log = o.log or defaultLog,
		_onChange = o.onChange,
		_timeout = o.timeoutSec or PaidRandomPolicy.TIMEOUT_SEC,
		_retry = o.retrySec or PaidRandomPolicy.RETRY_SEC,
		_entries = {} :: { [number]: Entry },
		_seq = 0,
	}
	return setmetatable(self, Policy)
end

function Policy:_settle(player: any, key: number, entry: Entry, status: string, reason: string, failed: boolean)
	if self._entries[key] ~= entry or entry.status ~= "pending" then
		self._log(string.format("late_ignored user=%d req=%d got=%s/%s", key, entry.reqId, status, reason))
		return
	end
	entry.status = status
	entry.reason = reason
	entry.failed = failed
	entry.at = self._now()
	self._log(string.format("verdict user=%d req=%d %s (%s)", key, entry.reqId, status, reason))
	if self._onChange ~= nil then
		self._onChange(player)
	end
end

function Policy:request(player: any)
	local key = player.UserId
	self._seq += 1
	local entry: Entry = {
		status = "pending",
		reason = "pending",
		reqId = self._seq,
		at = self._now(),
		failed = false,
	}
	self._entries[key] = entry
	self._spawn(function()
		self._fetch(player, function(ok: boolean, info: any)
			if not ok then
				self:_settle(player, key, entry, "restricted", "fetch_error", true)
			elseif type(info) ~= "table" then
				self:_settle(player, key, entry, "restricted", "bad_result", true)
			elseif type(info.ArePaidRandomItemsRestricted) ~= "boolean" then
				self:_settle(player, key, entry, "restricted", "missing_field", true)
			elseif info.ArePaidRandomItemsRestricted then
				self:_settle(player, key, entry, "restricted", "policy_true", false)
			else
				self:_settle(player, key, entry, "open", "policy_false", false)
			end
		end)
	end)
	self._delay(self._timeout, function()
		self:_settle(player, key, entry, "restricted", "timeout", true)
	end)
end

-- Returns (restricted, reason). No answer yet / never asked / failed => restricted.
function Policy:isRestricted(player: any): (boolean, string)
	local key = player.UserId
	local entry = self._entries[key]
	if entry == nil then
		self._log(string.format("no_query user=%d -> restricted", key))
		self:request(player)
		return true, "no_query"
	end
	if entry.status == "open" then
		return false, entry.reason
	end
	if entry.status == "restricted" and entry.failed and self._now() - entry.at >= self._retry then
		self:request(player)
	end
	return true, entry.reason
end

function Policy:forget(player: any)
	self._entries[player.UserId] = nil
end

-- Server-side gate for any path that spends on a paid random reward.
-- Returns nil when allowed, otherwise the rejection reason.
function PaidRandomPolicy.gateReason(restricted: any): string?
	if restricted == false then
		return nil
	end
	return "paid_random_restricted"
end

return PaidRandomPolicy
