-- Zone dispatcher. Only publish slot changes out of combat. A publication resets
-- every health bar, DoT and secure macro, so a repeated scan must be a no-op.
local _, MBT = ...
local letters = MBT.FRAME_IDS
local zones = {}
local mainZone, subZone, zoneKey, zoneData, encounters
local current, bound, boundZone, boundRows = 0, 0
local progress, inEncounter, selected = 0, false, false
local npcEncounter, completed = {}, {}
local present, order = {}, 0
local names = {}
MBT.observedNames = names
local scanTicket, scanPending = 0, false

local function RebuildLocalizedZones()
    wipe(zones)
    for _, section in pairs(MBT.zonesSections) do
        for key, value in pairs(MBT.LocalizeTable(section.tZones)) do
            if key ~= "bLocalized" then zones[key] = value end
        end
    end
    MBT.localizedZones = zones
end

-- The same fight can have two IDs. LocalizeTable copies the aliases, so use
-- the smallest ID for identical NPCs instead of table identity or pairs order.
local function IndexRoster(id, roster)
    for _, slot in pairs(roster) do
        if type(slot) == "table" and slot.sNPCID then
            local npc = slot.sNPCID
            if not npcEncounter[npc] or id < npcEncounter[npc] then npcEncounter[npc] = id end
        end
    end
end

local function Canonical(id)
    local fight = encounters and encounters[id]
    return fight and fight.A and npcEncounter[fight.A.sNPCID] or id
end

local function CancelScans()
    scanTicket, scanPending = scanTicket + 1, false
end

local function ResetRoster()
    wipe(present)
    order = 0
    CancelScans()
end

local function ResolveZone(reset)
    local main, sub = GetZoneText() or "", GetSubZoneText() or ""
    local key = (sub ~= "" and zones[sub] and sub) or (zones[main] and main)
                or (sub ~= "" and sub) or main
    local moved = sub ~= subZone
    if reset or main ~= mainZone then
        progress = 0
        wipe(completed)
        wipe(names)
        reset = true
    end
    if reset or key ~= zoneKey or zones[key] ~= zoneData then
        ResetRoster()
        wipe(npcEncounter)
        inEncounter = false
        selected = false
        mainZone, zoneKey, zoneData = main, key, zones[key]
        encounters = zoneData and zoneData.Encounters
        current = 0
        if encounters then
            for id, fight in pairs(encounters) do
                if type(fight) == "table" then IndexRoster(id, fight) end
            end
            current = (key == main and encounters[progress] and progress) or encounters.iStartingFight or 0
        elseif zoneData then
            IndexRoster(0, zoneData)
        end
        moved = true
    end
    subZone = sub
    local hints = zoneData and zoneData.tSubZoneEncounters
    local hint = hints and hints[sub]
    if moved and not inEncounter and hint and not completed[hint] then
        current, selected = hint, true
    end
    if zoneKey == mainZone then progress = current end
    return moved
end

local function HandleEncounter(event, id, _, _, _, success)
    if not encounters or not encounters[id] then
        -- 歌剧院等独立子区有自己的静态表，离开子区时仍要恢复主区进度。
        local parent = zones[mainZone]
        local chain = parent and parent.Encounters
        if event == "ENCOUNTER_END" and success == 1 and chain and chain[id] then
            progress = chain[id].iNextEncounter or id
        end
        return
    end
    inEncounter = event == "ENCOUNTER_START"
    selected = true
    current = id
    if inEncounter then
        completed[Canonical(id)] = nil
    else
        -- 灭团也重新验证在场名单。保留本次进本的实测名字供下一次预绑。
        ResetRoster()
        if success == 1 then
            completed[Canonical(id)] = true
            current = encounters[id].iNextEncounter or id
        end
    end
    if zoneKey == mainZone then progress = current end
end

-- 只接受当前区域中已配置的活 NPC。宏里不使用客户端的临时占位名。
local function Observe(unit, guid, npc)
    if not npc then
        guid = UnitGUID(unit)
        npc = guid and select(6, strsplit("-", guid))
    end
    local id = npcEncounter[npc]
    if not id or completed[id] or UnitIsDead(unit) then return end
    local name = UnitName(unit)
    local changed = false
    if name and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT
       and name ~= "?" and not name:find("[%c|%[%];]") and names[npc] ~= name then
        names[npc] = name
        changed = true
    end
    if not InCombatLockdown() and not present[npc] then
        order = order + 1
        present[npc] = order
        changed = true
    end
    return id, changed
