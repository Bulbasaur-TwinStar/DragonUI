local addon = select(2, ...);

--[[
================================================================================
DragonUI - Core Initialization
================================================================================
This file handles the main addon initialization using AceAddon-3.0.
Utility functions have been moved to core/api.lua

Options are loaded on demand from DragonUI_Options addon (ElvUI pattern).
================================================================================
]]

-- Expose addon globally for DragonUI_Options to access
_G.DragonUI = addon

-- Localization (initialized early in config.lua so core/ files can use it)
local L = addon.L

-- Create addon object using AceAddon
addon.core = LibStub("AceAddon-3.0"):NewAddon("DragonUI", "AceConsole-3.0", "AceEvent-3.0", "AceTimer-3.0");

-- Pre-define Options table (will be filled by DragonUI_Options)
addon.Options = { type = "group", name = "DragonUI", args = {} }

-- Track if options addon is loaded
addon.OptionsLoaded = false

function addon.core:OnInitialize()
    -- Replace the temporary addon.db with the real AceDB
    addon.db = LibStub("AceDB-3.0"):New("DragonUIMoPDB", addon.defaults);

    -- First point where the stored language override is readable; UI is built later (PLAYER_LOGIN).
    addon.RefreshLocale()

    pcall(function() addon:ApplyDatabaseMigrations() end)

    -- Force defaults to be written to profile (check for specific key that should always exist)
    if not addon.db.profile.mainbars or not addon.db.profile.mainbars.scale_actionbar then
        -- Copy all defaults to profile to ensure they exist in SavedVariables
        addon.DeepCopy(addon.defaults.profile, addon.db.profile);
        pcall(function() addon:ApplyDatabaseMigrations() end)
    end

    -- Register callbacks for configuration changes
    addon.db.RegisterCallback(addon, "OnProfileChanged", "RefreshConfig");
    addon.db.RegisterCallback(addon, "OnProfileCopied", "RefreshConfig");
    addon.db.RegisterCallback(addon, "OnProfileReset", "RefreshConfig");

    -- Apply current profile configuration immediately
    -- This ensures the profile is loaded when the addon starts
    addon:RefreshConfig();
end

function addon.core:OnEnable()
    -- Register slash commands (using new commands.lua system)
    if addon.LoadCommands then
        addon.LoadCommands()
    else
        -- Fallback to legacy registration
        self:RegisterChatCommand("dragonui", "SlashCommand")
        self:RegisterChatCommand("dui", "SlashCommand")
    end

    -- Fire custom event to signal that DragonUI is fully initialized
    -- This ensures modules get the correct config values
    self:SendMessage("DRAGONUI_READY");
end

-- ============================================================================
-- OPTIONS UI LOADING (ElvUI Pattern)
-- ============================================================================

function addon:ToggleOptionsUI(msg)
    if InCombatLockdown() then
        addon:Error(L["Cannot open options in combat."])
        return
    end

    if not IsAddOnLoaded("DragonUI_Options") then
        local noConfig
        local reason = select(6, GetAddOnInfo("DragonUI_Options"))
        
        if reason ~= "MISSING" and reason ~= "DISABLED" then
            LoadAddOn("DragonUI_Options")
            
            -- Check if it actually loaded
            if not IsAddOnLoaded("DragonUI_Options") then 
                noConfig = true 
            else
                addon.OptionsLoaded = true
            end
        else
            noConfig = true
        end

        if noConfig then
            addon:Error(L["Error -- Addon 'DragonUI_Options' not found or is disabled."])
            return
        end
    end

    -- Use the custom panel
    if addon.OptionsPanel then
        addon.OptionsPanel:Toggle(msg)
    else
        addon:Error(L["Options panel not available. Try /reload."])
    end
end

