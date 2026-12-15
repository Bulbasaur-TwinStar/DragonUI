-- ============================================================================
--  VersionCheck — Native DragonUI System
--  Cross-player version broadcast: detects when other players in group/raid
--  have a different addon version and notifies you if an update is available.
-- ============================================================================

local addon = select(2, ...)

-- ============================================================================
-- MODULE REGISTRATION
-- ============================================================================

-- Module state tracking
local VersionCheckModule = {}

-- Register with ModuleRegistry (if available)
if addon.RegisterModule then
    addon:RegisterModule("versioncheck", VersionCheckModule,
        addon.L["Version Check"],
        addon.L["Broadcast and detect addon version updates across group members"])
end

-- ============================================================================
-- CONFIGURATION FUNCTIONS
-- ============================================================================

local function IsModuleEnabled()
    return addon:IsModuleEnabled("versioncheck")
end

-- ============================================================================
-- CONSTANTS
-- ============================================================================

-- Addon message prefix (max 16 chars for CHAT_MSG_ADDON)
local ADDON_PREFIX = "DUI_Version"

-- ============================================================================
-- STATE
-- ============================================================================

local eventFrame = nil
local hasNotifiedThisSession = false
local highestVersionSeen = nil
local lastBroadcastTime = 0
local BROADCAST_THROTTLE = 60 -- seconds between broadcasts
local CURRENT_VERSION = nil

-- ============================================================================
-- INTERNAL HELPERS
-- ============================================================================

-- Parse version string to comparable number.
-- Supports 1-, 2-, and 3-part versions:
--   "1.0.1" -> 1*10000 + 0*100 + 1   = 10001
--   "2.12"  -> 2*10000 + 12*100      = 21200
--   "2.9"   -> 2*10000 + 9*100       = 20900
--   "5"     -> 5*10000                = 50000
local function ParseVersion(versionStr)
    if not versionStr then
        return 0
    end
    local major, minor, patch = string.match(versionStr, "^(%d+)%.(%d+)%.(%d+)")
    if major and minor and patch then
        return tonumber(major) * 10000 + tonumber(minor) * 100 + tonumber(patch)
    end
    local major, minor = string.match(versionStr, "^(%d+)%.(%d+)")
    if major and minor then
        return tonumber(major) * 10000 + tonumber(minor) * 100
    end
    local single = string.match(versionStr, "^(%d+)")
    if single then
        return tonumber(single) * 10000
    end
    return 0
end

local function IsNewerVersion(v1, v2)
    return ParseVersion(v1) > ParseVersion(v2)
end

-- ============================================================================
-- COMMUNICATION
-- ============================================================================

local VALID_VERSION_CHANNELS = {
    GUILD = true,
    RAID = true,
    PARTY = true,
    OFFICER = true,
}

local function SendVersion(channel)
    if not CURRENT_VERSION then return end
    if not VALID_VERSION_CHANNELS[channel] then return end
    ChatThrottleLib:SendAddonMessage("NORMAL", ADDON_PREFIX, CURRENT_VERSION, channel)
end


local function BroadcastVersion()
    if not IsModuleEnabled() then return end

    local now = GetTime()
    if now - lastBroadcastTime < BROADCAST_THROTTLE then
        return
    end
    lastBroadcastTime = now

    if IsInGuild() then
        SendVersion("GUILD")
    end

    local numRaid = addon.GetNumRaidMembers()
    local numParty = addon.GetNumPartyMembers()

    if numRaid > 0 then
        SendVersion("RAID")
    elseif numParty > 0 then
        SendVersion("PARTY")
    end

    -- BATTLEGROUND is not a valid SendAddonMessage channel in MoP 5.4.8.
    -- Battleground players are already covered by the RAID send above.
end

-- ============================================================================
-- INCOMING MESSAGE HANDLER
-- ============================================================================

-- Validate a version string: must be "major.minor" or "major.minor.patch".
-- Lua 5.1 does not support quantifiers on parenthesized groups, so we use
-- two explicit pattern matches instead of one with a capture group + ?.
local function IsValidVersion(v)
    if not v or v == "" then return false end
    -- "major.minor.patch" (e.g. 2.6.1)
    if string.match(v, "^%d+%.%d+%.%d+$") then
        return true
    end
    -- "major.minor" (e.g. 2.6)
    if string.match(v, "^%d+%.%d+$") then
        return true
    end
    return false
end

local function OnAddonMessage(prefix, message, _channel, _sender)
    if not IsModuleEnabled() then return end

    if prefix ~= ADDON_PREFIX then
        return
    end

    local incomingVersion = message and string.gsub(message, "%s+", "") or ""

    -- Security: only accept "major.minor" or "major.minor.patch" — untrusted input
    if not IsValidVersion(incomingVersion) then
        return
    end

    -- Track highest version seen
    if not highestVersionSeen or IsNewerVersion(incomingVersion, highestVersionSeen) then
        highestVersionSeen = incomingVersion
    end

    -- Notify once per session if outdated
    if not hasNotifiedThisSession
        and CURRENT_VERSION
        and highestVersionSeen
        and IsNewerVersion(highestVersionSeen, CURRENT_VERSION)
    then
        hasNotifiedThisSession = true

        local url = "https://github.com/Bulbasaur-TwinStar/DragonUI/releases/tag/v" .. highestVersionSeen
        local link = "|cff00ccff|Hduiurl:" .. url .. "|h[" .. url .. "]|h|r"
        local msg = string.format(
            "|cff1785d1DragonUI|r: Update available! You have |cffFF6666v%s|r, latest seen is |cff66FF66v%s|r — %s",
            CURRENT_VERSION,
            highestVersionSeen,
            link
        )
        DEFAULT_CHAT_FRAME:AddMessage(msg)

        addon:Debug("VersionCheck: detected newer version v" .. highestVersionSeen)
    end
