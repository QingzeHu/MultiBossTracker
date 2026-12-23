-- 每个 NPC 行只跟踪当前绑定的一个 GUID。实际光环优先，战斗日志只在没有实测时兜底。
local _, MBT = ...
local data, playerGUID
local rows = {}   -- [npcID] = { frameID, guid, slots, ... }，重建时旧定时器自然失效
local FIRST_READ, LAST_READ, CONFIRM_LOSS = 0.05, 0.15, 0.10

local function infoFor(spellID)
    local name = data and data.tDotAuras[spellID]
    return name and data.tSpellsInfos[name]
end

local function tracked(info)
    return info and info.sSlotName and (info.bEnabled or info.bPipTracked)
end

-- 经典服返回多值，另一套接口返回 AuraData。只接受本人施加的、有有效到期时间的减益。
local function readDebuff(unit, index)
    if UnitDebuff then
        local name, icon, count, _, duration, expiry, caster, _, _, id = UnitDebuff(unit, index, "PLAYER")
        return name, id, caster, duration, expiry, icon, count
    end
    local api = C_UnitAuras
    local a
    if api and api.GetDebuffDataByIndex then
        a = api.GetDebuffDataByIndex(unit, index)
    elseif api and api.GetAuraDataByIndex then
        a = api.GetAuraDataByIndex(unit, index, "HARMFUL")
    end
    if a then
        return a.name, a.spellId, a.sourceUnit, a.duration, a.expirationTime, a.icon, a.applications
    end
end

-- 传 ID 时命中即停；批量校准时一次扫描覆盖所有已启用的技能，避免每个图标各扫一遍。
local function scan(unit, wanted, anyRank)
    local family = anyRank and infoFor(wanted)
    local now = GetTime()
    local found
    if not wanted then found = {} end
    for i = 1, 255 do
        local name, id, caster, duration, expiry, icon, count = readDebuff(unit, i)
        if not name then break end
        if id and (id == wanted or (family and family == infoFor(id)) or (not wanted and tracked(infoFor(id))))
            and duration and duration > 0 and expiry and expiry > now
            and (caster == "player" or (caster and playerGUID and UnitGUID(caster) == playerGUID)) then
            local aura = {spellID=id, duration=duration, expirationTime=expiry, icon=icon, count=count}
            if wanted then return aura end
            found[id] = aura
        end
    end
    return found
end

function MBT.ReadPlayerAura(unit, spellID, anyRank)
    if unit and spellID then return scan(unit, spellID, anyRank) end
end

-- 诊断命令使用独立快照，不修改当前追踪状态。
function MBT.ReadTrackedAuras(unit)
    return unit and scan(unit) or {}
end

local function estimate(info)
    local base = info.iFinalDuration or info.iDuration or 0
    local haste = info.bAffectedByHaste and UnitSpellHaste and UnitSpellHaste("player") or 0
    return base / (1 + haste / 100)
end

local function unitFor(row)
    if row.unit and UnitGUID(row.unit) == row.guid then return row.unit end
    row.unit = MBT:FindUnitByGUID(row.guid)
    return row.unit
end

local function rememberRemoved(row, old, explicit)
    -- 估算值与游戏到期时间可不同。收到明确移除时同时记录时间，
    -- 只允许在移除之后新施加的光环或新的 APPLY / REFRESH 重新启用。
    row.removed[old.spellID] = {
        expiry=old.expirationTime,
        removedAt=explicit and old.sourceKind == "估算" and GetTime() or nil,
    }
end

local function remove(row, slotName, force, explicit)
    local old = row.slots[slotName]
    if not old then return end
    row.slots[slotName] = nil
    rememberRemoved(row, old, explicit)
    MBT:FireEvent("MultiBossTracker_DoTUpdate", "Remove", row.frameID, {
        sSpellName=old.sSpellName, sSlotName=slotName, bForceClear=force,
        spellID=old.spellID, targetGUID=row.guid, sourceKind=old.sourceKind,
    })
end

