-- The player's account record, kept per display name in the plugin's database: the version of the sharing
-- screen they accepted, the server key, and their settings.
local Account = {}

-- The version of the sharing screen's text. It goes up whenever what the plugin reads or sends changes, or what
-- the screen tells players about it, so players who accepted an older text are asked again.
Account.SHARING_VERSION = 4


-- "Olaf B" and "Olaf-B" share a storage key; Load tells them apart by the name kept inside the record.
function Account.KeyFor(name)
    return "account_" .. string.gsub(name, "[^A-Za-z0-9]", "_")
end

-- A new table of the settings a character has before they change any.
function Account.DefaultSettings()
    return { shareKills = true, sharePoints = true, shareGear = true, alerts = true, alertSound = true }
end

local function fresh() return { consent = false, settings = {} } end

function Account.Load(name)
    local record = PersistentDB:Get(Account.KeyFor(name))
    if type(record) ~= "table" or (record.name ~= nil and record.name ~= name) then record = fresh() end
    if type(record.settings) ~= "table" then record.settings = {} end
    if record.consent == nil then record.consent = false end
    for key, value in pairs(Account.DefaultSettings()) do
        if record.settings[key] == nil then record.settings[key] = value end
    end
    return record
end

function Account.Save(name, record)
    record.name = name
    PersistentDB:Set(Account.KeyFor(name), record)
end

function Account.Forget(name)
    PersistentDB:Delete(Account.KeyFor(name))
end

return Account
