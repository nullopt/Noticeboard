local Errors = require("model/errors")
local T = {}
function T.known_codes()
    assert(Errors.Text("notice_full") == "That group is full." and Errors.Text("network") == "Could not reach Noticeboard. Check your connection.")
    assert(Errors.Text("invalid", "world") == "Pick a world from the list." and Errors.Text("invalid", "seats") == "The server did not accept that.")
end
function T.unknown_codes_still_read_well() assert(Errors.Text("something_new") == "The server refused that." and Errors.Text(nil) == "The server refused that.") end
function T.no_sentence_says_verified()
    for _, code in ipairs({ "network", "bad_answer", "busy", "consent", "no_key", "banned", "not_yours", "not_found", "in_a_group", "already_applied",
        "too_many_applications", "notice_full", "too_many_applicants", "no_seat", "not_waiting", "applied_before", "seat_taken", "ended",
        "slow_down", "too_many_notices", "address_limit", "full" }) do
        local text = Errors.Text(code); assert(text ~= "The server refused that." and not text:lower():find("verified", 1, true), code)
    end
end
return T
