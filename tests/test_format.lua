local Format = require("model/format")
local NOW = 29938826                      -- a Thursday, 20:26 game time
local T = {}
function T.clock() assert(Format.Clock(NOW) == "20:26"); assert(Format.Clock(5) == "00:05") end
function T.start_now() assert(Format.Start(nil, NOW) == "Now"); assert(Format.Start(NOW - 10, NOW) == "Now") end
function T.start_today() assert(Format.Start(29938830, NOW) == "20:30") end
function T.start_other_day() assert(Format.Start(29941620, NOW) == "Sat 19:00") end
function T.age()
    assert(Format.Age(NOW - 2, NOW) == "2m"); assert(Format.Age(NOW - 180, NOW) == "3h")
    assert(Format.Age(NOW - 2880, NOW) == "2d"); assert(Format.Age(NOW + 5, NOW) == "0m")
end
function T.duration() assert(Format.Duration(292) == "4:52"); assert(Format.Duration(360) == "6:00") end
function T.number() assert(Format.Number(1840) == "1,840"); assert(Format.Number(25) == "25"); assert(Format.Number(1234567) == "1,234,567") end
return T
