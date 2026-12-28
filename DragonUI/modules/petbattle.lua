local addon = select(2, ...)
local _G = _G

local PetBattleFix = CreateFrame("Frame", "DragonUI_PetBattleFixFrame", WorldFrame)
local savedChildren = {}
local isHiddenForPetBattle = false
local checkTimer = 0

local IGNORED_FRAMES = {
    ["WorldFrame"] = true,
    ["UIParent"] = true,
    ["PetBattleFrame"] = true,
    ["WatchFrame"] = true,
    ["DragonUI_QuestTrackerFrame"] = true,
    ["ChatFrame1"] = true,
    ["ChatFrame2"] = true,
    ["ChatFrame3"] = true,
    ["ChatFrame4"] = true,
    ["ChatFrame5"] = true,
    ["ChatFrame6"] = true,
    ["ChatFrame7"] = true,
    ["ChatFrame1EditBox"] = true,
    ["GeneralDockManager"] = true,
    ["ChatFrameMenuButton"] = true,
    ["FriendsMicroButton"] = true,
    ["GameTooltip"] = true,
    ["UIErrorsFrame"] = true,
    ["StaticPopup1"] = true,
    ["StaticPopup2"] = true,
    ["GameMenuFrame"] = true,
    ["InterfaceOptionsFrame"] = true,
    ["VideoOptionsFrame"] = true,
    ["AudioOptionsFrame"] = true,
    ["KeyBindingFrame"] = true,
    ["MacroFrame"] = true,
    ["DropDownList1"] = true,
    ["DropDownList2"] = true
}

local function IsChatOrProtected(f)
    if not f then return true end
    local name = f.GetName and f:GetName()
    if name then
        if IGNORED_FRAMES[name] then return true end
        if name:match("^ChatFrame") or name:match("^PetBattle") or name:match("^StaticPopup") or name:match("AlertFrame") then
            return true
        end
    end
    return false
end

local function HideFrameTree(frame, depth)
    if not frame or depth > 4 or IsChatOrProtected(frame) then return end
    local isProt = frame.IsProtected and frame:IsProtected()
    if frame.GetAlpha and frame.SetAlpha then
        if not savedChildren[frame] then
            savedChildren[frame] = {
                alpha = frame:GetAlpha(),
                shown = frame.IsShown and frame:IsShown() or false,
                mouse = frame.IsMouseEnabled and frame:IsMouseEnabled() or false,
                protected = isProt
            }
        end
        if frame:GetAlpha() > 0 then
            frame:SetAlpha(0)
        end
        if not isProt and frame.EnableMouse and not InCombatLockdown() then
            pcall(frame.EnableMouse, frame, false)
        end
    end
    if frame.GetChildren then
        local kids = { frame:GetChildren() }
        for _, kid in ipairs(kids) do
            HideFrameTree(kid, depth + 1)
        end
    end
end

local EXTRA_ROOTS = {
    "pUiMainBar",
    "pUiMainBarArt",
    "pUiStanceBar",
    "pUiStanceHolder",
    "pUiMicroMenu",
    "pUiBagsBar",
    "pUiBagsHolder",
    "DragonUI_XPBar",
    "DragonUI_RepBar",
    "MainMenuExpBar",
    "ReputationWatchBar",
    "ReputationWatchStatusBar",
    "MultiBarBottomLeft",
    "MultiBarBottomRight",
    "MultiBarRight",
    "MultiBarLeft",
    "DragonUI_VehicleBarBackground",
    "DragonUI_VehicleBar"
}

local function EnforceHiddenState()
    if not isHiddenForPetBattle then return end

    local vehicleBg = _G["DragonUI_VehicleBarBackground"]
    if vehicleBg then
        vehicleBg:SetAlpha(0)
    end

    for _, child in ipairs({ UIParent:GetChildren() }) do
        HideFrameTree(child, 1)
    end
    for _, name in ipairs(EXTRA_ROOTS) do
        local f = _G[name]
        if f then HideFrameTree(f, 1) end
    end

    if _G.GameTooltip and _G.GameTooltip:IsShown() then
        local owner = _G.GameTooltip:GetOwner()
        if owner and savedChildren[owner] then
            _G.GameTooltip:Hide()
        end
    end
