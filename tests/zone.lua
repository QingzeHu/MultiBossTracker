-- Run inside MultiBossTracker/ using Lua 5.1. Mock tokens and combat lockdown, not macro execution.
local mbt, timers, units, names, dead = {}, {}, {}, {}, {}
local main, sub, locked, now = "卡拉赞", "", false, 0
local changes, scans, data = 0, 0
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strsplit(delim, s)
    local out = {}
    for item in s:gmatch("[^"..delim.."]+") do out[#out + 1] = item end
    return unpack(out)
end
function UnitClass() return "术士", "WARLOCK" end
function UnitFactionGroup() return "Horde" end
function UnitExists(u) return units[u] ~= nil end
function UnitGUID(u) return units[u] and "Creature-0-1-532-1-"..units[u].."-1" end
function UnitIsDead(u) return dead[u] end
function UnitName(u) return names[units[u]] end
function GetZoneText() return main end
function GetSubZoneText() return sub end
function InCombatLockdown() return locked end
function GetTime() return now end
function geterrorhandler() return error end
function LibStub() return {NewAddon = function() return {} end} end
local frames = {}
function CreateFrame()
    local f = {events = {}}
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(k, fn) self[k] = fn end
    frames[#frames + 1] = f
    return f
end
C_Timer = {After = function(delay, fn) timers[#timers + 1] = {now + delay, fn} end}
local function drain()
    local n = 0
    while #timers > 0 do
        n = n + 1
        assert(n < 80, "unbounded timer rescan")
        table.sort(timers, function(a,b) return a[1] < b[1] end)
        local timer = table.remove(timers, 1)
        now = math.max(now, timer[1])
        timer[2]()
    end
end
local function send(e, ...)
    for _, f in ipairs(frames) do if f.events[e] then f:OnEvent(e, ...) end end
end
local function loadmod(p) assert(loadfile(p..".lua"))("MultiBossTracker", mbt) end
loadmod("Locale/Locale")
loadmod("Locale/zhCN")
loadmod("Core")
mbt.db = mbt.defaults
function mbt:ForEachUnit(fn)
    scans = scans + 1
    for u, id in pairs(units) do
        if fn(u, UnitGUID(u), id) then return end
    end
end
for i=1,7 do loadmod("Data/Zones/T"..i) end
loadmod("Dispatchers/ZoneDispatcher")
mbt:RegisterMDFEvent("MultiBossTracker_ChangeZone", function(_, _, slots)
    assert(not locked, "changed secure slots during combat")
    changes, data = changes + 1, slots
end)
local function enter(z, s, tokens)
    main, sub, locked = z, s or "", false
    units = tokens or {}
    wipe(dead)
    send("PLAYER_ENTERING_WORLD")
    drain()
end
local function expect(count, first, candidates)
    local n, gray = 0, 0
    for _, k in ipairs(mbt.FRAME_IDS) do
        if data and data[k] then
            n = n + 1
            if data[k].bCandidate then gray = gray + 1 end
        end
    end
    assert(n == count, ("expected %d rows, got %d"):format(count, n))
    assert(not first or (data.A.sNPCID == first and not data.A.bCandidate), "wrong fixed A")
    assert(gray == (candidates or 0), "wrong count of candidates: "..gray)
end
local function see(unit, id, event)
    units[unit] = id
    send(event or "NAME_PLATE_UNIT_ADDED", unit)
end
mbt:FireEvent("STATUS")
drain()
expect(3, "16151")
send("ENCOUNTER_END", 2444, nil, 0, 25, 1)
drain()
expect(7, "15687", 6)
assert(mbt.GetBoundEncounter() == 653)
enter("卡拉赞", "宴会厅")
expect(7, "15687", 6)
assert(data.B.sNPCID == "19875")
local base = mbt.localizedZones[main].Encounters[653].B
local defaultName = base.sTarName
names["19875"] = "模拟·名字"
see("target", "19875", "PLAYER_TARGET_CHANGED")
expect(7, "15687", 5)
assert(mbt.observedNames["19875"] == names["19875"])
assert(data.B.sTarName == names["19875"] and base.sTarName == defaultName and not base.bCandidate)
local before = changes
local scan0 = scans
for i=1,100 do
    see("nameplate1", "19875")
    send("PLAYER_TARGET_CHANGED")
end
drain()
assert(changes == before and scans - scan0 <= 4, "duplicate scans or repeated broadcasts")
locked = true
send("ENCOUNTER_START", 2445)
see("nameplate2", "19872")
names["19874"] = "拉弗·测试"
see("nameplate3", "19874")
see("nameplate4", "17007")
drain()
assert(mbt.observedNames["19874"] == names["19874"])
assert(mbt.GetCurrentEncounter() == 2445 and not mbt.GetPendingEncounter())
assert(changes == before and data.C.sTarName ~= names["19874"])
send("ENCOUNTER_END", 2445, nil, 0, 25, 0)
locked = false
send("PLAYER_REGEN_ENABLED")
drain()
expect(5, "15687")
assert(data.C.sTarName == names["19874"])
before = changes
wipe(units)
send("PLAYER_TARGET_CHANGED")
send("ZONE_CHANGED")
mbt:FireEvent("MultiBossTracker_ZoneData_LateInit")
drain()
assert(before == changes, "losing nameplates must not unbind known guests")
send("ENCOUNTER_END", 653, nil, 0, 25, 0)
drain()
expect(7, "15687", 6)
assert(data.C.sTarName == names["19874"])
send("ENCOUNTER_END", 653, nil, 0, 25, 1)
see("nameplate2", "19872")
send("ZONE_CHANGED")
drain()
expect(1, "16457")
-- An old focus left on the stables must not undo the automatic room hint.
enter("卡拉赞", "宴会厅", {focus="16151"})
expect(7, "15687", 6)
units.raid6target = "16457"
send("UNIT_TARGET", "raid6")
drain()
expect(7, "15687", 6)
-- An explicit switch is still allowed after the hint.
see("target", "16457", "PLAYER_TARGET_CHANGED")
expect(1, "16457")
wipe(units)
units.raid8target = "19875"
send("UNIT_TARGET", "raid8")
send("ZONE_CHANGED")
drain()
expect(1, "16457")
-- An existing local plate must win over a group target even if it matches the default first boss.
enter("卡拉赞", "", {raid4target="16151",nameplate1="19875"})
expect(7, "15687", 5)
enter("卡拉赞", "", {focus="19874",target="17007",raid7target="19873",nameplate20="19876"})
expect(5, "15687")
assert(data.B.sNPCID == "19874" and data.E.sNPCID == "19873")
mbt.db.profile.hiddenNPCs["19874"] = true
mbt:FireEvent("MultiBossTracker_ZoneData_LateInit")
expect(4, "15687")
wipe(mbt.db.profile.hiddenNPCs)
mbt:FireEvent("MultiBossTracker_ZoneData_LateInit")
expect(5, "15687")
enter("卡拉赞")
expect(3, "16151")
assert(not mbt.observedNames["19874"], "world re-entry must clear last lockout")
units.target = "16151"
locked = true
send("ENCOUNTER_START", 653)
assert(mbt.GetCurrentEncounter() == 653 and mbt.GetBoundEncounter() == 652 and mbt.GetPendingEncounter() == 653)
locked = false
send("PLAYER_REGEN_ENABLED")
assert(mbt.GetBoundEncounter() == 653 and not mbt.GetPendingEncounter())
expect(7, "15687", 6)
drain()
expect(7, "15687", 6)
-- Re-loading into the banquet room with a guest targeted must beat a stray old plate.
enter("卡拉赞", "", {target="19872",nameplate2="16151"})
expect(7, "15687", 5)
names["19872"] = "卡翠欧娜·实测"
send("UNIT_NAME_UPDATE", "target")
assert(data.D.sTarName == names["19872"], "late UnitName must repair macros before pull")
names["19872"] = nil
-- No new events for the other three tokens. Pick all of them up on the first matching plate.
enter("卡拉赞")
units = {raid1target="19874",focus="19872",nameplate1="17007"}
see("nameplate3", "19873")
expect(5, "15687")
-- Combat health events may report better names, but only the post-combat macro may use them.
names["19873"] = "测试用昵称"
locked = true
mbt:FireEvent("MultiBossTracker_UpdateHealth", "19873", "nameplate3")
assert(mbt.observedNames["19873"] == names["19873"] and data.E.sTarName ~= names["19873"])
locked = false
send("PLAYER_REGEN_ENABLED")
assert(data.E.sTarName == names["19873"])
names["19873"] = "/clear\n/target 错误的名字"
send("NAME_PLATE_UNIT_ADDED", "nameplate3")
assert(data.E.sTarName == "测试用昵称")
names["19873"] = nil
see("nameplate4", "19876")
expect(7, "15687", 1)
-- Stale delayed callbacks after zoning must not broadcast the old roster.
main, sub = "祖阿曼", ""
units = {raid9target="24247"}
send("ZONE_CHANGED_NEW_AREA")
drain()
expect(9, "24239", 7)
see("target", "24240", "PLAYER_TARGET_CHANGED")
see("nameplate1", "24242")
see("nameplate2", "24246")
expect(5, "24239")
assert(not mbt.observedNames["19874"])
enter("格鲁尔的巢穴")
expect(5, "18831")
send("ENCOUNTER_END", 2455, nil, 0, 25, 1)
expect(1, "19044")
enter("卡拉赞", "歌剧院")
expect(9, "17521")
send("ENCOUNTER_END", 2447, nil, 0, 25, 1)
sub = ""
send("ZONE_CHANGED")
drain()
expect(2, "15691")
enter("十字军的试炼")
send("ENCOUNTER_START", 637)
expect(0)
see("nameplate1","34468")
see("nameplate2","34463")
expect(2, "34468")
assert(data.B.sClass == "SHAMAN")
enter("祖尔格拉布","疯狂之缘",{target="15085"})
expect(1, "15085")
enter("毒蛇神殿")
assert(not data)
see("target", "21216", "PLAYER_TARGET_CHANGED")
expect(1, "21216")
enter("另一座塔","宴会厅")
assert(not data)
-- Plates already present only after the zone event, with no ADD callback.
main, sub = "卡拉赞", ""
send("ZONE_CHANGED_NEW_AREA")
units = {nameplate4="19875",raid1target="19872",nameplate6="19874",pettarget="19873"}
drain()
expect(5, "15687")
enter("卡拉赞")
dead.nameplate1 = true
see("nameplate1", "19874")
expect(3, "16151")
units.raid9target = "19875"
send("UNIT_TARGET", "raid9")
expect(7, "15687", 5)
-- Every 4-of-6 selection and discovery order with either encounter numbering.
local choices = {"19875", "19874", "19872", "17007", "19876", "19873"}
local count, macros = 0, 0
-- Feed the resulting table to the real click dispatcher (no game macro execution).
mbt.BossFrames = {}
mbt.formattedClassData = {tCastingModeBindings = {tLClick={sSpell="target"}}}
for _, k in ipairs(mbt.FRAME_IDS) do
    mbt.BossFrames[k] = {
        SetAttribute = function(self, key, value) assert(not locked) self[key] = value end,
        GetAttribute = function(self, key) return self[key] end,
    }
end
loadmod("ClickCast")
local function testOrder(seq, taken)
    if #seq < 5 then
        for j=0,6 do
            if not taken[j] then
                seq[#seq + 1], taken[j] = j, true
                testOrder(seq, taken)
                seq[#seq], taken[j] = nil, nil
            end
        end
        return
    end
    if not taken[0] then return end
    for _,enc in ipairs({653,2445}) do
        enter("卡拉赞")
        send("ENCOUNTER_START", enc)
        expect(7, "15687", 6)
        for i, j in ipairs(seq) do see("nameplate"..i, choices[j] or "15687") end
        expect(5, "15687")
        local k = 2
        for j=1,6 do
            if taken[j] then
                assert(data[mbt.FRAME_IDS[k]].sNPCID == choices[j])
                k = k + 1
            end
        end
        mbt:FireEvent("MultiBossTracker_RefreshClickCast", data)
        for i=1,5 do
            local key = mbt.FRAME_IDS[i]
            assert(mbt.GetClickMacro(mbt.BossFrames[key], 1) == "/targetexact "..data[key].sTarName)
            macros = macros + 1
        end
        count = count + 1
    end
end
testOrder({}, {})
assert(count == 3600 and macros == 18000)
print("PASS zone: 3600 Moroes cases, 18000 macros, combat lock, delayed scans, name repair, resets, aliases, filtering and other tiers")
