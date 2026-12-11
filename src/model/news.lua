-- What changed between two successive syncs. The server pushes nothing: the plugin tells the news by comparing the
-- state it had with the one that just arrived.
-- A state is { boot, party, applicants, ended } as Session holds it; party is Wire.Party's result for an open group,
-- else nil (a completed group stays in the server's answer for 15 minutes and is not compared with the next one).
local Check = require("model/check")

local News = {}

local function sameGroup(before, after)
    return before.party ~= nil and after.party ~= nil and before.party.notice.id == after.party.notice.id
end

local function mySeat(party)
    for _, m in ipairs(party.members) do
        if m.me then return m end
    end
    return nil
end

local function endedChanged(before, after)
    if not after.ended then return false end
    if not before or not before.ended then return true end
    return before.ended.noticeId ~= after.ended.noticeId or before.ended.at ~= after.ended.at
end

local function newApplicants(before, after)
    local known, fresh = {}, {}
    for _, a in ipairs(before.applicants) do known[a.id] = true end
    for _, a in ipairs(after.applicants) do
        if not known[a.id] then fresh[#fresh + 1] = a end
    end
    return fresh
end

local function maxSeq(party)
    local top = nil
    for _, m in ipairs(party.messages) do
        if type(m.seq) == "number" and (top == nil or m.seq > top) then top = m.seq end
    end
    return top
end

function News.Between(before, after)
    local news = {}
    local function add(kind, data) news[#news + 1] = { kind = kind, data = data } end

    if endedChanged(before, after) then
        add("ended", { boss = after.ended.boss, reason = after.ended.reason })
    end
    if not before then return news end

    if before.party and not after.party and not after.ended and after.boot ~= before.boot then
        add("ended", { boss = before.party.notice.boss, reason = "restart" })
    end

    local party = after.party
    if party and party.notice.role == "member" and not sameGroup(before, after) then
        local seat = mySeat(party)
        add("accepted", { notice = party.notice, role = seat and seat.role })
    end

    if party and party.notice.role == "host" then
        local fresh = newApplicants(before, after)
        if #fresh > 0 then
            local first = fresh[1]
            add("applicant", { name = first.values.name, role = first.role,
                line = (Check.HostLine(Check.All(party.notice, first.values))), more = #fresh - 1 })
        end
    end

    if sameGroup(before, after) then
        local mySeatNow = mySeat(party)
        local present = {}
        for _, m in ipairs(party.members) do
            if m.id then present[m.id] = true end
        end
        for _, m in ipairs(before.party.members) do
            if m.id and not present[m.id] and not m.me then add("left", { name = m.name, role = m.role }) end
        end

        local seen = maxSeq(before.party)
        local newest
        for _, m in ipairs(party.messages) do
            local fromMe = mySeatNow ~= nil and m.fromId == mySeatNow.id
            local numbered = type(m.seq) == "number"   -- a malformed message is skipped, not compared
            local unseen = numbered and (seen == nil or m.seq > seen)
            if unseen and not fromMe and (newest == nil or m.seq > newest.seq) then
                newest = m
            end
        end
        if newest then add("message", { from = newest.from, text = newest.text }) end

        if party.notice.role == "host" and not before.party.notice.allReady and party.notice.allReady then
            add("allReady", {})
        end
    end
    return news
end

return News