end

local function HideDragonUIForPetBattle()
    if isHiddenForPetBattle then return end
    isHiddenForPetBattle = true
    wipe(savedChildren)
    EnforceHiddenState()
end

local function RestoreDragonUIAfterPetBattle()
    if not isHiddenForPetBattle then return end
    if InCombatLockdown() then
        PetBattleFix:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    isHiddenForPetBattle = false

    for frame, state in pairs(savedChildren) do
        if frame and frame.SetAlpha then
            local name = frame.GetName and frame:GetName()
            local isProt = state.protected or (frame.IsProtected and frame:IsProtected())
            if name ~= "DragonUI_VehicleBarBackground" and name ~= "DragonUI_VehicleBar" then
                frame:SetAlpha(state.alpha or 1)
                if not isProt then
                    if state.shown and frame.Show then
                        pcall(frame.Show, frame)
                    end
                    if frame.EnableMouse and state.mouse then
                        pcall(frame.EnableMouse, frame, true)
                    end
                end
            end
        end
    end
    wipe(savedChildren)

    local function ForceShowEssentials()
        if isHiddenForPetBattle or InCombatLockdown() then return end

        local vehicleBg = _G["DragonUI_VehicleBarBackground"]
        if vehicleBg then
            vehicleBg:SetAlpha(1)
            if not (UnitHasVehicleUI and UnitHasVehicleUI("player")) then
                pcall(vehicleBg.Hide, vehicleBg)
            end
        end

        local essentials = {
            "PlayerFrame",
            "DragonUIUnitframeFrame",
            "MinimapCluster",
            "Minimap",
            "DragonUI_MinimapDecorationsBackdrop",
            "DragonUI_MinimapIconCollector",
            "DragonUI_MinimapSettingsButton",
            "DragonUI_QuestTrackerFrame",
            "WatchFrame",
            "DragonUI_WatchScrollFrame",
            "BuffFrame",
            "TemporaryEnchantFrame",
            "pUiMainBar",
            "pUiMainBarArt",
            "MultiBarBottomLeft",
            "MultiBarBottomRight",
            "MultiBarRight",
            "MultiBarLeft",
            "DragonUI_XPBar",
            "DragonUI_RepBar",
            "pUiMicroMenu",
            "pUiBagsBar",
            "pUiBagsHolder"
        }
        for _, name in ipairs(essentials) do
            local f = _G[name]
            if f then
                if f.SetAlpha then f:SetAlpha(1) end
                if f.Show then pcall(f.Show, f) end
            end
        end

        if _G.TwinGearMinimapButton and not (_G.TwinGearDB and _G.TwinGearDB.hideMinimap) then
            _G.TwinGearMinimapButton:SetAlpha(1)
            pcall(_G.TwinGearMinimapButton.Show, _G.TwinGearMinimapButton)
        end

        if _G.Recount and _G.Recount.MainWindow then
            local vis = not (_G.Recount.db and _G.Recount.db.profile and _G.Recount.db.profile.MainWindowVis == false)
            if vis then
                _G.Recount.MainWindow:SetAlpha(1)
                if _G.Recount.MainWindow.EnableMouse then pcall(_G.Recount.MainWindow.EnableMouse, _G.Recount.MainWindow, true) end
                pcall(_G.Recount.MainWindow.Show, _G.Recount.MainWindow)
                if _G.Recount.RefreshMainWindow then pcall(_G.Recount.RefreshMainWindow, _G.Recount) end
            end
        end

        for _, qname in ipairs({ "DragonUI_QuestTrackerFrame", "WatchFrame", "DragonUI_WatchScrollFrame", "WatchFrameLines", "WatchFrameHeader" }) do
            local qf = _G[qname]
            if qf then
                if qf.SetAlpha then qf:SetAlpha(1) end
                if qf.Show then pcall(qf.Show, qf) end
            end
        end

        if _G.MultiActionBar_Update then pcall(_G.MultiActionBar_Update) end
        if addon.RefreshMainbarsSystem then pcall(addon.RefreshMainbarsSystem) end
        if addon.RefreshMinimapSystem then pcall(addon.RefreshMinimapSystem) end
        if addon.RefreshBuffsSystem then pcall(addon.RefreshBuffsSystem) end
        if addon.RefreshQuestTracker then pcall(addon.RefreshQuestTracker) end
        if _G.WatchFrame_Update then pcall(_G.WatchFrame_Update) end

        for i = 2, 20 do
            local cf = _G["ChatFrame" .. i]
            local tab = _G["ChatFrame" .. i .. "Tab"]
            local winName = _G.GetChatWindowInfo and select(1, _G.GetChatWindowInfo(i)) or ""
            local tabText = tab and tab.GetText and tab:GetText() or ""
            local cfName = cf and cf.name or ""
            if cf and (cf.isTemporary or cf.chatType == "PET_BATTLE_COMBAT_LOG" or winName:find("Pet Battle") or cfName:find("Pet Battle") or tabText:find("Pet Battle")) then
                if _G.FCFDock_RemoveChatFrame and _G.GENERAL_CHAT_DOCK then pcall(_G.FCFDock_RemoveChatFrame, _G.GENERAL_CHAT_DOCK, cf) end
                if _G.FCF_Close then pcall(_G.FCF_Close, cf) end
                if cf.Hide then pcall(cf.Hide, cf) end
                if tab and tab.Hide then pcall(tab.Hide, tab) end
            end
        end
        if _G.FCFDock_SelectWindow and _G.GENERAL_CHAT_DOCK and _G.ChatFrame1 then
            pcall(_G.FCFDock_SelectWindow, _G.GENERAL_CHAT_DOCK, _G.ChatFrame1)
        end
        if _G.FCF_DockUpdate then pcall(_G.FCF_DockUpdate) end
    end

    ForceShowEssentials()
    if addon and addon.After then
        addon:After(0.25, ForceShowEssentials)
        addon:After(0.75, ForceShowEssentials)
        addon:After(1.50, ForceShowEssentials)
    end
