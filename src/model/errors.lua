-- What the player reads when the server, or the way to it, says no: one sentence per error code.
local Errors = {}

local NOT_ANSWERING = "Noticeboard is not answering properly. Try again later."

local TEXT = {
    network = "Could not reach Noticeboard. Check your connection.",
    delete_dropped = "Delete everything was not sent. Press it again in Settings.",
    bad_answer = NOT_ANSWERING,
    bad_request = NOT_ANSWERING,
    too_large = NOT_ANSWERING,
    not_the_plugin = NOT_ANSWERING,
    busy = "Still working on your last action.",
    consent = "Accept what Noticeboard reads and sends first.",
    no_key = "Could not sign in to Noticeboard. Try again.",
    banned = "This account or connection is blocked from Noticeboard.",
    not_yours = "That is not yours to change.",
    not_found = "That notice is no longer on the board.",
    in_a_group = "You are already in a group.",
    already_applied = "You have already applied to this group.",
    too_many_applications = "You have 3 applications waiting. Withdraw one first.",
    notice_full = "That group is full.",
    too_many_applicants = "That group has too many applicants waiting. Try again later.",
    no_seat = "No open seat fits that role.",
    not_waiting = "That application is no longer waiting.",
    applied_before = "You cannot apply to this group again.",
    seat_taken = "Someone is sitting in a seat you removed.",
    ended = "That group has already been completed.",
    slow_down = "Too many requests. Wait a moment and try again.",
    too_many_notices = "You have posted 6 notices in the last hour. Try again later.",
    address_limit = "Too many notices or applications from your connection right now.",
    full = "Noticeboard is full right now. Try again later.",
}

-- An `invalid` answer names the field the server would not take.
local INVALID = {
    world = "Pick a world from the list.",
    name = "Noticeboard cannot use your display name.",
}

function Errors.Text(code, field)
    if code == "invalid" then return INVALID[field] or "The server did not accept that." end
    return TEXT[code] or "The server refused that."
end

return Errors
