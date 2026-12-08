-- Preset messages: the only things anyone can say in a group.
local Presets = {}

Presets.list = {
    { id = "ready", text = "Ready", status = "Ready" },
    { id = "need5", text = "Need 5 minutes", status = "5 minutes" },
    { id = "need10", text = "Need 10 minutes", status = "10 minutes" },
    { id = "banking", text = "Banking" },
    { id = "omw", text = "On my way" },
    { id = "leaving", text = "Have to leave, sorry" },
    { id = "hop", text = "Hop to world", hostOnly = true, takesNumber = true },
    { id = "fc", text = "Join my friends chat", hostOnly = true },
    { id = "invite", text = "I'll invite you to the in-game group", hostOnly = true },
    { id = "instance", text = "Join my instance", hostOnly = true },
    { id = "starting", text = "Starting now", hostOnly = true },
}

local byId = {}
for _, preset in ipairs(Presets.list) do byId[preset.id] = preset end

function Presets.Get(id)
    return byId[id]
end

function Presets.Text(preset, number)
    if preset.takesNumber and number ~= nil then return preset.text .. " " .. number end
    return preset.text
end

return Presets