end

function _G.DragonUI_TestPetBattle(enable)
    if enable then
        HideDragonUIForPetBattle()
        if _G.PetBattleFrame then
            pcall(_G.PetBattleFrame.Show, _G.PetBattleFrame)
            if _G.PetBattleFrame.ActiveAlly then _G.PetBattleFrame.ActiveAlly:Show() end
            if _G.PetBattleFrame.ActiveEnemy then _G.PetBattleFrame.ActiveEnemy:Show() end
            if _G.PetBattleFrame.TopVersus then _G.PetBattleFrame.TopVersus:Show() end
        end
    else
        if _G.PetBattleFrame and not (C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle()) then
            pcall(_G.PetBattleFrame.Hide, _G.PetBattleFrame)
        end
        RestoreDragonUIAfterPetBattle()
    end
end

local function UpdatePetBattleState()
    local inBattle = C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle()
    if inBattle then
        HideDragonUIForPetBattle()
    else
        RestoreDragonUIAfterPetBattle()
    end
end

local function IsPetBattleOwner(owner)
    while owner do
        if owner == _G.PetBattleFrame then return true end
        owner = owner.GetParent and owner:GetParent()
    end
    return false
end

if _G.GameTooltip and _G.GameTooltip.HookScript then
    _G.GameTooltip:HookScript("OnShow", function(self)
        if not isHiddenForPetBattle then return end
        local owner = self:GetOwner()
        if not IsPetBattleOwner(owner) then
            self:Hide()
        end
    end)
end