-- Callback function that refreshes all modules when configuration changes
function addon:RefreshConfig()
    -- Also runs on profile switch: the newly-activated profile may be older than the current schema.
    addon:ApplyDatabaseMigrations()

    -- Initialize cooldown system if it hasn't been already
    if addon.InitializeCooldowns then
        addon.InitializeCooldowns()
    end

    local failed = addon:RefreshRegisteredSystems() or {}

    -- If some configurations failed, retry them after 2 seconds
    if #failed > 0 then
        addon.core:ScheduleTimer(function()
            addon:RefreshRegisteredSystems()
        end, 2);
    end
end

-- Legacy SlashCommand handler (fallback if commands.lua not loaded)
function addon.core:SlashCommand(input)
    -- Delegate to new command system if available
    if addon.CommandHandlers then
        if not input or input:trim() == "" then
            addon:ToggleOptionsUI()
        elseif input:lower() == "config" then
            addon:ToggleOptionsUI()
        elseif input:lower() == "edit" or input:lower() == "editor" then
            addon.CommandHandlers.ToggleEditorMode()
        elseif input:lower() == "help" then
            addon.CommandHandlers.ShowHelp()
        else
            addon.CommandHandlers.ShowHelp()
        end
    else
        -- Original fallback
        if not input or input:trim() == "" then
            addon:ToggleOptionsUI()
        elseif input:lower() == "config" then
            addon:ToggleOptionsUI()
        elseif input:lower() == "edit" or input:lower() == "editor" then
            if addon.EditorMode then
                addon.EditorMode:Toggle()
            else
                addon:Error(L["Editor mode not available."])
            end
        else
            addon:Print(L["Commands: /dragonui config, /dragonui edit"])
        end
    end
end


-- =============================================================================
-- MAX CAMERA ZOOM (50 yards, same as ElvUI / Leatrix Plus in MoP 5.4.8)
-- =============================================================================
do
    local cf = CreateFrame("Frame")
    cf:RegisterEvent("PLAYER_ENTERING_WORLD")
    cf:SetScript("OnEvent", function()
        SetCVar("cameraDistanceMax", 50)
        SetCVar("cameraDistanceMaxFactor", 3.4)
    end)
end