end

-- ============================================================================
-- EVENT SETUP
-- ============================================================================

local function SetupEvents()
    if not IsModuleEnabled() then return end

    if not eventFrame then
        eventFrame = CreateFrame("Frame", "DragonUI_VersionCheck", UIParent)
        eventFrame:SetScript("OnEvent", function(_frame, event, ...)
            if event == "CHAT_MSG_ADDON" then
                OnAddonMessage(...)
            elseif event == "PARTY_MEMBERS_CHANGED"
                or event == "RAID_ROSTER_UPDATE"
                or event == "GUILD_ROSTER_UPDATE"
            then
                -- Large guilds fire this constantly; BroadcastVersion carries the throttle.
                BroadcastVersion()
            end
        end)
    end

    eventFrame:RegisterEvent("CHAT_MSG_ADDON")
    eventFrame:RegisterEvent("PARTY_MEMBERS_CHANGED")
    eventFrame:RegisterEvent("RAID_ROSTER_UPDATE")
    eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")

    VersionCheckModule.applied = true
end

function VersionCheckModule:Apply()
    SetupEvents()
end

function VersionCheckModule:Restore()
    if eventFrame then
        eventFrame:UnregisterAllEvents()
    end
    self.applied = false
end

-- ============================================================================
-- BOOTSTRAP
-- ============================================================================

do
    -- Bootstrap on PLAYER_LOGIN: capture the current version and start listening
    local initFrame = CreateFrame("Frame", "DragonUI_VersionCheck_Init", UIParent)
    initFrame:RegisterEvent("PLAYER_LOGIN")
    initFrame:SetScript("OnEvent", function()
        initFrame:UnregisterAllEvents()

        CURRENT_VERSION = GetAddOnMetadata("DragonUI", "Version") or "0.0"
        highestVersionSeen = CURRENT_VERSION

        if IsModuleEnabled() then
            -- Print version on login (not on every PLAYER_ENTERING_WORLD)
            DEFAULT_CHAT_FRAME:AddMessage("|cff1785d1DragonUI|r: Version " .. (CURRENT_VERSION or "?"))
            SetupEvents()

            -- Initial broadcast shortly after login
            addon:After(5, BroadcastVersion)
            addon:Debug("VersionCheck: native system initialized, version " .. CURRENT_VERSION)
        end
    end)
end


-- Clickable URL handler (opens copy-paste dialog on click)
StaticPopupDialogs["DRAGONUI_COPY_URL"] = {
    text = "Stiskni Ctrl+C pro zkopirovani odkazu na aktualizaci DragonUI:",
    button1 = OKAY,
    hasEditBox = true,
    editBoxWidth = 350,
    OnShow = function(self, data)
        self.editBox:SetText(data or "")
        self.editBox:HighlightText()
        self.editBox:SetFocus()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

hooksecurefunc("SetItemRef", function(link)
    local url = link and link:match("^duiurl:(.+)$")
    if url then
        StaticPopup_Show("DRAGONUI_COPY_URL", nil, nil, url)
    end
end)

-- ============================================================================
-- EXPORTS
-- ============================================================================

addon.VersionCheck = {
    GetVersion = function() return CURRENT_VERSION end,
    GetHighestVersionSeen = function() return highestVersionSeen end,
}

-- ============================================================================
-- TARGET CLICK VERSION CHECK (WHISPER ON TARGET CHANGE)
-- ============================================================================
do
    local whisperedTargets = {}
    local suppressNotFoundUntil = 0

    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        if GetTime() < suppressNotFoundUntil and msg then
            if string.find(msg, "not found") or string.find(msg, "nenalezen") or string.find(msg, "is not playing") then
                return true
            end
        end
        return false
    end)

    local targetFrame = CreateFrame("Frame")
    targetFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
    targetFrame:SetScript("OnEvent", function()
        if not IsModuleEnabled() or not CURRENT_VERSION or CURRENT_VERSION == "0.0" then return end
        if not UnitExists("target") or not UnitIsPlayer("target") or UnitIsUnit("target", "player") then return end
        if UnitFactionGroup("target") ~= UnitFactionGroup("player") then return end

        local targetName = GetUnitName("target", true)
        if not targetName or whisperedTargets[targetName] then return end

        whisperedTargets[targetName] = true
        suppressNotFoundUntil = GetTime() + 1.5
        ChatThrottleLib:SendAddonMessage("BULK", ADDON_PREFIX, CURRENT_VERSION, "WHISPER", targetName)
    end)
end
