-- 施法条也要跟随当前实例。其他同 ID 单位的施法与打断不能串行。
local _, MBT = ...
local frames, casts = {}, {}

local function finish(npc, text)
    local active = casts[npc]
    if not active then return end
    casts[npc] = nil
    MBT:FireEvent("MultiBossTracker_CastEnded", frames[npc], {
        sSpellName=text, spellID=active.spellID, targetGUID=active.guid,
    })
end

local function spellInfo(id)
    if GetSpellInfo then
        local name, _, icon, ms = GetSpellInfo(id)
        return name, icon, ms
    end
    local spell = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
    if spell then return spell.name, spell.iconID, spell.castTime end
end

local function onLog(_, sub, _, source, sourceName, _, _, dest, _, _, _, id, _, _, interrupted)
    local interrupt = sub == "SPELL_INTERRUPT"
    if not interrupt and sub ~= "SPELL_CAST_START" and sub ~= "SPELL_CAST_FAILED"
        and sub ~= "SPELL_CAST_SUCCESS" then return end
    local guid = interrupt and dest or source
    local npc = guid and select(6, strsplit("-", guid))
    if not frames[npc] then return end
    if sub == "SPELL_CAST_START" then
        if not id or not MBT:AcceptGUID(npc, guid) then return end
        local name, icon, ms = spellInfo(id)
        if not name or not ms or ms <= 0 then return end
        casts[npc] = {guid=guid, spellID=id}
        MBT:FireEvent("MultiBossTracker_CastStarted", frames[npc], {
            sSpellName=name, icon=icon, spellID=id, targetGUID=guid,
            iDuration=ms/1000, iExpirationTime=GetTime()+ms/1000,
        })
    else
        local active = casts[npc]
        if not active or active.guid ~= guid then return end
        if interrupt then
            if not interrupted or interrupted == active.spellID then
                finish(npc, "Interrupted - "..(sourceName or "?"))
            end
        elseif not id or id == active.spellID then
            finish(npc, sub == "SPELL_CAST_FAILED" and "Failed" or "")
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:SetScript("OnEvent", function()
    if next(frames) and MBT.db.profile.bShowNPCCasts then onLog(CombatLogGetCurrentEventInfo()) end
end)

MBT:RegisterMDFEvent("MultiBossTracker_ChangeZone", function(_, _, roster)
    local old = frames
    frames = {}
    for _, fid in ipairs(MBT.FRAME_IDS) do
        local npc = roster and roster[fid] and roster[fid].sNPCID
        if npc then frames[npc] = fid end
    end
    for npc in pairs(casts) do
        if frames[npc] ~= old[npc] then casts[npc] = nil end
    end
end)

MBT:RegisterMDFEvent("MultiBossTracker_GUIDChanged", function(_, npc, old)
    if old then finish(npc, "") end
end)
MBT:RegisterMDFEvent("MultiBossTracker_UnitDied", function(_, npc)
    finish(npc, "")
end)
