-- From MultiBossTracker/: lua5.1 /path/to/units.lua
-- Exercises actual selection, caches, health events, DoT and cast dispatchers with WoW tokens.
local mbt, frames, timers, logs = {}, {}, {}, {}
local now,tokens,dead,lock,cleu,reads=100,{}, {}, true, {}, 0
local id="17256"
local one,two,three="Creature-0-1-544-1-17256-001","Creature-0-1-544-1-17256-002","Creature-0-1-544-1-17256-003"
local boss="Creature-0-1-544-1-17257-001"
local player="Player-1-101"
tokens.player=player
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function strsplit(_,s) return s:match("^([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-(.*)$") end
function UnitClass() return "术士", "WARLOCK" end
function GetTime() return now end
function UnitGUID(unit) reads=reads+1; return tokens[unit] end
function UnitExists(unit) return tokens[unit]~=nil end
function UnitIsDead(unit) return dead[tokens[unit]] end
function InCombatLockdown() return lock end
function CombatLogGetCurrentEventInfo() return unpack(cleu,1,16) end
function GetSpellInfo(spell) if spell==700 then return "Cast","",44,1800 end end
function geterrorhandler() return error end
function LibStub() return {NewAddon=function() return {} end} end
function CreateFrame()
    local f={events={}}
    function f:RegisterEvent(e) self.events[e]=true end
    function f:SetScript(k,fn) self[k]=fn end
    frames[#frames+1]=f
    return f
end
local function event(e,...)
    for _,f in ipairs(frames) do if f.events[e] then f:OnEvent(e,...) end end
end
C_Timer={After=function(delay,fn) timers[#timers+1]={at=now+delay,fn=fn} end}
local function tick(seconds)
    local upto, n=now+(seconds or 0.25),0
    while #timers>0 do
        table.sort(timers,function(a,b) return a.at<b.at end)
        if timers[1].at>upto then break end
        local timer=table.remove(timers,1)
        now=timer.at
        n=n+1
        assert(n<100,"timer spin")
        timer.fn()
    end
    now=upto
end
local function combat(sub,source,dest,spell,extra)
    cleu={[2]=sub,[4]=source,[5]="Interrupter",[8]=dest,[12]=spell,[15]=extra}
    event("COMBAT_LOG_EVENT_UNFILTERED")
end
for _,path in ipairs({"Core","Data/Classes/Warlock","Data/Classes/Formatter","Dispatchers/HealthUpdater",
    "Dispatchers/DotDispatcher","Dispatchers/CastDispatcher"}) do
    assert(loadfile(path..".lua"))("MultiBossTracker",mbt)
end
mbt.db=mbt.defaults
for _,kind in ipairs({"UpdateHealth","UnitDied","UnitLost","UnitSeen","GUIDChanged","CastStarted","CastEnded","DoTUpdate"}) do
    logs[kind]={}
    mbt:RegisterMDFEvent("MultiBossTracker_"..kind,function(_,...) table.insert(logs[kind],{...}) end)
end
local function clear() for _,v in pairs(logs) do wipe(v) end end
local function zone(rows) mbt:FireEvent("MultiBossTracker_ChangeZone","Test",rows) end
local rows={A={sNPCID="17257"}, B={sNPCID=id,bCandidate=true}}
mbt:FireEvent("STATUS")
tokens.nameplate40=one
tokens.raid40target=two
tokens.boss5=boss
tokens.target=two
zone(rows)
tick()
assert(#logs.UpdateHealth==2,"initial rows need health before the first combat event")
assert(mbt:TrackedGUID(id)==two and #logs.GUIDChanged==2,"target must be selected first")
assert(mbt:FindUnitByGUID(one)=="nameplate40")
assert(mbt:FindUnitByNPCID(id)=="target")
local calls=0
mbt:ForEachUnit(function(u,g,npc) calls=calls+1;assert(u=="target" and g==two and npc==id);return true end)
assert(calls==1)
reads=0
for i=1,10 do assert(not mbt:FindUnitByNPCID("99"..i)) end
assert(reads<240,"negative lookups repeated the full scan")
tokens.target=nil
assert(mbt:FindUnitByGUID(two)=="raid40target","stale cache token was not re-resolved")
assert(not mbt:AcceptGUID(id,one) and not mbt:AcceptGUID(id,boss),"foreign GUID stole row")
assert(not mbt:AcceptGUID("999",one))
for _,unit in ipairs({"focus","mouseover","pettarget","party4target","party4pettarget","raidpet40target","raid40pettarget"}) do
    tokens[unit]=three
    tick()
    assert(mbt:FindUnitByGUID(three)==unit,unit.." missing from unit pool")
    tokens[unit]=nil
end
print("PASS token coverage, initial health, early return, negative and stale caches")
clear()
tokens.target=one
event("PLAYER_TARGET_CHANGED")
tokens.target=two
event("PLAYER_TARGET_CHANGED")
tick()
assert(mbt:TrackedGUID(id)==two and #logs.GUIDChanged==0,"temporary macro target stole another GUID")
tokens.target=one
event("PLAYER_TARGET_CHANGED")
tick()
assert(mbt:TrackedGUID(id)==one and #logs.GUIDChanged==1)
local switched=logs.GUIDChanged[1]
assert(switched[1]==id and switched[2]==two and switched[3]==one)
clear()
tokens.target=nil
tokens.nameplate40=nil
event("NAME_PLATE_UNIT_REMOVED","nameplate40")
event("PLAYER_TARGET_CHANGED")
event("RAID_TARGET_UPDATE")
tick()
assert(#logs.UnitLost==1 and logs.UnitLost[1][2]==one)
assert(not mbt:FindUnitByNPCID(id) and mbt:TrackedGUID(id)==one,"token loss rebound to a clone")
event("UNIT_HEALTH","raid40target")
combat("SPELL_CAST_START",two,player,700)
combat("SPELL_AURA_APPLIED",player,two,47813)
assert(#logs.CastStarted==0 and #logs.DoTUpdate==0 and mbt:TrackedGUID(id)==one)
tokens.party2target=one
event("UNIT_TARGET","party2")
tick()
assert(mbt:FindUnitByNPCID(id)=="party2target" and #logs.UnitSeen>=1,"did not recover retained GUID")
print("PASS stable explicit target, macro flash, temporary loss and recovery")
clear()
combat("SPELL_AURA_APPLIED",player,one,47813)
combat("SPELL_CAST_START",one,player,700)
assert(logs.DoTUpdate[1][2]=="B" and logs.DoTUpdate[1][3].targetGUID==one)
assert(#logs.CastStarted==1 and logs.CastStarted[1][1]=="B" and logs.CastStarted[1][2].iDuration==1.8)
combat("SPELL_CAST_FAILED",two,player,700)
combat("SPELL_INTERRUPT",player,two,42,700)
combat("UNIT_DIED",nil,two)
assert(#logs.CastEnded==0 and #logs.UnitDied==0,"unrelated clone interrupted or cleared the row")
combat("SPELL_INTERRUPT",boss,one,42,700)
assert(#logs.CastEnded==1 and logs.CastEnded[1][1]=="B","tracked NPC interrupted another, dest still matters")
zone(rows)
tick()
assert(mbt:TrackedGUID(id)==one and #logs.GUIDChanged==0,"same roster discarded the pin")
clear()
zone({A=rows.B,B=rows.A})
tick()
combat("SPELL_CAST_START",one,player,700)
combat("SPELL_CAST_START",boss,player,700)
assert(#logs.CastStarted==2 and logs.CastStarted[1][1]=="A" and logs.CastStarted[2][1]=="B","cast routing after swap")
zone({A=rows.A})
combat("SPELL_CAST_START",one,player,700)
assert(#logs.CastStarted==2 and not mbt:TrackedGUID(id),"removed row leaked its GUID or cast mapping")
print("PASS casts, interrupts, pins, reorder and shrink")
zone(rows)
tokens.target=one
event("PLAYER_TARGET_CHANGED")
tick()
clear()
dead[one]=true
combat("UNIT_DIED",nil,one)
combat("UNIT_DESTROYED",nil,one)
event("UNIT_HEALTH","target")
assert(#logs.UnitDied==1 and logs.UnitDied[1][1]==id and logs.UnitDied[1][2]==one)
assert(not mbt:AcceptGUID(id,one),"dead GUID rebound")
tokens.nameplate5=three
event("NAME_PLATE_UNIT_ADDED","nameplate5")
tick()
assert(mbt:TrackedGUID(id)==three,"living replacement not acquired")
tokens.nameplate5=nil
tokens.raid40target=nil
lock=false
event("PLAYER_REGEN_ENABLED")
tick()
assert(not mbt:TrackedGUID(id),"combat ended with missing GUID pinned")
mbt.db.profile.fHealthUpdateInterval=0
clear()
tokens.focus=three
event("PLAYER_FOCUS_CHANGED")
event("UNIT_HEALTH","focus")
event("RAID_TARGET_UPDATE")
combat("SPELL_AURA_APPLIED",player,three,47813)
tick()
assert(#logs.UpdateHealth==0 and #logs.UnitSeen>=1 and #logs.DoTUpdate>=1,"health disabled affected independent features")
print("PASS death once, replacement, combat reset, disabled health with active DoTs")
clear()
mbt.db.profile.fHealthUpdateInterval=1
event("RAID_TARGET_UPDATE")
local count=#logs.UpdateHealth
assert(count==2)
for i=1,50 do event("UNIT_HEALTH","focus") end
assert(#logs.UpdateHealth==count,"health interval ignored")
event("RAID_TARGET_UPDATE")
assert(#logs.UpdateHealth==count*2,"raid markers must bypass the interval")
tick(1.1)
event("UNIT_HEALTH","focus")
assert(#logs.UpdateHealth==count*2+1)
zone(nil)
clear()
combat("UNIT_DIED",nil,three)
event("UNIT_HEALTH","focus")
event("RAID_TARGET_UPDATE")
tick()
assert(#logs.UnitDied==0 and #logs.UpdateHealth==0 and not mbt:TrackedGUID(id))
print("PASS health throttle, raid markers and stale callbacks")
tokens.focus=nil
lock=true
mbt.db.profile.fHealthUpdateInterval=0
zone(rows)
tick()
combat("SWING_DAMAGE",three,player,42)
assert(mbt:TrackedGUID(id)==three,"combat log did not confirm reserved candidate without unit tokens")
tokens.focus=three
event("PLAYER_FOCUS_CHANGED")
tick()
clear()
tokens.focus=nil
event("PLAYER_FOCUS_CHANGED")
tick()
assert(#logs.UnitLost==1 and mbt:TrackedGUID(id)==three,"sole focus token disappeared with health disabled")
tokens.nameplate81=three
C_NamePlate={GetNamePlates=function() return {{namePlateUnitToken="nameplate81"}} end}
event("RAID_TARGET_UPDATE")
assert(mbt:FindUnitByNPCID(id)=="nameplate81","live API plate outside legacy range missed")
print("PASS prebound combat candidate, focus loss and live nameplates")
