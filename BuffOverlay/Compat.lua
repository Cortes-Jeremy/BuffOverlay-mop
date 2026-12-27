-- MoP 5.4.8 (build 18414) compatibility layer.
-- Everything is stored on the addon table: creating globals such as C_Timer or
-- C_Spell would make other addons believe they run on a modern client.
local BuffOverlay = LibStub("AceAddon-3.0"):GetAddon("BuffOverlay")

local GetSpellInfo = GetSpellInfo
local GetSpellDescription = GetSpellDescription
local pairs, select, type, tonumber = pairs, select, type, tonumber
local floor, format = math.floor, string.format

-- C_AddOns ---------------------------------------------------------------------
BuffOverlay.C_AddOns = {
    IsAddOnLoaded = IsAddOnLoaded,
    GetAddOnMetadata = GetAddOnMetadata,
}

-- C_Timer ----------------------------------------------------------------------
do
    local timers = {}
    local timerFrame = CreateFrame("Frame")
    timerFrame:Hide()
    timerFrame:SetScript("OnUpdate", function(self)
        local now = GetTime()

        -- Timers added by a callback wait for the next frame.
        for i = #timers, 1, -1 do
            local timer = timers[i]
            if now >= timer.at then
                table.remove(timers, i)
                timer.func()
            end
        end

        if #timers == 0 then
            self:Hide()
        end
    end)

    BuffOverlay.C_Timer = {
        After = function(delay, func)
            timers[#timers + 1] = { at = GetTime() + delay, func = func }
            timerFrame:Show()
        end,
    }
end

-- Spells -----------------------------------------------------------------------
BuffOverlay.C_Spell = {
    DoesSpellExist = function(spellId)
        return GetSpellInfo(spellId) ~= nil
    end,
}

BuffOverlay.GetSpellTexture = function(spell)
    return (select(3, GetSpellInfo(spell)))
end

do
    local scanner

    -- Spell data is always available on this client, but the description may only be
    -- readable from the tooltip, where it is written in yellow.
    BuffOverlay.GetSpellDescription = function(spellId)
        if GetSpellDescription then
            return GetSpellDescription(spellId)
        end

        if not scanner then
            scanner = CreateFrame("GameTooltip", "BuffOverlayScanTooltip", nil, "GameTooltipTemplate")
        end

        scanner:SetOwner(UIParent, "ANCHOR_NONE")
        scanner:ClearLines()
        scanner:SetSpellByID(spellId)

        local text
        for i = 2, scanner:NumLines() do
            local line = _G["BuffOverlayScanTooltipTextLeft" .. i]
            local str = line and line:GetText()
            if str and str ~= "" then
                local r, g, b = line:GetTextColor()
                if r > 0.9 and g > 0.7 and g < 0.9 and b < 0.1 then
                    text = text and (text .. "\n" .. str) or str
                end
            end
        end
        scanner:Hide()

        return text
    end
end

-- Auras ------------------------------------------------------------------------
BuffOverlay.UnitAura = function(unit, index, filter)
    local name, _, icon, count, dispelType, duration, expirationTime, source, _, _, spellId = UnitAura(unit, index, filter)
    return name, icon, count or 0, dispelType, duration, expirationTime, source, nil, nil, spellId
end

-- Icons ------------------------------------------------------------------------
-- 5.4.8 only knows texture paths: numeric file IDs do not exist.
do
    local MOUSE_TEXTURE = "Interface\\TutorialFrame\\UI-TUTORIAL-FRAME"
    local mouseCoords = {
        NPE_LeftClick = "1:76:218:318",
        NPE_RightClick = "1:76:321:421",
    }

    BuffOverlay.CreateAtlasMarkup = function(atlas, height)
        return format("|T%s:%d:%d:0:0:512:512:%s|t", MOUSE_TEXTURE, height, floor(height * 0.75), mouseCoords[atlas])
    end

    BuffOverlay.CreateTextureMarkup = function(file, fileWidth, fileHeight, width, height, left, right, top, bottom)
        return format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t", file, height, width, fileWidth, fileHeight,
            left * fileWidth, right * fileWidth, top * fileHeight, bottom * fileHeight)
    end

    -- Accepts an icon name, a full texture path, or a spell ID (its icon is used).
    BuffOverlay.ResolveIcon = function(input)
        if type(input) == "number" or input:match("^%d+$") then
            local id = tonumber(input)
            return id < 10000000 and BuffOverlay.GetSpellTexture(id) or nil
        elseif input:match("^[Ii]nterface\\") then
            return input
        elseif input:match("^[%w_&'%- ]+$") then
            return "Interface\\Icons\\" .. input
        end
    end
