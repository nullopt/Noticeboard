-- Seats on a notice: how many are filled and which roles are still open, and a deep copy of a notice.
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

-- Open roles in seat order, counted when more than one seat is open: "Base tank, 2 DPS".
function Notice.NeedsText(notice)
    local roles = Notice.OpenRoles(notice)
    if #roles == 0 then return "Full" end
    local counts = {}
    for _, seat in ipairs(notice.seats) do
        if not seat.member then counts[seat.role] = (counts[seat.role] or 0) + 1 end
    end
    local parts = {}
    for i, role in ipairs(roles) do
        parts[i] = counts[role] > 1 and (counts[role] .. " " .. role) or role
    end
    return table.concat(parts, ", ")
end

-- A deep copy of a value made of tables and plain values.
function Notice.Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = Notice.Copy(v) end
    return out
end

return Notice