-- DragonUI Round Colored Combo Points Orbs under PlayerFrame (Rogue & Feral Druid)
do
    local CP_COLORS = {
        { 1.00, 1.00, 0.30 }, -- 1: svetle zluta
        { 1.00, 0.85, 0.05 }, -- 2: syte zluta
        { 1.00, 0.55, 0.00 }, -- 3: oranzova
        { 1.00, 0.28, 0.00 }, -- 4: syte oranzova
        { 1.00, 0.05, 0.05 }, -- 5: jasne cervena
    }

    local cpBar = CreateFrame("Frame", "DragonUIComboBar", PlayerFrame or UIParent)
    cpBar:SetSize(112, 20)
    cpBar:SetFrameStrata("DIALOG")
    cpBar:SetFrameLevel(30)
    cpBar:Hide()

    local dots = {}
    for i = 1, 5 do
        local f = CreateFrame("Frame", nil, cpBar)
        f:SetSize(20, 20)

        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\PlayerFrame\\MonkUI")
        bg:SetTexCoord(0.09375, 0.17578125, 0.7109375, 0.875)
        bg:SetVertexColor(0.85, 0.85, 0.85, 0.90)

        local fill = f:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("CENTER", f, "CENTER", 0, 0)
        fill:SetSize(20, 20)
        fill:SetTexture("Interface\\PlayerFrame\\MonkUI")
        fill:SetTexCoord(0.00390625, 0.0859375, 0.7109375, 0.875)
        local c = CP_COLORS[i]
        fill:SetVertexColor(c[1], c[2], c[3], 1.0)
        fill:Hide()

        local glow = f:CreateTexture(nil, "OVERLAY")
        glow:SetPoint("CENTER", f, "CENTER", 0, 0)
        glow:SetSize(20, 20)
        glow:SetTexture("Interface\\PlayerFrame\\MonkUI")
        glow:SetTexCoord(0.00390625, 0.0859375, 0.7109375, 0.875)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(c[1], c[2], c[3], 0.55)
        glow:Hide()

        f.fill = fill
        f.glow = glow
        dots[i] = f
    end

    function cpBar:PreviewDemo(pts)
        if _G.PlayerFrame and self:GetParent() ~= _G.PlayerFrame then
            self:SetParent(_G.PlayerFrame)
        end
        local anchor = _G.PlayerFrameHealthBar or _G.PlayerFrame
        if not anchor then return end
        local isFat = _G.DragonUI and _G.DragonUI.db and _G.DragonUI.db.profile and _G.DragonUI.db.profile.unitframe and _G.DragonUI.db.profile.unitframe.player and _G.DragonUI.db.profile.unitframe.player.fat_healthbar
        local orbSize, gap = 20, 3
        self:SetSize(5 * orbSize + 4 * gap, orbSize)
        for i = 1, 5 do
            local f = dots[i]
            f:ClearAllPoints()
            f:SetSize(orbSize, orbSize)
            f:SetPoint("LEFT", self, "LEFT", (i - 1) * (orbSize + gap), 0)
            f:Show()
            if i <= (pts or 5) then
                f.fill:Show()
                f.glow:Show()
            else
                f.fill:Hide()
                f.glow:Hide()
            end
        end
        self:ClearAllPoints()
        local _, pClass = UnitClass("player")
        local altBar = (pClass == "DRUID") and ((_G.PlayerFrameAlternateManaBar and _G.PlayerFrameAlternateManaBar:IsShown() and _G.PlayerFrameAlternateManaBar) or (_G.DruidManaBar and _G.DruidManaBar:IsShown() and _G.DruidManaBar))
        if altBar then
            self:SetPoint("TOP", altBar, "BOTTOM", 0, -4)
        else
            self:SetPoint("TOP", anchor, "BOTTOM", 0, isFat and -20 or -14)
        end
        self:Show()
    end

    local function UpdateComboBar()
        local _, pClass = UnitClass("player")
        if pClass ~= "ROGUE" and pClass ~= "DRUID" then cpBar:Hide(); return end
        if pClass == "DRUID" then
            local form = GetShapeshiftFormID and GetShapeshiftFormID()
            local pType = UnitPowerType and UnitPowerType("player")
            if form ~= 1 and pType ~= 3 then
                cpBar:Hide()
                return
            end
        end
        if not UnitExists("target") or UnitIsDead("target") then cpBar:Hide(); return end
        local pts = GetComboPoints("player", "target") or 0
        if pts <= 0 then cpBar:Hide(); return end
        cpBar:PreviewDemo(pts)
    end

    local cf = CreateFrame("Frame")
    cf:RegisterEvent("PLAYER_ENTERING_WORLD")
    cf:RegisterEvent("PLAYER_TARGET_CHANGED")
    cf:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    cf:RegisterUnitEvent("UNIT_COMBO_POINTS", "player")
    cf:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    cf:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    cf:SetScript("OnEvent", UpdateComboBar)

    if _G.PlayerFrameAlternateManaBar then
        hooksecurefunc(_G.PlayerFrameAlternateManaBar, "Show", UpdateComboBar)
        hooksecurefunc(_G.PlayerFrameAlternateManaBar, "Hide", UpdateComboBar)
    end
end

