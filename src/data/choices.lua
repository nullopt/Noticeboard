-- Fixed lists the player picks from: purposes, loot rules, skills, gear slots.
local Choices = {}

Choices.PURPOSES = {
    { id = "learner", name = "Learner" },
    { id = "experienced", name = "Experienced" },
    { id = "speed", name = "Speed" },
    { id = "achievements", name = "Achievements" },
    { id = "hunt", name = "Pet or item hunt" },
    { id = "mass", name = "Mass" },
}

Choices.LOOT = {
    { id = "split", name = "Split" },
    { id = "ffa", name = "Free for all" },
}

Choices.SKILLS = {
    "Attack", "Strength", "Defence", "Ranged", "Prayer", "Magic", "Runecrafting", "Construction",
    "Constitution", "Agility", "Herblore", "Thieving", "Crafting", "Fletching", "Slayer", "Hunter",
    "Mining", "Smithing", "Fishing", "Cooking", "Firemaking", "Woodcutting", "Farming", "Summoning",
    "Dungeoneering", "Divination", "Invention", "Archaeology", "Necromancy",
}

Choices.SLOTS = { "Weapon", "Armour", "Shield" }

local function nameOf(list, id)
    for _, entry in ipairs(list) do
        if entry.id == id then return entry.name end
    end
    return id
end

function Choices.PurposeName(id)
    return nameOf(Choices.PURPOSES, id)
end

function Choices.LootName(id)
    return nameOf(Choices.LOOT, id)
end

return Choices
