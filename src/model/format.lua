-- Text for game times, ages, durations and numbers. Times are minutes since 1970-01-01 00:00 UTC.
local Format = {}

local DAY = 1440
-- Day 0 (1970-01-01) was a Thursday.
local WEEKDAYS = { "Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed" }

function Format.Clock(minutes)
    local inDay = minutes % DAY
    return string.format("%02d:%02d", math.floor(inDay / 60), inDay % 60)
end

function Format.Start(startAt, now)
    if startAt == nil or startAt <= now then return "Now" end
    local day = math.floor(startAt / DAY)
    if day == math.floor(now / DAY) then return Format.Clock(startAt) end
    return WEEKDAYS[day % 7 + 1] .. " " .. Format.Clock(startAt)
end

function Format.Age(postedAt, now)
    local age = math.max(0, now - postedAt)
    if age < 60 then return age .. "m" end
    if age < DAY then return math.floor(age / 60) .. "h" end
    return math.floor(age / DAY) .. "d"
end

-- Whole seconds as minutes:seconds, "3:07".
function Format.Duration(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function Format.Number(n)
    local text = tostring(math.floor(n))
    local out = text
    repeat
        local count
        out, count = out:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    until count == 0
    return out
end

return Format
