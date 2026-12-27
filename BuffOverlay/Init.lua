---@class BuffOverlay: AceModule
BuffOverlay = LibStub("AceAddon-3.0"):NewAddon("BuffOverlay", "AceConsole-3.0")

-- Localization Table
BuffOverlay.L = {}

-- Make missing translations available
setmetatable(BuffOverlay.L, {__index = function(t, k)
    local v = tostring(k)
    rawset(t, k, v)
    return v
end})

-- Definitions
BuffOverlay.GetSpellInfo = function(spellID)
    if not spellID then
        return nil
    end

    return GetSpellInfo(spellID)
end

-- Initialize a spells table so a new game version doesn't break the addon.
BuffOverlay.defaultSpells = {}
