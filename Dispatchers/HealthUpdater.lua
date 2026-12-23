-- 共享单位索引。NPC ID 决定哪一行，GUID 决定这一行实际跟踪的实例。
local _, MBT = ...
local rows, dead, unconfirmed = {}, {}, {}
local byGUID, byNPC, validUntil = {}, {}, 0
local tokens = {"target", "focus", "mouseover", "pettarget"}
for i = 1, 5 do tokens[#tokens+1] = "boss"..i end
for i = 1, 60 do tokens[#tokens+1] = "nameplate"..i end
for _, group in ipairs({"party", "raid"}) do
    for i = 1, (group == "party" and 4 or 40) do
        tokens[#tokens+1] = group..i.."target"
        tokens[#tokens+1] = group.."pet"..i.."target"
        tokens[#tokens+1] = group..i.."pettarget"
    end
end

local function npcOf(guid)
    return guid and select(6, strsplit("-", guid)) or nil
end

-- 区域预扫必须能看见刚出现的目标，按优先级直接枚举，回调返回 true 即停止。
function MBT:ForEachUnit(callback)
    local seen = {}
    local function visit(unit)
        local guid = UnitGUID(unit)
        if guid and not seen[guid] and not dead[guid] then
            seen[guid] = true
            local npc = npcOf(guid)
            if npc and not UnitIsDead(unit) and callback(unit, guid, npc) then return true end
        end
    end
    for _, unit in ipairs(tokens) do
        if visit(unit) then return true end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if plate.namePlateUnitToken and visit(plate.namePlateUnitToken) then return true end
        end
    end
end

local function remember(unit, guid, npc)
    byGUID[guid] = unit
    byNPC[npc] = byNPC[npc] or guid
end

-- 同一轮中多个不可见候选也只扫一次；命中后仍校验 GUID，不能信任复用的姓名板编号。
local function index()
    local now = GetTime()
    if now < validUntil then return end
    wipe(byGUID)
    wipe(byNPC)
    MBT:ForEachUnit(remember)
    validUntil = now + 0.05
end

local function matches(unit, guid)
    return unit and UnitGUID(unit) == guid and not UnitIsDead(unit)
end

function MBT:FindUnitByGUID(guid)
    if not guid or dead[guid] then return end
    local row = rows[npcOf(guid)]
    if row and row.guid == guid and matches(row.unit, guid) then return row.unit end
    local unit = byGUID[guid]
    if matches(unit, guid) then return unit end
    if unit then validUntil = 0 end
    index()
    return byGUID[guid]
end

function MBT:TrackedGUID(npc)
    return rows[npc] and rows[npc].guid
end

function MBT:FindUnitByNPCID(npc)
    local guid = self:TrackedGUID(npc)
    if guid then return self:FindUnitByGUID(guid) end
    if not npc then return end
    index()
    guid = byNPC[npc]
    if guid and not matches(byGUID[guid], guid) then
        validUntil = 0
        index()
        guid = byNPC[npc]
    end
    return guid and byGUID[guid]
end

local function assign(npc, row, guid)
    local old = row.guid
    if old == guid then return end
    row.guid, row.unit, row.nextHealth, row.deadGUID = guid, nil, 0, nil
    unconfirmed[npc] = row.candidate and not guid or nil
    MBT:FireEvent("MultiBossTracker_GUIDChanged", npc, old, guid)
end

-- 血量、施法、DoT 共用首绑。没有 token 的战斗日志也可以确认身份；
-- 已选定后，其他同 ID 实例的随机事件不能抢走这一行。
function MBT:AcceptGUID(npc, guid)
    local row = rows[npc]
    if not row or not guid or dead[guid] then return false end
    if row.guid then return row.guid == guid end
    if npcOf(guid) ~= npc then return false end
    local target = UnitGUID("target")
    if target and npcOf(target) == npc and not dead[target] and not UnitIsDead("target") then
        assign(npc, row, target)
    else
        assign(npc, row, guid)
    end
    return row.guid == guid
end

local function healthInterval()
    return MBT.db.profile.fHealthUpdateInterval or 0.1
end

local function observe(unit, force, healthEvent)
    local guid = UnitGUID(unit)
    local npc = npcOf(guid)
    local row = rows[npc]
    if not row or UnitIsDead(unit) or not MBT:AcceptGUID(npc, guid) then return end
    local first = not row.unit
    if first or unit == "target" or not matches(row.unit, guid) then row.unit = unit end
    if first then MBT:FireEvent("MultiBossTracker_UnitSeen", npc, unit, guid) end
    local interval, now = healthInterval(), GetTime()
    if interval > 0 and (first or force or now >= row.nextHealth) then
        row.nextHealth = now + interval
        MBT:FireEvent("MultiBossTracker_UpdateHealth", npc, unit)
    elseif interval > 0 and healthEvent and not row.healthPending then
        -- 短时间连发只保留一次尾部更新。即使之后没有战斗日志也能显示最后的血量。
        row.healthPending = true
        C_Timer.After(row.nextHealth - now, function()
            row.healthPending = nil
            if rows[npc] ~= row or row.guid ~= guid or GetTime() < row.nextHealth then return end
            local current = MBT:FindUnitByGUID(guid)
            if current then observe(current, true) end
        end)
    end
end

local nextPoll = 0
local function refresh(force, release)
    nextPoll = GetTime() + healthInterval()
    for npc, row in pairs(rows) do
        local unit = MBT:FindUnitByNPCID(npc)
        if not unit and release and row.guid then
            assign(npc, row, nil)
            unit = MBT:FindUnitByNPCID(npc)
        end
        if unit then
            observe(unit, force)
        elseif row.unit then
            -- 暂时没有 token 不是死亡。战中保留 GUID 和最后血量，等同一只重新可见。
            row.unit = nil
            MBT:FireEvent("MultiBossTracker_UnitLost", npc, row.guid)
        end
    end
end

-- 单帧内的 /targetexact、施法、/targetlasttarget 只看最终目标，避免闪切清掉其他实例的状态。
local pending, preferTarget, releaseMissing
local function flush()
    local prefer, release = preferTarget, releaseMissing
    pending, preferTarget, releaseMissing = nil, nil, nil
    if not next(rows) then return end
    if prefer then
        local guid = UnitGUID("target")
        local npc = npcOf(guid)
        if rows[npc] and not dead[guid] and not UnitIsDead("target") then
            assign(npc, rows[npc], guid)
        end
    end
    refresh(false, release and not InCombatLockdown())
end

local function request(prefer, release)
    validUntil = 0
    if prefer then preferTarget = true end
    if release then releaseMissing = true end
    if pending then return end
    pending = true
    C_Timer.After(0, flush)
end

local function died(guid)
    local npc = npcOf(guid)
    local row = rows[npc]
    if not row or dead[guid] then return end
    dead[guid] = true
    validUntil = 0
    if row.guid ~= guid then return end
    row.guid, row.unit, row.deadGUID = nil, nil, guid
    MBT:FireEvent("MultiBossTracker_UnitDied", npc, guid)
    request() -- 同一行若还有存活的同类单位，下一帧可自动接替
end

MBT:RegisterMDFEvent("MultiBossTracker_ChangeZone", function(_, _, roster)
    local old = rows
    rows = {}
    wipe(unconfirmed)
    for _, fid in ipairs(MBT.FRAME_IDS) do
        local npc = roster and roster[fid] and roster[fid].sNPCID
        if npc then
            -- 即使框体顺序变化也保留已选实例，重新通知新框体当前血量。
            local guid = old[npc] and old[npc].guid
            rows[npc] = {guid=guid, nextHealth=0, candidate=roster[fid].bCandidate}
            if rows[npc].candidate and not guid then unconfirmed[npc] = true end
        end
    end
    if next(rows) then request() end
end)

-- 战中没有姓名板或队友目标时，候选嘉宾发起攻击或成为目标也足以确认其在场。
local function confirmCandidate(guid)
    if not guid or not guid:find("^Creature%-") then return end
    local npc = npcOf(guid)
    if unconfirmed[npc] then MBT:AcceptGUID(npc, guid) end
end

local fixed = {PLAYER_FOCUS_CHANGED="focus", UPDATE_MOUSEOVER_UNIT="mouseover"}
local frame = CreateFrame("Frame")
for _, e in ipairs({
    "COMBAT_LOG_EVENT_UNFILTERED", "RAID_TARGET_UPDATE", "UNIT_HEALTH", "UNIT_HEALTH_FREQUENT",
    "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_TARGET",
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
    "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
}) do frame:RegisterEvent(e) end

frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        wipe(dead)
        wipe(byGUID)
        wipe(byNPC)
        validUntil = 0
        for npc, row in pairs(rows) do
            -- 灭团后预留的七行可能完全没变，不依赖 ChangeZone 才能解除死亡状态。
            if row.deadGUID then
                local old = row.deadGUID
                row.deadGUID = nil
                unconfirmed[npc] = row.candidate or nil
                MBT:FireEvent("MultiBossTracker_GUIDChanged", npc, old, nil)
            elseif event == "PLAYER_ENTERING_WORLD" then
                assign(npc, row, nil)
            end
        end
        if next(rows) then request(true, true) end
        return
    end
    if not next(rows) then return end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, sub, _, source, _, _, _, dest = CombatLogGetCurrentEventInfo()
        if sub == "UNIT_DIED" or sub == "UNIT_DESTROYED" or sub == "UNIT_DISSIPATES" then
            died(dest)
        else
            if next(unconfirmed) then
                confirmCandidate(source)
                confirmCandidate(dest)
            end
            if GetTime() >= nextPoll and healthInterval() > 0 then refresh() end
        end
    elseif event == "UNIT_HEALTH" or event == "UNIT_HEALTH_FREQUENT" then
        if unit then
            if UnitIsDead(unit) then died(UnitGUID(unit)) else observe(unit, false, true) end
        end
    elseif event == "RAID_TARGET_UPDATE" then
        validUntil = 0
        refresh(true)
    elseif event == "PLAYER_TARGET_CHANGED" then
        request(true)
    elseif event == "NAME_PLATE_UNIT_REMOVED" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        request()
    else
        if event == "UNIT_TARGET" then
            if not unit or not (unit == "pet" or unit:match("^raid%d+$") or unit:match("^party%d+$")) then return end
            unit = unit.."target"
        end
        unit = fixed[event] or unit
        if unit then
            for _, row in pairs(rows) do
                if row.unit == unit and UnitGUID(unit) ~= row.guid then request(); break end
            end
            observe(unit)
        end
    end
end)