-- Add 是完整快照。层数、图标和冷却同时更新，避免只改角标、计时仍留在上一次。
local function publish(row, id, aura, count, isDose)
    local info = infoFor(id)
    if not tracked(info) then return end
    local key = info.sSlotName
    local old = row.slots[key]
    local same = old and old.spellID == id
    local now = GetTime()
    local duration, expiry, icon, kind
    if aura then
        duration, expiry, icon, kind = aura.duration, aura.expirationTime, aura.icon, "实测"
        count = count or aura.count
        -- DOSE 比光环缓存先到时，不让第一次补读又把刚更新的层数改回去。
        if same and not isDose and old.countUntil and now < old.countUntil then
            count = old.iStacks or 1
        end
    elseif same and old.expirationTime > now and (isDose or old.sourceKind == "实测") then
        -- 光环暂时不可读，保留已知的真实到期时间。单独叠层也不凭空续时。
        duration, expiry, icon, kind = old.duration, old.expirationTime, old.icon, old.sourceKind
        count = count or old.iStacks
    else
        duration = estimate(info)
        if duration <= 0 then return end
        expiry, kind = now + duration, "估算"
    end
    icon = icon or info.iIcon
    local stacks = count and count > 1 and count or nil
    if same and old.expirationTime == expiry and old.duration == duration and old.icon == icon
        and old.iStacks == stacks and old.sourceKind == kind and old.enabled == info.bEnabled then
        if aura then old.missing = nil end
        return
    end
    if old and not same then rememberRemoved(row, old, true) end
    if info.bRemoveFromOtherFrames and not same then
        for _, other in pairs(rows) do
            local slot = other.slots[key]
            if other ~= row and slot and slot.sSpellName == info.sName then remove(other, key, true) end
        end
    end
    local pkg = {
        sSpellName=info.sName, sSlotName=key, name=info.sName,
        spellID=id, targetGUID=row.guid, sourceKind=kind,
        duration=duration, expirationTime=expiry, icon=icon, iStacks=stacks,
        countUntil=same and old.countUntil or nil,
        iOrder=info.iOrder, iGlowAtStacks=info.iGlowAtStacks, enabled=info.bEnabled,
        iColorR=info.iColorR, iColorG=info.iColorG, iColorB=info.iColorB,
    }
    row.slots[key] = pkg
    MBT:FireEvent("MultiBossTracker_DoTUpdate", "Add", row.frameID, pkg)
end

local queue
local function reconcile(row, confirm)
    local unit = unitFor(row)
    if not unit or (UnitIsDead and UnitIsDead(unit)) then return end
    local found = scan(unit)
    for id, removed in pairs(row.removed) do
        local aura = found[id]
        if aura then
            if aura.expirationTime == removed.expiry or
                (removed.removedAt and aura.expirationTime - aura.duration <= removed.removedAt) then
                found[id] = nil
            else
                row.removed[id] = nil
            end
        end
    end
    -- 若引擎尚未清掉共槽的旧法术，优先维持已确认的当前法术。
    for id, aura in pairs(found) do
        local old = row.slots[infoFor(id).sSlotName]
        if not old or old.spellID == id or not found[old.spellID] then
            publish(row, id, aura)
        end
    end
    -- 无单位、尚未读到的估算值均不能被一次空扫描误清。实测光环消失则再核对一次。
    for key, slot in pairs(row.slots) do
        if found[slot.spellID] then
            slot.missing = nil
        elseif slot.sourceKind == "实测" then
            if confirm and slot.missing then
                remove(row, key)
            else
                slot.missing = true
                queue(row, CONFIRM_LOSS)
            end
        end
    end
end

-- 同一 GUID 的 UNIT_AURA、名牌和命中事件可合并。只在事件驱动下补读，不做常驻轮询。
queue = function(row, delay)
    if not row.guid then return end
    local due = GetTime() + delay
    if row.pending[delay] then
        -- 两个技能相隔不到 150ms：保留较早的检查，但也给后一个技能留够补读时间。
        if delay == LAST_READ then row.pending[delay] = due end
        return
    end
    row.pending[delay] = due
    local function run()
        if rows[row.npcID] ~= row or MBT:TrackedGUID(row.npcID) ~= row.guid then return end
        local latest, now = row.pending[delay], GetTime()
        if latest > due and latest > now then
            due = latest
            C_Timer.After(latest - now, run)
        else
            row.pending[delay] = nil
        end
        reconcile(row, delay == CONFIRM_LOSS)
    end
    C_Timer.After(delay, run)