end

local function IsIndirect(unit)
    return unit == "pettarget" or unit:match("^raid") or unit:match("^party")
end

local function SelectEncounter(id, indirect)
    -- 团员可能还留着前一个房间的目标。仅当本地没有任何依据时，
    -- 才允许团员/宠物目标将默认起点切换到其他战斗。
    if not id or inEncounter or (indirect and selected) then return false end
    selected = true
    if id == Canonical(current) then return false end
    current = id
    if zoneKey == mainZone then progress = current end
    return true
end

-- 一次扫描至多切一次房间。进区时优先用玩家的目标修正默认起点，
-- 补扫时保持已有的可见阵容，避免不同团员目标引起反复跳转。
local function ScanUnits(keepEncounter, preferTarget)
    local best, target, foundCurrent, indirect, conflicting
    MBT:ForEachUnit(function(unit, guid, npc)
        local id = Observe(unit, guid, npc)
        if not id then return end
        if IsIndirect(unit) then
            if indirect and indirect ~= id then conflicting = true end
            indirect = id
            return
        end
        if id == Canonical(current) then foundCurrent = true end
        if unit == "target" then target = id end
        best = best or id
    end)
    -- 在宴会厅刚进门时，旧焦点可能仍指向马厩。仅新事件可覆盖房间提示。
    local hints = zoneData.tSubZoneEncounters
    if keepEncounter or (hints and hints[subZone] == Canonical(current)) then return end
    if preferTarget and target then SelectEncounter(target)
    elseif foundCurrent then selected = true
    elseif best then SelectEncounter(target or best)
    elseif not conflicting then SelectEncounter(indirect, true) end
end

