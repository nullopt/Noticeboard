local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Wire = require("net/wire")
local News = require("model/news")
local T = {}
-- A snapshot as Session holds it.
local function state(parts)
    parts = parts or {}
    local applicants = {}
    for i, a in ipairs(parts.applicants or {}) do applicants[i] = Wire.Applicant(a, "amascut") end
    return { boot = parts.boot or "b", party = parts.party and Wire.Party(parts.party, "p_me") or nil, applicants = applicants, ended = parts.ended }
end
local function kinds(list) local out = {}; for i, n in ipairs(list) do out[i] = n.kind end; return table.concat(out, ",") end
local ENDED = { noticeId = "n1", boss = "amascut", reason = "host_gone", at = 5 }
function T.the_first_state_alerts_only_an_end()
    local full = state({ party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "hop", 84) } }) })
    assert(#News.Between(nil, full) == 0 and kinds(News.Between(nil, state({ ended = ENDED }))) == "ended")
end
function T.an_end_is_told_once()
    local e = state({ ended = ENDED }); assert(#News.Between(e, e) == 0)
    local hosting = state({ party = Fixtures.party("n1", "host", { seat = 1 }) })
    assert(kinds(News.Between(hosting, state({ ended = { noticeId = "n1", boss = "amascut", reason = "expired", at = 6 } }))) == "ended")
end
function T.a_restart_that_loses_the_group_says_so()
    local a = state({ party = Fixtures.party("n1", "member", { seat = 4 }) })
    local news = News.Between(a, state({ boot = "c" })); assert(kinds(news) == "ended" and news[1].data.reason == "restart" and news[1].data.boss == "amascut")
    assert(#News.Between(a, state()) == 0)   -- the same boot: I left, or took my notice down
end
function T.being_seated_alerts_accepted()
    local news = News.Between(state(), state({ party = Fixtures.party("n1", "member", { seat = 4 }) }))
    assert(kinds(news) == "accepted" and news[1].data.role == "DPS" and news[1].data.notice.host == "Harrow")
end
function T.a_group_after_another_alerts_again()
    local first = state({ party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(7, "Harrow", "fc") } }) })
    local second = state({ party = Fixtures.party("n2", "member", { seat = 1, messages = { Fixtures.message(1, "Pellam", "fc") } }) })
    local news = News.Between(first, second); assert(kinds(news) == "accepted" and news[1].data.notice.host == "Pellam")   -- no "left", no "message"
end
function T.new_applicants_make_one_alert()
    local party = Fixtures.party("n1", "host", { seat = 1 })
    local one = Fixtures.applicant("a_1", "Mossgiant", "DPS"); local two = Fixtures.applicant("a_2", "Quillon", "DPS")
    local news = News.Between(state({ party = party }), state({ party = party, applicants = { one, two } }))
    assert(kinds(news) == "applicant" and news[1].data.name == "Mossgiant" and news[1].data.more == 1 and type(news[1].data.line) == "string")
    assert(#News.Between(state({ party = party, applicants = { one, two } }), state({ party = party, applicants = { one, two } })) == 0)
end
function T.a_message_from_someone_else_alerts_and_my_own_does_not()
    local a = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "fc") } })
    local b = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "fc"), Fixtures.message(2, "Harrow", "hop", 84) } })
    local news = News.Between(state({ party = a }), state({ party = b })); assert(kinds(news) == "message" and news[1].data.from == "Harrow" and news[1].data.text == "Hop to world 84")
    local mine = Fixtures.message(2, "You", "ready"); mine.from.id = "p_me"
    local c = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "fc"), mine } })
    assert(#News.Between(state({ party = a }), state({ party = c })) == 0)
end
function T.a_member_leaving_alerts()
    local a = Fixtures.party("n1", "member", { seat = 4 }); local b = Fixtures.party("n1", "member", { seat = 4 }); b.seats[2].member = nil
    local news = News.Between(state({ party = a }), state({ party = b })); assert(kinds(news) == "left" and news[1].data.name == "Tindra" and news[1].data.role == "DPS")
end
function T.everyone_ready_alerts_the_host_once()
    local a = Fixtures.party("n1", "host", { seat = 1 }); local b = Fixtures.party("n1", "host", { seat = 1, allReady = true })
    assert(kinds(News.Between(state({ party = a }), state({ party = b }))) == "allReady" and #News.Between(state({ party = b }), state({ party = b })) == 0)
    local m = Fixtures.party("n1", "member", { seat = 4 }); local n = Fixtures.party("n1", "member", { seat = 4, allReady = true })
    assert(#News.Between(state({ party = m }), state({ party = n })) == 0)
end
function T.a_message_with_a_non_numeric_seq_is_skipped_without_an_error()
    local before = state({ party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "fc") } }) })
    local after = state({ party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "fc") } }) })
    local messages = after.party.messages
    messages[#messages + 1] = { seq = "two", from = "Harrow", text = "hop", fromId = "p_other" }
    assert(#News.Between(before, after) == 0)
end
return T