-- Clean DragonUI Monk Chi Orbs below PlayerFrame (round jade orbs without bulky MoP frame)
do
    local chiBar = CreateFrame("Frame", "DragonUIMonkChiBar", PlayerFrame or UIParent)
    chiBar:SetSize(118, 18)
    chiBar:SetFrameStrata("DIALOG")
    chiBar:SetFrameLevel(30)
    chiBar:Hide()

    local orbs = {}
    for i = 1, 5 do
        local f = CreateFrame("Frame", nil, chiBar)
        f:SetSize(20, 20)

        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\PlayerFrame\\MonkUI")
        bg:SetTexCoord(0.09375, 0.17578125, 0.7109375, 0.875)
        bg:SetVertexColor(0.85, 0.85, 0.85, 0.9)

        local fill = f:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("CENTER", f, "CENTER", 0, 0)
        fill:SetSize(20, 20)
        fill:SetTexture("Interface\\PlayerFrame\\MonkUI")
        fill:SetTexCoord(0.00390625, 0.0859375, 0.7109375, 0.875)
        fill:SetVertexColor(0.25, 1.0, 0.85, 1.0)
        fill:Hide()

        f.fill = fill
        orbs[i] = f
    end

    local function UpdateMonkChiBar()
        local _, pClass = UnitClass("player")
        if pClass ~= "MONK" then chiBar:Hide(); return end
        local maxChi = UnitPowerMax("player", 12) or 4
        if maxChi < 4 then maxChi = 4 end
        if maxChi > 5 then maxChi = 5 end
        local curChi = UnitPower("player", 12) or 0

        local mhb = _G.MonkHarmonyBar
        if mhb then
            mhb:SetAlpha(0)
            mhb:EnableMouse(false)
        end

        local anchor = _G.PlayerFrameHealthBar or _G.PlayerFrame
        if anchor then
            local isFat = _G.DragonUI and _G.DragonUI.db and _G.DragonUI.db.profile and _G.DragonUI.db.profile.unitframe and _G.DragonUI.db.profile.unitframe.player and _G.DragonUI.db.profile.unitframe.player.fat_healthbar
            local orbSize = 20
            local gap = 3
            local totalW = maxChi * orbSize + (maxChi - 1) * gap
            chiBar:SetSize(totalW, orbSize)
            for i = 1, 5 do
                local f = orbs[i]
                if i <= maxChi then
                    f:ClearAllPoints()
                    f:SetSize(orbSize, orbSize)
                    f:SetPoint("LEFT", chiBar, "LEFT", (i - 1) * (orbSize + gap), 0)
                    f:Show()
                    if i <= curChi then
                        f.fill:Show()
                    else
                        f.fill:Hide()
                    end
                else
                    f:Hide()
                end
            end
            chiBar:ClearAllPoints()
            chiBar:SetPoint("TOP", anchor, "BOTTOM", 0, isFat and -20 or -14)
            chiBar:Show()
        end
    end

    local mf = CreateFrame("Frame")
    mf:RegisterEvent("PLAYER_ENTERING_WORLD")
    mf:RegisterEvent("PLAYER_LEVEL_UP")
    mf:RegisterEvent("PLAYER_TALENT_UPDATE")
    mf:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    mf:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    mf:RegisterUnitEvent("UNIT_POWER", "player")
    mf:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    mf:RegisterEvent("UNIT_DISPLAYPOWER")
    mf:SetScript("OnEvent", UpdateMonkChiBar)
    UpdateMonkChiBar()
end