-- 莫罗斯、玛拉卡斯：固定 A，候选按数据表顺序预绑。恰好识别出四个
-- 不同随从时才压缩。少于预期或信息冲突时，宁可保留未证实的候选。
local function BuildRoster(fight)
    if not fight then return nil end
    local out, hidden = {}, MBT.db.profile.hiddenNPCs
    local function add(key, slot, candidate)
        local npc = slot.sNPCID
        if hidden and hidden[npc] then return end
        if candidate or (names[npc] and names[npc] ~= slot.sTarName) then
            local copy = {}
            for k, v in pairs(slot) do copy[k] = v end
            copy.sTarName = names[npc] or slot.sTarName
            copy.bCandidate = candidate or nil
            slot = copy
        end
        out[key] = slot
    end
    if fight.iExpectedAdds then
        local count, index = 0, 1
        for i = 2, #letters do
            local slot = fight[letters[i]]
            if slot and present[slot.sNPCID] then count = count + 1 end
        end
        add("A", fight.A)
        for i = 2, #letters do
            local slot = fight[letters[i]]
            if slot and (count ~= fight.iExpectedAdds or present[slot.sNPCID]) then
                index = index + 1
                add(letters[index], slot, not present[slot.sNPCID])
            end
        end
    elseif fight.bDynamicRoster then
        -- 阵营冠军可有 14 个候选，继续按发现顺序分配。疯狂之缘同理。
        local seen = {}
        for _, slot in pairs(fight) do
            if type(slot) == "table" and present[slot.sNPCID] then seen[#seen + 1] = slot end
        end
        table.sort(seen, function(a,b) return present[a.sNPCID] < present[b.sNPCID] end)
        for i = 1, math.min(#seen, #letters) do add(letters[i], seen[i]) end
    else
        for _, key in ipairs(letters) do
            if fight[key] then add(key, fight[key]) end
        end
    end
    return out
end

local function SameRows(a, b)
    if not a or not b then return a == b end
    for _, key in ipairs(letters) do
        local x, y = a[key], b[key]
        if x ~= y and (not x or not y or x.sNPCID ~= y.sNPCID
            or x.sTarName ~= y.sTarName or x.bCandidate ~= y.bCandidate) then return false end
    end
    return true
end

local function Publish()
    if InCombatLockdown() then return end
    local fight = zoneData
    if encounters then fight = encounters[current] end
    local rows = BuildRoster(fight)
    bound = current
    if boundZone == zoneKey and SameRows(rows, boundRows) then return end
    boundZone, boundRows = zoneKey, rows
    MBT:FireEvent("MultiBossTracker_ChangeZone", zoneKey, rows)
end

-- 进房间/脱战时补查已有的 unit token。短时间内的事件合并为一组，
-- 世界切换或战斗结束时旧任务失效，不常驻轮询。
local function RequestScans(keepEncounter)
    if scanPending or not zoneData or InCombatLockdown() then return end
    scanPending = true
    local ticket = scanTicket
    local function check(last)
        if ticket ~= scanTicket then return end
        if last then scanPending = false end
        if InCombatLockdown() then return end
        ScanUnits(keepEncounter)
        Publish()
    end
    C_Timer.After(0.2, function() check(false) end)
    C_Timer.After(1, function() check(true) end)
end

local unitsByEvent = {
    UPDATE_MOUSEOVER_UNIT = "mouseover",
    PLAYER_TARGET_CHANGED = "target",
    PLAYER_FOCUS_CHANGED = "focus",
}
local function Tick(event, ...)
    if not MBT.db then return end
    if MBT.db.profile.tDebug.bDebug then print("|cFF66CCFFMDF|r Zone:", event, ...) end
    if not next(zones) then RebuildLocalizedZones() end

    local unit = unitsByEvent[event]
    if event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_NAME_UPDATE" then unit = ... end
    if event == "UNIT_TARGET" then
        if InCombatLockdown() or not zoneData then return end
        local source = ...
        if not source or not (source:match("^raid%d+$") or source:match("^party%d+$") or source == "pet") then return end
        unit = source .. "target"
    end
    if unit then
        if not zoneData then return end
        local id, changed = Observe(unit)
        if not id or InCombatLockdown() then return end
        local switched = SelectEncounter(id, IsIndirect(unit))
        if switched or changed then
            -- 首次发现时立即补齐已有名牌，避免仅等定时器而错过进战窗口。
            if switched or not scanPending then ScanUnits(true) end
            Publish()
            RequestScans(true)
        end
        return
    end

    local moved = ResolveZone(event == "PLAYER_ENTERING_WORLD")
    local keep = event == "ENCOUNTER_END"
    if event == "ENCOUNTER_START" or event == "ENCOUNTER_END" then
        HandleEncounter(event, ...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- 服务器给出的遭遇战优先于开战前遗留的目标或焦点。
        keep = inEncounter or current ~= bound
        inEncounter = false
        CancelScans()
    end
    if InCombatLockdown() then return end
    if zoneData then
        ScanUnits(keep, moved)
        RequestScans(keep)
    end
    Publish()
end

function MBT.GetCurrentEncounter() return current end
function MBT.GetBoundEncounter() return bound end
function MBT.GetPendingEncounter()
    if current ~= 0 and (boundZone ~= zoneKey or Canonical(current) ~= Canonical(bound)) then
        return current
    end
end

MBT:RegisterMDFEvent("MultiBossTracker_ZonesData_Section", function()
    RebuildLocalizedZones()
    Tick("MultiBossTracker_ZoneData_LateInit")
end)
MBT:RegisterMDFEvent("STATUS", function() Tick("STATUS") end)
MBT:RegisterMDFEvent("MultiBossTracker_ZoneData_LateInit", function() Tick("MultiBossTracker_ZoneData_LateInit") end)
MBT:RegisterMDFEvent("MultiBossTracker_UpdateHealth", function(_, npcID, unit)
    -- 仅在战斗中收集实测名字。脱战后统一重绑，避免刷新血条时同步重入。
    if InCombatLockdown() and npcEncounter[npcID] and names[npcID] ~= UnitName(unit) then
        Observe(unit)
    end
end)

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS",
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END",
    "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED",
    "PLAYER_FOCUS_CHANGED", "UNIT_TARGET", "UNIT_NAME_UPDATE",
}) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event, ...) Tick(event, ...) end)