PetBattleFix:SetScript("OnUpdate", function(_, elapsed)
    if not isHiddenForPetBattle then return end
    for _, name in ipairs(EXTRA_ROOTS) do
        local f = _G[name]
        if f then
            if f.GetAlpha and f:GetAlpha() > 0 then f:SetAlpha(0) end
            local isProt = f.IsProtected and f:IsProtected()
            if not isProt and f.EnableMouse and not InCombatLockdown() then pcall(f.EnableMouse, f, false) end
        end
    end
    if _G.GameTooltip and _G.GameTooltip:IsShown() then
        local owner = _G.GameTooltip:GetOwner()
        if not IsPetBattleOwner(owner) then
            _G.GameTooltip:Hide()
        end
    end
    checkTimer = checkTimer + elapsed
    if checkTimer >= 0.05 then
        checkTimer = 0
        EnforceHiddenState()
    end
end)

PetBattleFix:RegisterEvent("PET_BATTLE_OPENING_START")
PetBattleFix:RegisterEvent("PET_BATTLE_OPENING_DONE")
PetBattleFix:RegisterEvent("PET_BATTLE_CLOSE")
PetBattleFix:RegisterEvent("PET_BATTLE_OVER")
PetBattleFix:RegisterEvent("PLAYER_ENTERING_WORLD")

PetBattleFix:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        UpdatePetBattleState()
        return
    end
    UpdatePetBattleState()
    if event == "PLAYER_ENTERING_WORLD" and addon and addon.After then
        addon:After(0.5, function()
            if isHiddenForPetBattle then return end
            for i = 2, 20 do
                local cf = _G["ChatFrame" .. i]
                local tab = _G["ChatFrame" .. i .. "Tab"]
                local tabText = tab and tab.GetText and tab:GetText() or ""
                local cfName = cf and cf.name or ""
                if cf and (cf.chatType == "PET_BATTLE_COMBAT_LOG" or cfName:find("Pet Battle") or tabText:find("Pet Battle")) then
                    if _G.FCF_Close then pcall(_G.FCF_Close, cf) end
                    if tab and tab.Hide then pcall(tab.Hide, tab) end
                end
            end
            if _G.FCFDock_SelectWindow and _G.GENERAL_CHAT_DOCK and _G.ChatFrame1 then
                pcall(_G.FCFDock_SelectWindow, _G.GENERAL_CHAT_DOCK, _G.ChatFrame1)
            end
            if _G.FCF_DockUpdate then pcall(_G.FCF_DockUpdate) end
        end)
    end
end)

-- Anchor Blizzard MicroButton tutorial alerts (e.g. CompanionsMicroButtonAlert) above their moved DragonUI MicroMenu icons
do
    local ALERT_TARGETS = {
        ["CompanionsMicroButtonAlert"] = "CompanionsMicroButton",
        ["TalentMicroButtonAlert"] = "TalentMicroButton",
        ["EJMicroButtonAlert"] = "EJMicroButton"
    }

    local function ReanchorMicroAlerts()
        for alertName, btnName in pairs(ALERT_TARGETS) do
            local alert = _G[alertName]
            local btn = _G[btnName]
            if alert and btn and alert.ClearAllPoints and alert.SetPoint then
                alert:ClearAllPoints()
                alert:SetPoint("BOTTOM", btn, "TOP", 0, 12)
            end
        end
    end

    if _G.MainMenuMicroButton_ShowAlert then
        hooksecurefunc("MainMenuMicroButton_ShowAlert", function(alert)
            if not alert then return end
            local name = alert.GetName and alert:GetName()
            local btnName = name and ALERT_TARGETS[name]
            local btn = btnName and _G[btnName]
            if btn then
                alert:ClearAllPoints()
                alert:SetPoint("BOTTOM", btn, "TOP", 0, 12)
            else
                ReanchorMicroAlerts()
            end
        end)
    end

    for alertName, btnName in pairs(ALERT_TARGETS) do
        local alert = _G[alertName]
        local btn = _G[btnName]
        if alert and btn and alert.HookScript then
            alert:HookScript("OnShow", function(self)
                self:ClearAllPoints()
                self:SetPoint("BOTTOM", btn, "TOP", 0, 12)
            end)
        end
    end
end