-- Built-in DragonUI Balance Power Tracker (auto-hides if external BalancePowerTracker addon is loaded)
do
    local bpt = CreateFrame("Frame", "DragonUIBalancePowerTracker", PlayerFrame or UIParent)
    bpt:SetSize(78, 15)
    bpt:SetFrameStrata("DIALOG")
    bpt:SetFrameLevel(30)
    bpt:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", tile=true, tileSize=8, edgeSize=8, insets={left=2,right=2,top=2,bottom=2} })
    bpt:SetBackdropColor(0.05, 0.06, 0.10, 0.95)
    bpt:SetBackdropBorderColor(0.68, 0.56, 0.34, 0.98)
    bpt:Hide()

    -- Full two-tone blue (left) and orange (right) bar like BalancePowerTracker
    local leftBg = bpt:CreateTexture(nil, "BACKGROUND", nil, 1)
    leftBg:SetPoint("TOPLEFT", bpt, "TOPLEFT", 2, -2)
    leftBg:SetPoint("BOTTOMRIGHT", bpt, "BOTTOM", 0, 2)
    leftBg:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    leftBg:SetVertexColor(0.16, 0.48, 0.96, 0.92)

    local rightBg = bpt:CreateTexture(nil, "BACKGROUND", nil, 1)
    rightBg:SetPoint("TOPLEFT", bpt, "TOP", 0, -2)
    rightBg:SetPoint("BOTTOMRIGHT", bpt, "BOTTOMRIGHT", -2, 2)
    rightBg:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    rightBg:SetVertexColor(0.96, 0.54, 0.08, 0.92)

    -- Left Moon & Right Sun framed icons with bright Eclipse highlight border
    local lunarF = CreateFrame("Frame", nil, bpt)
    lunarF:SetSize(17, 17)
    lunarF:SetPoint("RIGHT", bpt, "LEFT", -2, 0)
    lunarF:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1, insets={left=1,right=1,top=1,bottom=1} })
    lunarF:SetBackdropColor(0, 0, 0, 1)
    lunarF:SetBackdropBorderColor(0.35, 0.35, 0.35, 0.9)
    local lunarIcon = lunarF:CreateTexture(nil, "ARTWORK")
    lunarIcon:SetPoint("TOPLEFT", 1, -1); lunarIcon:SetPoint("BOTTOMRIGHT", -1, 1)
    lunarIcon:SetTexture("Interface\\Icons\\Ability_Druid_Eclipse")
    lunarIcon:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    local lunarGlow = lunarF:CreateTexture(nil, "OVERLAY")
    lunarGlow:SetPoint("TOPLEFT", 1, -1); lunarGlow:SetPoint("BOTTOMRIGHT", -1, 1)
    lunarGlow:SetTexture("Interface\\Icons\\Ability_Druid_Eclipse")
    lunarGlow:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    lunarGlow:SetBlendMode("ADD")
    lunarGlow:SetVertexColor(0.45, 0.88, 1.0, 0.85)
    lunarGlow:Hide()

    local solarF = CreateFrame("Frame", nil, bpt)
    solarF:SetSize(17, 17)
    solarF:SetPoint("LEFT", bpt, "RIGHT", 2, 0)
    solarF:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1, insets={left=1,right=1,top=1,bottom=1} })
    solarF:SetBackdropColor(0, 0, 0, 1)
    solarF:SetBackdropBorderColor(0.35, 0.35, 0.35, 0.9)
    local solarIcon = solarF:CreateTexture(nil, "ARTWORK")
    solarIcon:SetPoint("TOPLEFT", 1, -1); solarIcon:SetPoint("BOTTOMRIGHT", -1, 1)
    solarIcon:SetTexture("Interface\\Icons\\Ability_Druid_EclipseOrange")
    solarIcon:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    local solarGlow = solarF:CreateTexture(nil, "OVERLAY")
    solarGlow:SetPoint("TOPLEFT", 1, -1); solarGlow:SetPoint("BOTTOMRIGHT", -1, 1)
    solarGlow:SetTexture("Interface\\Icons\\Ability_Druid_EclipseOrange")
    solarGlow:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    solarGlow:SetBlendMode("ADD")
    solarGlow:SetVertexColor(1.0, 0.80, 0.25, 0.85)
    solarGlow:Hide()

    -- Cast prediction bar
    local pred = bpt:CreateTexture(nil, "OVERLAY")
    pred:SetHeight(11)
    pred:SetTexture("Interface\\Buttons\\WHITE8X8")
    pred:SetVertexColor(1, 1, 1, 0.42)
    pred:Hide()

    -- Bright vertical spark cursor like BalancePowerTracker
    local spark = bpt:CreateTexture(nil, "OVERLAY")
    spark:SetSize(3, 13)
    spark:SetTexture("Interface\\Buttons\\WHITE8X8")
    spark:SetVertexColor(1, 1, 1, 1)

    local valText = bpt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("CENTER", bpt, "CENTER", 0, 0)
    valText:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    valText:SetText("0")

    local SPELL_WR, SPELL_SF, SPELL_SS = GetSpellInfo(5176), GetSpellInfo(2912), GetSpellInfo(78674)
    local BUFF_LUNAR, BUFF_SOLAR = GetSpellInfo(48518), GetSpellInfo(48517)

    local function CheckEclipse()
        local hasL, hasS = false, false
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, _, spellId = UnitBuff("player", i)
            if not name then break end
            if spellId == 48518 or (BUFF_LUNAR and name == BUFF_LUNAR) then hasL = true end
            if spellId == 48517 or (BUFF_SOLAR and name == BUFF_SOLAR) then hasS = true end
        end
        return hasL, hasS
    end

    local function UpdateBPT()
        local _, pClass = UnitClass("player")
        if pClass ~= "DRUID" then bpt:Hide(); return end
        if _G.EclipseBarFrame then _G.EclipseBarFrame:SetAlpha(0); _G.EclipseBarFrame:EnableMouse(false) end

        -- Auto-hide built-in tracker if user has external BalancePowerTracker enabled
        if (IsAddOnLoaded and IsAddOnLoaded("BalancePowerTracker")) or _G.BalancePowerTracker_EclipseBarFrame then
            bpt:Hide()
            return
        end

        local spec = GetSpecialization and GetSpecialization()
        local form = GetShapeshiftFormID and GetShapeshiftFormID()
        if spec ~= 1 or form ~= 31 then bpt:Hide(); return end
        if _G.PlayerFrame and bpt:GetParent() ~= _G.PlayerFrame then bpt:SetParent(_G.PlayerFrame) end
        local anchor = _G.PlayerFrameHealthBar or _G.PlayerFrame
        if not anchor then return end

        local isFat = _G.DragonUI and _G.DragonUI.db and _G.DragonUI.db.profile and _G.DragonUI.db.profile.unitframe and _G.DragonUI.db.profile.unitframe.player and _G.DragonUI.db.profile.unitframe.player.fat_healthbar
        local totalW = math.max(90, (anchor:GetWidth() or 119) - 2)
        local barW = totalW - 46
        bpt:SetSize(barW, 15)
        bpt:ClearAllPoints()
        bpt:SetPoint("TOP", anchor, "BOTTOM", 3, isFat and -28 or -22)

        local energy = math.max(-100, math.min(100, UnitPower("player", 8) or 0))
        local hasLunar, hasSolar = CheckEclipse()
        local dir = GetEclipseDirection and GetEclipseDirection() or "none"
        local halfW = (barW - 4) / 2

        -- Bright glowing frame around active Moon or Sun icon (just like BalancePowerTracker)
        if hasLunar then
            lunarF:SetBackdropBorderColor(0.45, 0.90, 1.0, 1.0); lunarIcon:SetAlpha(1.0); lunarGlow:Show(); lunarF:SetScale(1.0)
            solarF:SetBackdropBorderColor(0.30, 0.30, 0.30, 0.8); solarIcon:SetAlpha(0.40); solarGlow:Hide(); solarF:SetScale(1.0)
        elseif hasSolar then
            solarF:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0); solarIcon:SetAlpha(1.0); solarGlow:Show(); solarF:SetScale(1.0)
            lunarF:SetBackdropBorderColor(0.30, 0.30, 0.30, 0.8); lunarIcon:SetAlpha(0.40); lunarGlow:Hide(); lunarF:SetScale(1.0)
        else
            lunarF:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9); lunarIcon:SetAlpha(0.65); lunarGlow:Hide(); lunarF:SetScale(1.0)
            solarF:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9); solarIcon:SetAlpha(0.65); solarGlow:Hide(); solarF:SetScale(1.0)
        end

        spark:ClearAllPoints()
        spark:SetPoint("CENTER", bpt, "CENTER", (energy / 100) * halfW, 0)

        local spell, delta = UnitCastingInfo("player"), 0
        if spell == SPELL_WR then delta = hasLunar and 30 or 15
        elseif spell == SPELL_SF then delta = hasSolar and -40 or -20
        elseif spell == SPELL_SS then delta = (dir == "sun" or hasLunar) and 20 or ((dir == "moon" or hasSolar) and -20 or (energy >= 0 and 20 or -20)) end

        local absE = tostring(math.abs(energy))
        if delta ~= 0 then
            local targetE = math.max(-100, math.min(100, energy + delta))
            local x1, x2 = (energy / 100) * halfW, (targetE / 100) * halfW
            local pw = math.abs(x2 - x1)
            if pw >= 1 then
                pred:ClearAllPoints(); pred:SetPoint("LEFT", bpt, "CENTER", math.min(x1, x2), 0); pred:SetWidth(pw); pred:Show()
            else pred:Hide() end
            valText:SetText(absE .. "->" .. tostring(math.abs(targetE)))
        else
            pred:Hide()
            valText:SetText(absE)
        end
        bpt:Show()
    end

    local bf = CreateFrame("Frame")
    for _, ev in ipairs({"PLAYER_ENTERING_WORLD","ADDON_LOADED","PLAYER_TALENT_UPDATE","ACTIVE_TALENT_GROUP_CHANGED","UPDATE_SHAPESHIFT_FORM","ECLIPSE_DIRECTION_CHANGE"}) do bf:RegisterEvent(ev) end
    for _, ev in ipairs({"UNIT_POWER_FREQUENT","UNIT_POWER","UNIT_AURA","UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_SUCCEEDED"}) do bf:RegisterUnitEvent(ev, "player") end
    bf:SetScript("OnEvent", UpdateBPT)
