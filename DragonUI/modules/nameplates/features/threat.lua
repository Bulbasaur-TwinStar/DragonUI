local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const

-- Nameplates threat: glow and aggro bar tint.

NP.threat = NP.threat or {}

function NP.threat.IsHostilePlateByColor(plateData)
    if not plateData then
        return false
    end
    -- Exclude friendly plates only.
    local reaction = NP.native_style.GetPlateReaction and NP.native_style.GetPlateReaction(plateData)
    if not reaction then
        return false
    end
    return reaction ~= "FRIENDLY"
end

function NP.threat.GetAggroStatus(threat)
    if not threat or not threat.GetVertexColor then
        return 0
    end
    if threat.IsShown and not threat:IsShown() then
        return 0
    end
    local r, g, _ = threat:GetVertexColor()
    if not r or r == 0 then
        return 0
    end
    if g and g < 0.5 then
        return 3
    end
    if g and g < 0.9 then
        return 2
    end
    return 1
end

-- Suppress in arena; native threat vs players is misleading.
function NP.threat.IsThreatSuppressedContext()
    return NP.module.inArena == true
end

-- With unit token: UnitDetailedThreatSituation; else native glow color buckets.
-- Memoize per tick; threat tint/glow/scan share unit resolution.
function NP.threat.ResolveAggroStatus(plateData)
    if not plateData then
        return 0
    end
    local tick = NP.module._engineFrame
    if tick and plateData._aggroStatusTick == tick then
        return plateData._aggroStatus
    end
    local status
    local unit = NP.identity and NP.identity.ResolvePlateCastUnit
        and NP.identity.ResolvePlateCastUnit(plateData)
    if unit and UnitExists(unit) and not UnitIsUnit(unit, "player") and UnitDetailedThreatSituation then
        local _, detailed = UnitDetailedThreatSituation("player", unit)
        if detailed ~= nil then
            status = detailed
        end
    end
    if status == nil then
        status = NP.threat.GetAggroStatus(plateData.threat)
    end
    if tick then
        plateData._aggroStatusTick = tick
        plateData._aggroStatus = status
    end
    return status
end

local function GetAutoRole()
    local cfg = NP.config.GetCfg()
    if cfg.autoThreatRole == true and GetSpecialization and GetSpecializationRole then
        local spec = GetSpecialization()
        if spec then
            return GetSpecializationRole(spec)
        end
    end
    return nil
end

function NP.threat.IsTankMode()
    if NP.config.GetCfg().neatBorder == true then return false end
    local role = GetAutoRole()
    if role ~= nil then
        return role == "TANK"
    end
    return NP.config.GetCfg().tankMode == true
end

-- Mutually exclusive with tankMode; tank wins if both are somehow true.
function NP.threat.IsDpsMode()
    if NP.config.GetCfg().neatBorder == true then return true end
    local role = GetAutoRole()
    if role ~= nil then
        return role ~= "TANK"
    end
    local cfg = NP.config.GetCfg()
    return cfg.dpsMode == true and cfg.tankMode ~= true
end

-- Tank "lost aggro" only when the hostile is already engaged (needs unit token).
local function GetThreatColor(k,f)
 local cfg=NP.config.GetCfg()
 local c=cfg and cfg[k]
 if c and c[1] and c[2] and c[3] then return c end
 return f
end

local function ResolveTankLostColor(plateData)
 local u=NP.identity and NP.identity.ResolvePlateCastUnit and NP.identity.ResolvePlateCastUnit(plateData)
 if u and UnitExists(u) and UnitAffectingCombat(u) then return GetThreatColor("aggroColorDanger",C.AGGRO_COLORS.tankLost) end
 return nil
end

local function ResolveAggroColor(plateData,status)
 local cS=GetThreatColor("aggroColorSafe",C.AGGRO_COLORS.dpsSafe)
 local cW=GetThreatColor("aggroColorWarn",C.AGGRO_COLORS.dpsWarning)
 local cD=GetThreatColor("aggroColorDanger",C.AGGRO_COLORS.dpsDanger)
 if NP.threat.IsDpsMode() then
  if status==3 then return cD elseif status>0 then return cW end
  return cS
 end
 if status<=0 then
  if NP.threat.IsTankMode() then return ResolveTankLostColor(plateData) end
  return nil
 end
 if NP.threat.IsTankMode() then
  if status==3 then return cS elseif status==2 then return cW end
  return nil
 end
 if status==3 then return cD elseif status==2 then return cW end
 return cW
end

-- Combat-only aggro bar tint; nil out of combat or with no threat status.
function NP.threat.GetAggroBarTint(plateData)
    if not NP.module.playerInCombat or NP.threat.IsThreatSuppressedContext() or not NP.threat.IsHostilePlateByColor(plateData) then return nil end
    local status = NP.threat.ResolveAggroStatus(plateData)
    local c = ResolveAggroColor(plateData, status)
    if not c then return nil end
    return c[1], c[2], c[3]
end

function NP.threat.ApplyThreatGlow(plateData)
    local cfg = NP.config.GetCfg()
    if cfg.threatGlow == false then
        if plateData.minaThreatTex then plateData.minaThreatTex:Hide() end
        return
    end
    local threat, glow, hp = plateData.threat, plateData.minaThreatTex, plateData.minaHp
    if not threat or not glow or not hp then return end
    if threat.SetTexCoord then threat:SetTexCoord(0, 0, 0, 0) end
    local inCombat = NP.module.playerInCombat and true or false
    if not inCombat or NP.threat.IsThreatSuppressedContext() or not NP.threat.IsHostilePlateByColor(plateData) then
        glow:Hide()
        return
    end
    local status = NP.threat.ResolveAggroStatus(plateData)
    local c = ResolveAggroColor(plateData, status)
    if c then glow:SetVertexColor(c[1], c[2], c[3], 0.75); glow:SetAlpha(plateData._lastAppliedVisualAlpha or 1.0); glow:Show() else glow:Hide() end
end

NP.widgets.Register("ThreatGlow", {
    Ensure = function(plateData) return plateData and plateData.minaThreatTex ~= nil end,
    Layout = function(plateData) return plateData and plateData.minaHp ~= nil end,
    Sync = function(plateData) NP.threat.ApplyThreatGlow(plateData) end,
    Hide = function(plateData)
        if plateData and plateData.minaThreatTex then plateData.minaThreatTex:Hide() end
    end,
})