end

local function retry(row)
    queue(row, FIRST_READ)
    queue(row, LAST_READ)
end

-- 命中、引导、雕文只是“可能刷新”的提示。没有对应活动法术绝不能给灰格或同槽别的技能续时。
local function checkTrigger(row, id, info)
    local refresh = info and info.tRefreshAura
    if not refresh then return end
    local now = GetTime()
    if row.triggered[id] and now - row.triggered[id] < 0.1 then return end
    for _, name in ipairs(refresh.tAuras) do
        local entry = data.tSpellsInfos[name]
        local active = entry and row.slots[entry.sSlotName]
        if active and active.sSpellName == name and active.expirationTime > now then
            row.triggered[id] = now
            retry(row)
            return
        end
    end
end

local function reset(npcID, frameID, guid)
    local row = {npcID=npcID, frameID=frameID, guid=guid, slots={}, removed={}, triggered={}, pending={}}
    rows[npcID] = row
    if guid and data and next(data.tDotAuras) then queue(row, FIRST_READ) end
    return row
end

local function bind(npcID, guid)
    if not MBT:AcceptGUID(npcID, guid) then return end
    local row = rows[npcID] -- 首次绑定可能同步发出 GUIDChanged，必须重新取行。
    if row and row.guid ~= guid then row = reset(npcID, row.frameID, guid) end
    return row
end

local function onCombatLog(_, sub, _, source, _, _, _, guid, _, _, _, id, _, _, _, count)
    if not guid or not id or not source or source ~= playerGUID then return end
    local trigger
    if sub == "SPELL_DAMAGE" or sub == "SPELL_ABSORBED" then
        trigger = data.tDamageInfos[data.tDamageTriggers[id]]
    elseif sub == "SPELL_PERIODIC_DAMAGE" then
        -- 吸取灵魂等引导的每一跳都有可能续时，不能假定每跳一定成功。
        trigger = infoFor(id)
    elseif sub == "SPELL_CAST_SUCCESS" then
        trigger = data.tCastInfos[data.tCastTriggers[id]]
    end
    if trigger and trigger.tRefreshAura then
        local row = rows[select(6, strsplit("-", guid))]
        if row and row.guid == guid then checkTrigger(row, id, trigger) end
        return
    end
    if sub ~= "SPELL_AURA_APPLIED" and sub ~= "SPELL_AURA_REFRESH" and sub ~= "SPELL_AURA_REMOVED"
        and sub ~= "SPELL_AURA_APPLIED_DOSE" and sub ~= "SPELL_AURA_REMOVED_DOSE" then
        return
    end
    local info = infoFor(id)
    if not info then return end
    local npcID = select(6, strsplit("-", guid))
    local row = rows[npcID]
    if not row then return end
    if sub == "SPELL_AURA_REMOVED" or sub == "SPELL_AURA_REMOVED_DOSE" then
        local old = row.slots[info.sSlotName]
        if row.guid ~= guid or not old or old.spellID ~= id then return end
        if sub == "SPELL_AURA_REMOVED" or count == 0 then
            remove(row, info.sSlotName, false, true)
            return
        end
    end
    row = bind(npcID, guid)
    if not row then return end
    checkTrigger(row, id, info)
    if not tracked(info) then return end
    local dose = sub == "SPELL_AURA_APPLIED_DOSE" or sub == "SPELL_AURA_REMOVED_DOSE"
    row.removed[id] = nil
    local aura = MBT.ReadPlayerAura(unitFor(row), id)
    local old = row.slots[info.sSlotName]
    publish(row, id, aura, dose and count or nil, dose)
    local current = row.slots[info.sSlotName]
    if dose and current then
        current.countUntil = count and (not aura or aura.count ~= count) and (GetTime() + LAST_READ) or nil
    end
    if not aura or (dose and aura.count ~= count) or (old and old.expirationTime == aura.expirationTime) then
        retry(row)
    end
