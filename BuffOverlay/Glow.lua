-- LibCustomGlow-1.0 needs frame pools and mask textures, which 5.4.8 does not have.
-- This provides the two glows BuffOverlay uses, with the same signatures, without
-- registering a reduced library that other addons could pick up through LibStub.
local BuffOverlay = LibStub("AceAddon-3.0"):GetAddon("BuffOverlay")

local Glow = {}
BuffOverlay.Glow = Glow

local CreateFrame = CreateFrame
local AnimateTexCoords = AnimateTexCoords
local floor, min, max = math.floor, math.min, math.max

---------------------------------------------------------------------------------
-- Action button glow: Blizzard's own template, but never Blizzard's shared pool
-- of glows, which would taint the action bars.
---------------------------------------------------------------------------------
local buttonGlows = {}
local numButtonGlows = 0
local glowTextures = { "spark", "innerGlow", "innerGlowOver", "outerGlow", "outerGlowOver", "ants" }

local function ButtonGlow_OnUpdate(self, elapsed)
    AnimateTexCoords(self.ants, 256, 256, 48, 48, 22, elapsed, 0.01)
end

local function AcquireButtonGlow()
    local f = table.remove(buttonGlows)
    if not f then
        numButtonGlows = numButtonGlows + 1
        f = CreateFrame("Frame", "BuffOverlayGlow" .. numButtonGlows, UIParent, "ActionBarButtonSpellActivationAlert")
        -- Replace the template scripts that feed the shared pool
        f:SetScript("OnHide", nil)
        f:SetScript("OnUpdate", ButtonGlow_OnUpdate)
        f.animOut:SetScript("OnFinished", nil)
    end
    return f
end

function Glow.ButtonGlow_Start(r, color)
    if not r then return end

    local f = r._ButtonGlow
    local new = not f
    if new then
        f = AcquireButtonGlow()
        f:SetParent(r)
        r._ButtonGlow = f
    end

    local width, height = r:GetSize()
    f:SetFrameLevel(r:GetFrameLevel() + 8)
    f:ClearAllPoints()
    f:SetSize(width * 1.4, height * 1.4)
    f:SetPoint("CENTER", r, "CENTER", 0, 0)

    for i = 1, #glowTextures do
        local texture = f[glowTextures[i]]
        texture:SetDesaturated(color and true or false)
        if color then
            texture:SetVertexColor(color[1], color[2], color[3])
        else
            texture:SetVertexColor(1, 1, 1)
        end
    end
    f:SetAlpha(color and color[4] or 1)

    if new then
        f:Show()
        f.animIn:Play()
    elseif not f.animIn:IsPlaying() then
        f.ants:SetSize(width * 1.4 * 0.85, height * 1.4 * 0.85)
        f.outerGlow:SetSize(width * 1.4, height * 1.4)
    end
end

function Glow.ButtonGlow_Stop(r)
    local f = r and r._ButtonGlow
    if not f then return end

    r._ButtonGlow = nil
    f.animIn:Stop()
    f:Hide()
    for i = 1, #glowTextures do
        f[glowTextures[i]]:SetAlpha(0)
    end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    buttonGlows[#buttonGlows + 1] = f
end

---------------------------------------------------------------------------------
-- Pixel glow: lines running clockwise around the icon. A line that turns a corner
-- is drawn with two textures instead of one masked texture.
---------------------------------------------------------------------------------
local function DrawSegment(f, texture, from, to)
    local w, h, th = f.width, f.height, f.th

    texture:ClearAllPoints()
    if to - from < 0.01 then
        texture:Hide()
        return
    end

    if from < w then                 -- top
        texture:SetPoint("TOPLEFT", f, "TOPLEFT", from, 0)
        texture:SetSize(to - from, th)
    elseif from < w + h then         -- right
        texture:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(from - w))
        texture:SetSize(th, to - from)
    elseif from < 2 * w + h then     -- bottom
        texture:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(from - w - h), 0)
        texture:SetSize(to - from, th)
    else                             -- left
        texture:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, from - 2 * w - h)
        texture:SetSize(th, to - from)
    end
    texture:Show()
end

local function PixelGlow_OnUpdate(self, elapsed)
    self.timer = (self.timer + elapsed / self.period) % 1

    local w, h = self.width, self.height
    local perimeter = 2 * (w + h)
    if perimeter <= 0 then return end

    for i = 1, self.n do
        local from = ((self.timer + (i - 1) / self.n) % 1) * perimeter
        local to = from + self.length
        local corner = (from < w and w) or (from < w + h and w + h) or (from < 2 * w + h and 2 * w + h) or perimeter

        DrawSegment(self, self.lines[i * 2 - 1], from, min(to, corner))
        if to > corner then
            local start = corner % perimeter
            DrawSegment(self, self.lines[i * 2], start, start + to - corner)
        else
            self.lines[i * 2]:Hide()
        end
    end
end

function Glow.PixelGlow_Start(r, color, N, frequency, length, th, xOffset, yOffset)
    if not r then return end

    color = color or { 0.95, 0.95, 0.32, 1 }
    N = (N and N > 0) and N or 8
    xOffset, yOffset = xOffset or 0, yOffset or 0

    local f = r._PixelGlow
    if not f then
        f = CreateFrame("Frame", nil, r)
        f.lines = {}
        f.timer = 0
        f:SetScript("OnUpdate", PixelGlow_OnUpdate)
        r._PixelGlow = f
    end

    local width, height = r:GetSize()
    f:SetFrameLevel(r:GetFrameLevel() + 8)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", r, "TOPLEFT", -xOffset, yOffset)
    f:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", xOffset, -yOffset)

    f.width, f.height = width + 2 * xOffset, height + 2 * yOffset
    f.n = N
    f.th = th or 1
    f.period = (frequency and frequency ~= 0) and 1 / frequency or 4
    f.length = max(1, min(length or floor((width + height) * (2 / N - 0.1)), width, height))

    for i = 1, max(N * 2, #f.lines) do
        local line = f.lines[i]
        if i > N * 2 then
            line:Hide()
        else
            if not line then
                line = f:CreateTexture(nil, "ARTWORK", nil, 7)
                line:SetTexture("Interface\\BUTTONS\\WHITE8X8")
                f.lines[i] = line
            end
            line:SetVertexColor(color[1], color[2], color[3], color[4])
        end
    end

    f:Show()
    PixelGlow_OnUpdate(f, 0)
end

function Glow.PixelGlow_Stop(r)
    if r and r._PixelGlow then
        r._PixelGlow:Hide()
    end
end