end

-- Anchor all Class Resource Bars cleanly below DragonUI PlayerFrame (Monk, Paladin, Warlock, Shadow Priest)
do
    local CLASS_BARS = {
        { name = "MonkHarmonyBar",    yNorm = -16, yFat = -22, xOff = 0 },
        { name = "PaladinPowerBar",   yNorm = -15, yFat = -21, xOff = 0 },
        { name = "WarlockPowerFrame", yNorm = -15, yFat = -21, xOff = 0 },
        { name = "PriestBarFrame",    yNorm = -15, yFat = -21, xOff = 0 },
        { name = "EclipseBarFrame",   yNorm = -15, yFat = -21, xOff = 0 },
        { name = "RuneFrame",         yNorm = -15, yFat = -21, xOff = 0 },
        { name = "TotemFrame",        yNorm = -15, yFat = -21, xOff = 0, dkExtraY = -22 },
    }

    local function AlignAllClassBars()
        local anchor = _G.PlayerFrameHealthBar or _G.PlayerFrame
        if not anchor or InCombatLockdown() then return end
        local isFat = _G.DragonUI and _G.DragonUI.db and _G.DragonUI.db.profile and _G.DragonUI.db.profile.unitframe and _G.DragonUI.db.profile.unitframe.player and _G.DragonUI.db.profile.unitframe.player.fat_healthbar
        for _, info in ipairs(CLASS_BARS) do
            local bar = _G[info.name]
            if bar then
                bar._dragonAligning = true
                bar:ClearAllPoints()
                local _, pClass = UnitClass("player")
                local extraY = (info.dkExtraY and pClass == "DEATHKNIGHT") and info.dkExtraY or 0
                bar:SetPoint("TOP", anchor, "BOTTOM", info.xOff, (isFat and info.yFat or info.yNorm) + extraY)
                bar._dragonAligning = nil
            end
        end
        local sb = _G.ShardBarFrame
        if sb and _G.WarlockPowerFrame then
            sb:ClearAllPoints()
            sb:SetPoint("TOPLEFT", _G.WarlockPowerFrame, "TOPLEFT", 8, 0)
        end
    end

    local pf = CreateFrame("Frame")
    pf:RegisterEvent("PLAYER_ENTERING_WORLD")
    pf:RegisterEvent("PLAYER_LEVEL_UP")
    pf:RegisterEvent("PLAYER_TALENT_UPDATE")
    pf:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    pf:SetScript("OnEvent", AlignAllClassBars)

    for _, info in ipairs(CLASS_BARS) do
        local bar = _G[info.name]
        if bar then
            hooksecurefunc(bar, "SetPoint", function(self)
                if self._dragonAligning then return end
                AlignAllClassBars()
            end)
        end
    end
end

-- Extend quest progress / error text visibility duration (7 seconds)
if UIErrorsFrame and UIErrorsFrame.SetTimeVisible then
    UIErrorsFrame:SetTimeVisible(7)
end
