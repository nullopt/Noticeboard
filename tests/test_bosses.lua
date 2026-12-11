require("mock_api").install()
local Bosses = require("data/bosses")
local T = {}
function T.boss_name_falls_back_to_the_id()
    assert(Bosses.Name("solak") == "Solak")
    assert(Bosses.Name("nobody") == "nobody")
end
return T