end

-- PixelUtil --------------------------------------------------------------------
do
    local function GetPixelToUIUnitFactor()
        local resolution = ({ GetScreenResolutions() })[GetCurrentResolution()] or GetCVar("gxResolution") or ""
        local height = tonumber(resolution:match("%d+%D+(%d+)"))
        return 768 / ((height and height > 0) and height or 768)
    end

    local function Snap(size, scale, minPixels)
        if size == 0 and (not minPixels or minPixels == 0) then
            return 0
        end

        local factor = BuffOverlay.pixelFactor or GetPixelToUIUnitFactor()
        -- The small bias keeps exact halves from being rounded down by float errors.
        local pixels = floor(size * scale / factor + 0.5 + 0.0001)

        if minPixels then
            if size < 0 then
                pixels = math.min(pixels, -minPixels)
            else
                pixels = math.max(pixels, minPixels)
            end
        end

        return pixels * factor / scale
    end

    -- Textures have no GetEffectiveScale on this client, their parent does.
    local function ScaleOf(region)
        return (region.GetEffectiveScale and region or region:GetParent()):GetEffectiveScale()
    end

    BuffOverlay.PixelUtil = {
        GetPixelToUIUnitFactor = GetPixelToUIUnitFactor,
        SetWidth = function(region, width, minPixels)
            region:SetWidth(Snap(width, ScaleOf(region), minPixels))
        end,
        SetHeight = function(region, height, minPixels)
            region:SetHeight(Snap(height, ScaleOf(region), minPixels))
        end,
        SetPoint = function(region, point, relativeTo, relativePoint, x, y, minX, minY)
            local scale = ScaleOf(region)
            region:SetPoint(point, relativeTo, relativePoint, Snap(x or 0, scale, minX), Snap(y or 0, scale, minY))
        end,
    }
end

-- Cooldown text ----------------------------------------------------------------
-- The client has no built-in countdown numbers (they came with 6.0).
do
    local function OnUpdate(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 0.1 then return end
        self.elapsed = 0

        local remaining = self.expirationTime - GetTime()
        if remaining <= 0 then
            self:Hide()
        elseif remaining >= 3600 then
            self.text:SetFormattedText("%dh", floor(remaining / 3600 + 0.5))
        elseif remaining >= 60 then
            self.text:SetFormattedText("%dm", floor(remaining / 60 + 0.5))
        else
            self.text:SetFormattedText("%d", math.ceil(remaining))
        end
    end

    BuffOverlay.CreateCooldownText = function(overlay)
        local timer = CreateFrame("Frame", nil, overlay)
        timer:SetPoint("CENTER", overlay, "CENTER", 0, 0)
        timer:SetSize(1, 1)
        timer:Hide()
        timer.text = timer:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        timer.text:SetPoint("CENTER", 0, 0)
        timer.text:SetFont("Fonts\\FRIZQT__.TTF", 18, "OUTLINE")
        timer:SetScript("OnUpdate", OnUpdate)
        return timer
    end

    BuffOverlay.SetCooldownText = function(timer, expirationTime)
        if expirationTime then
            timer.expirationTime = expirationTime
            timer.elapsed = 1 -- refresh on the next frame
            timer:Show()
        else
            timer:Hide()
        end
    end
end

-- Mixins -----------------------------------------------------------------------
BuffOverlay.Mixin = function(object, mixin)
    for k, v in pairs(mixin) do
        object[k] = v
    end
    return object
end