end

-- 仅在当前槽真正到点时核对一次。刷新或换目标后，旧的截止时间不再有清除权限。
function MBT.ExpireDot(npcID, key, guid, spellID, expiry)
    local row = rows[npcID]
    local old = row and row.slots[key]
    if not old or guid ~= row.guid or spellID ~= old.spellID
        or expiry ~= old.expirationTime or expiry > GetTime() then return end
    reconcile(row, false)
    if row.slots[key] == old then remove(row, key) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("PLAYER_FOCUS_CHANGED")
frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then playerGUID = UnitGUID("player"); return end
    if not next(rows) or not data or not next(data.tDotAuras) then return end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        playerGUID = playerGUID or UnitGUID("player")
        return onCombatLog(CombatLogGetCurrentEventInfo())
    end
    if event == "PLAYER_TARGET_CHANGED" then unit = "target" end
    if event == "PLAYER_FOCUS_CHANGED" then unit = "focus" end
    local guid = unit and UnitGUID(unit)
    if not guid then return end
    local npcID = select(6, strsplit("-", guid))
    if not rows[npcID] or (UnitIsDead and UnitIsDead(unit)) then return end
    local row = bind(npcID, guid)
    if row then row.unit = unit; queue(row, FIRST_READ) end
end)

MBT:RegisterMDFEvent("MultiBossTracker_ClassData_Formatted", function(_, formatted)
    data, playerGUID = formatted, UnitGUID("player")
    for _, row in pairs(rows) do
        for key, slot in pairs(row.slots) do
            if not tracked(infoFor(slot.spellID)) then
                remove(row, key, true)
                row.removed[slot.spellID] = nil -- 用户隐藏不代表游戏已移除光环
            else
                local info = infoFor(slot.spellID)
                slot.iOrder = info.iOrder
                if slot.enabled ~= info.bEnabled then
                    slot.enabled = info.bEnabled
                    MBT:FireEvent("MultiBossTracker_DoTUpdate", "Add", row.frameID, slot)
                end
            end
        end
        if next(data.tDotAuras) then queue(row, FIRST_READ) end
    end
end)

MBT:RegisterMDFEvent("MultiBossTracker_ResetDots", function()
    for npcID, row in pairs(rows) do reset(npcID, row.frameID, row.guid) end
end)

MBT:RegisterMDFEvent("MultiBossTracker_ChangeZone", function(_, _, zone)
    local prior = rows
    rows = {}
    for _, frameID in ipairs(MBT.FRAME_IDS) do
        local npcID = zone and zone[frameID] and zone[frameID].sNPCID
        if npcID then
            local row = reset(npcID, frameID, MBT:TrackedGUID(npcID))
            local old = prior[npcID]
            if old and row.guid and old.guid == row.guid then
                -- 重排不会使单位失去光环。只迁移同一实例的状态，不沿用指向旧行的回调。
                row.slots, row.removed = old.slots, old.removed
            end
        end
    end
end)

MBT:RegisterMDFEvent("MultiBossTracker_RowsReady", function()
    local now = GetTime()
    for _, row in pairs(rows) do
        for _, slot in pairs(row.slots) do
            if slot.expirationTime > now then
                MBT:FireEvent("MultiBossTracker_DoTUpdate", "Add", row.frameID, slot)
            end
        end
    end
end)

MBT:RegisterMDFEvent("MultiBossTracker_GUIDChanged", function(_, npcID, _, guid)
    local row = rows[npcID]
    if row then reset(npcID, row.frameID, guid) end
end)

MBT:RegisterMDFEvent("MultiBossTracker_UnitSeen", function(_, npcID, unit, guid)
    local row = rows[npcID]
    if row and row.guid == guid and data and next(data.tDotAuras) then
        row.unit = unit
        queue(row, FIRST_READ)
    end
end)

MBT:RegisterMDFEvent("MultiBossTracker_UnitDied", function(_, npcID, guid)
    local row = rows[npcID]
    if row and (not guid or row.guid == guid) then reset(npcID, row.frameID) end
end)
