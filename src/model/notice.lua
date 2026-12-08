-- Seats on a notice: how many are filled and which roles are still open.
local Notice = {}

function Notice.Filled(notice)
    local filled = 0
    for _, seat in ipairs(notice.seats) do
        if seat.member then filled = filled + 1 end
    end
    return filled
end

function Notice.SeatsText(notice)
    return Notice.Filled(notice) .. " / " .. #notice.seats
end

function Notice.OpenRoles(notice)
    local roles, seen = {}, {}
    for _, seat in ipairs(notice.seats) do
        if not seat.member and not seen[seat.role] then
            seen[seat.role] = true
            roles[#roles + 1] = seat.role
        end
    end
    return roles
end

function Notice.NeedsText(notice)
    local roles = Notice.OpenRoles(notice)
    if #roles == 0 then return "Full" end
    return table.concat(roles, ", ")
end

return Notice
