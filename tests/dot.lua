-- From the add-on root: lua5.1 /path/to/dot.lua .
-- Replay the original failures with the live class/dispatch/timer code and a simulated game clock.
local now, haste, auras, class = 100, 50, {}, "WARLOCK"
local player = "Player-1-1"
local target, guest = "Creature-0-1-1-1-15687-001", "Creature-0-1-1-1-19874-001"
local guids = {player=player, target=target, focus=guest}
local dead = {}
local scripts, events, cleu, timers = {},{},{},{}
local function noop() end
function LibStub(lib) if lib=="AceAddon-3.0" then return {NewAddon=function() return {} end} end end
function UnitGUID(u) return guids[u] end
function UnitExists(u) return guids[u]~=nil end
function UnitIsDead(u) return dead[UnitGUID(u)] or false end
function UnitClass() return class, class end
function UnitFactionGroup() return "Horde" end
function IsEquippedItem() return false end
function UnitSpellHaste() return haste end
function GetTime() return now end
function geterrorhandler() return error end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function strsplit(_, s) return s:match("^([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-([^-]*)%-(.*)$") end
local reads=0
local function aura(u, i)
    reads=reads+1
    local a=auras[UnitGUID(u)]
    if not a then return end
    if a.id then if i==1 then return a end else return a[i] end
end
function UnitDebuff(u, i)
    local a=aura(u,i)
    if a then return "fake",1,a.stacks or 1,nil,a.duration,a.expires,a.caster or "player",nil,nil,a.id end
end
function CombatLogGetCurrentEventInfo() return unpack(cleu, 1, 16) end
function CreateFrame()
    local f={}
    function f:RegisterEvent(e) events[e]=self end
    function f:SetScript(s,fn) self[s]=fn; scripts[s]=fn end
    return f
end
C_Timer={After=function(d,f) timers[#timers+1]={at=now+d,fn=f} end}
local function advance(t)
    assert(t>=now)
    while true do
        local idx,at=nil,t
        for i,v in ipairs(timers) do if v.at<=at then idx,at=i,v.at end end
        if not idx then break end
        now=at
        table.remove(timers,idx).fn()
    end
    now=t
    scripts.OnUpdate(nil,0.1)
end
local function mkSlot()
    local obj={tex={SetTexture=noop,SetVertexColor=function(s,v) s.color=v end},
        cd={SetCooldown=noop,Clear=noop}, timeText={SetText=function(s,v) s.value=v end}, stacks={SetText=function(s,v) s.value=v end}}
    obj.ClearAllPoints=noop
    obj.SetPoint=noop
    function obj:IsShown() return self.shown end
    function obj:Show() self.shown=true end
    function obj:Hide() self.shown=false end
    return obj
end
local MBT, pins = {}, {}
for _,path in ipairs({"Core","Data/Classes/Warlock","Data/Classes/Priest","Data/Classes/DeathKnight",
    "Data/Classes/Hunter","Data/Classes/Mage","Data/Classes/Shaman","Data/Classes/Druid",
    "Data/Classes/Formatter","Dispatchers/DotDispatcher","Frames/BossFrame"}) do
    assert(loadfile(path..".lua"))("MultiBossTracker",MBT)
end
MBT.db=MBT.defaults
MBT.db.profile.tBlacklist["Seed of Corruption"]=false -- exercise both spells sharing the same slot
local function bind(id,guid)
    local old=pins[id]
    pins[id]=guid
    if old~=guid then MBT:FireEvent("MultiBossTracker_GUIDChanged",id,old,guid) end
end
function MBT:FindUnitByGUID(guid)
    for u,g in pairs(guids) do if g==guid then return u end end
end
function MBT:TrackedGUID(id) return pins[id] end
function MBT:AcceptGUID(id,guid)
    if not pins[id] then bind(id,guid) end
    return pins[id]==guid
end
local last, adds={}
MBT:RegisterMDFEvent("MultiBossTracker_DoTUpdate",function(_,sub,frameID,pkg)
    local btn=MBT.BossFrames[frameID]
    if btn and btn:IsShown() then
        if sub=="Add" then adds=adds+1 end
        last[frameID]=pkg
        MBT["ApplyDot"..sub](btn,pkg)
    end
end)
local function zone(rows)
    pins,last,adds={},{},0
    for _,fid in ipairs(MBT.FRAME_IDS) do
        MBT.BossFrames[fid]={dotSlots={},CreateDotSlot=mkSlot,pipRow={IsShown=function() return false end},
            npcID=rows[fid] and rows[fid].sNPCID, IsShown=function() return rows[fid]~=nil end}
    end
    MBT:FireEvent("MultiBossTracker_ChangeZone","Test",rows)
end
local function event(e,unit)
    local f=events[e]
    if f then f:OnEvent(e,unit) end
end
local function feed(t,sub,id,unit,stacks,source)
    advance(t)
    cleu = {[2]="SPELL_"..sub,[4]=source or player,[8]=unit or target,[12]=id,[16]=stacks}
    event("COMBAT_LOG_EVENT_UNFILTERED")
    scripts.OnUpdate(nil,0.1)
end
MBT:FireEvent("STATUS")
local kara={A={sNPCID="15687"},B={sNPCID="19874"}}
zone(kara)
local slots=MBT.BossFrames.A.dotSlots
auras[target]={id=47813,duration=18,expires=118}
feed(100,"AURA_APPLIED",47813)
assert(slots.Corruption.expirationTime==118)
feed(101,"DAMAGE",47809)
advance(101.2)
assert(slots.Corruption.expirationTime==118,"Shadow Bolt must not replace a real expiry with the haste estimate")
assert(last.A.targetGUID==target and last.A.spellID==47813 and last.A.sourceKind=="实测")
auras[target]=nil
feed(102,"AURA_REMOVED",47813)
feed(103,"DAMAGE",47809)
advance(103.2)
assert(slots.Corruption.expirationTime==nil and slots.Corruption.stackCount==0,"grey icon has a new timer")
auras[target]={id=47836,duration=18,expires=122}
feed(104,"AURA_APPLIED",47836)
feed(105,"DAMAGE",47809)
feed(106,"AURA_REMOVED",47813)
advance(106.2)
assert(slots.Corruption.spellName=="Seed of Corruption" and slots.Corruption.expirationTime==122,"old spell altered its successor")
print("PASS real expiry, grey placeholder, shared slot")
auras[target]=nil
feed(120,"AURA_APPLIED",47813)
assert(slots.Corruption.expirationTime==132 and last.A.sourceKind=="估算")
advance(120.06)
auras[target]={id=47813,duration=18,expires=138}
advance(120.16)
assert(slots.Corruption.expirationTime==138 and last.A.sourceKind=="实测","delayed aura not picked up by second retry")
feed(121,"AURA_REFRESH",47813)
auras[target].expires=139
advance(121.06)
assert(slots.Corruption.expirationTime==139,"stale REFRESH snapshot not rechecked")
auras[target].expires=142
local beforeReads=reads
for _=1,20 do event("UNIT_AURA","target") end
advance(121.3)
assert(slots.Corruption.expirationTime==142 and reads-beforeReads<10,"UNIT_AURA burst not coalesced or was missed")
auras[target]=nil
event("UNIT_AURA","target")
advance(121.6)
assert(slots.Corruption.expirationTime==nil,"missing aura not cleared")
print("PASS fallback, both retries, coalesced UNIT_AURA and removal")
auras[target]={id=47813,duration=18,expires=140}
feed(122,"AURA_APPLIED",47813)
MBT.db.profile.tBlacklist.Corruption=true
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
assert(not slots.Corruption:IsShown(),"disabled spell should immediately clear")
MBT.db.profile.tBlacklist.Corruption=false
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
advance(122.2)
assert(slots.Corruption:IsShown() and slots.Corruption.expirationTime==140,"re-enabled spell vanished until next cast")
-- A visible target temporarily drops out of range while a second spell lands.
guids.target=nil
feed(123,"AURA_REFRESH",47813)
advance(123.2)
assert(slots.Corruption.expirationTime==140 and last.A.sourceKind=="实测","estimate replaced a live measured timer")
guids.target=target
feed(124,"AURA_REMOVED",47813)
event("UNIT_AURA","target")
advance(124.2)
assert(slots.Corruption.expirationTime==nil,"late aura data resurrected a removed spell")
print("PASS settings, stale snapshot and measured timer priority")
auras[target]=nil
feed(125,"AURA_APPLIED",47813)
feed(125.09,"AURA_APPLIED",47843)
advance(125.16)
auras[target]={{id=47813,duration=12,expires=137},{id=47843,duration=10,expires=135.09}}
advance(125.25)
assert(slots.Immolation.expirationTime==135.09,"coalescing dropped the second spell's last retry")
print("PASS two rapid spells on one target")
auras[target]=nil
event("UNIT_AURA","target")
advance(125.32)
guids.target=nil
advance(125.5)
guids.target=target
event("PLAYER_TARGET_CHANGED")
advance(125.7)
assert(slots.Immolation.expirationTime==nil,"missing confirmation stalled after temporary token loss")
auras[target]={id=1295144,duration=12,expires=152}
feed(140,"AURA_APPLIED",1295144)
auras[target]={id=1295144,duration=12,expires=157,stacks=2}
feed(145,"AURA_APPLIED_DOSE",1295144,nil,2)
assert(slots["Ember Brand"].stackCount==2 and slots["Ember Brand"].expirationTime==157)
feed(145.1,"AURA_APPLIED_DOSE",1295144,nil,3)
advance(145.17)
assert(slots["Ember Brand"].stackCount==3,"stale cache reversed a fresh stack")
auras[target].stacks=3
advance(145.3)
assert(slots["Ember Brand"].stackCount==3)
auras[target].stacks=1
feed(146,"AURA_REMOVED_DOSE",1295144,nil,1)
assert(slots["Ember Brand"].stackCount==1 and slots["Ember Brand"].expirationTime==157)
auras[target].stacks=2
feed(147,"AURA_APPLIED_DOSE",1295144,nil,2)
auras[target]=nil
feed(148,"AURA_REMOVED",1295144)
local labelAfterRemoval=slots["Ember Brand"].stacks.value
print("PASS applied/removed doses")
haste=0
auras[target]={id=47813,duration=18,expires=218}
feed(200,"AURA_APPLIED",47813)
feed(210,"DAMAGE",47809)
advance(210.2)
assert(slots.Corruption.expirationTime==218 and slots.Corruption.timeText.value=="7.8","8s jumped to 18")
auras[target]=nil
feed(218,"AURA_REMOVED",47813)
feed(219,"DAMAGE",47809)
advance(219.2)
assert(slots.Corruption.expirationTime==nil)
local clone="Creature-0-1-1-1-17256-002"
local original="Creature-0-1-1-1-17256-001"
guids.focus=clone
guids.target=original
zone({A={sNPCID="17257"},B={sNPCID="17256"}})
auras[clone]={id=47813,duration=18,expires=324}
auras[original]={id=47813,duration=18,expires=318}
feed(300,"AURA_APPLIED",47813,original)
advance(305)
bind("17256",clone)
feed(306,"AURA_APPLIED",47813,clone)
local s=MBT.BossFrames.B.dotSlots.Corruption
assert(s.expirationTime==324)
auras[original]=nil
feed(318,"AURA_REMOVED",47813,original)
assert(s.expirationTime==324,"removing first channeler cleared second channeler")
print("PASS two GUIDs sharing a creature ID")
-- Anonymized intervals from a pre-P7 Kologarn left arm pull. No false timer in the 1.688s gap.
local arm="Creature-0-1-1-1-32933-001"
guids.target=arm
zone({A={sNPCID="32934"},B={sNPCID="32930"},C={sNPCID="32933"}})
auras[arm]={id=47813,duration=18,expires=418}
feed(400,"AURA_APPLIED",47813,arm)
feed(406.858,"DAMAGE",47809,arm)
feed(411.817,"DAMAGE",47809,arm)
feed(419.575,"CAST_SUCCESS",47809,arm)
auras[arm]=nil
feed(420.436,"AURA_REMOVED",47813,arm)
local armSlot=MBT.BossFrames.C.dotSlots.Corruption
feed(421.461,"DAMAGE",47809,arm)
advance(423.145)
assert(armSlot.expirationTime==nil and armSlot.stackCount==0 and armSlot.timeText.value=="")
feed(423.147,"CAST_SUCCESS",47813,arm)
auras[arm]={id=47813,duration=18,expires=441.149}
feed(423.149,"AURA_APPLIED",47813,arm)
assert(armSlot.stackCount==1 and armSlot.expirationTime==441.149)
print("PASS Kologarn, 1.688s gap clear")
guids.target=target
guids.focus=guest
zone(kara)
zone({})
zone({A=kara.B,B=kara.A})
auras[target]={id=47813,duration=18,expires=519}
auras[guest]={id=47813,duration=18,expires=518}
feed(500,"AURA_APPLIED",47813,guest)
feed(501,"AURA_APPLIED",47813,target)
assert(last.A.targetGUID==guest and last.B.targetGUID==target,"reordered mappings lost a row")
advance(504)
auras[guest].expires=522
auras[target].expires=523
feed(505,"DAMAGE",47809,guest)
feed(505.01,"DAMAGE",47809,target)
advance(505.3)
assert(last.A.expirationTime==522 and last.B.expirationTime==523,"trigger throttled across targets")
feed(506,"AURA_REFRESH",47813,target)
zone({A=kara.B})
feed(506.1,"AURA_APPLIED",47813,target)
advance(506.4)
assert(not last.B and (not last.A or last.A.targetGUID==guest),"old assignments or delayed reads reached the new zone")
print("PASS reorder, shrink, parallel targets and stale callback cancellation")
zone(kara)
auras[target]=nil
guids.target=nil
feed(600,"AURA_APPLIED",47813,target)
assert(last.A.sourceKind=="估算" and last.A.expirationTime==618)
advance(601)
guids.nameplate7=target
auras[target]={id=47813,duration=16,expires=616}
event("NAME_PLATE_UNIT_ADDED","nameplate7")
advance(601.2)
assert(last.A.sourceKind=="实测" and last.A.expirationTime==616)
guids.nameplate7=nil
guids.target=target
auras[target].expires=620
event("PLAYER_TARGET_CHANGED")
advance(601.5)
assert(last.A.expirationTime==620)
local other={id=47813,duration=20,expires=622,caster="focus"}
local list={}
for i=1,40 do list[i]=other end
list[41]={id=47813,duration=19,expires=621,stacks=3}
auras[target]=list
assert(MBT.ReadPlayerAura("target",47813).expirationTime==621,"failed past 40 debuffs or used another caster")
local classic=UnitDebuff
UnitDebuff=nil
C_UnitAuras={GetAuraDataByIndex=function(u,i,filter)
    assert(filter and filter:match("HARMFUL"))
    local a=aura(u,i)
    if a then return {name="fake",spellId=a.id,duration=a.duration,expirationTime=a.expires,applications=a.stacks,
        sourceUnit=a.caster or "player",icon=31} end
end}
local actual=MBT.ReadPlayerAura("target",47813)
assert(actual.spellID==47813 and actual.expirationTime==621 and actual.count==3 and actual.icon==31)
local snapshot=MBT.ReadTrackedAuras("target")
assert(snapshot[47813].expirationTime==621 and not next(MBT.ReadTrackedAuras(nil)))
snapshot[47813].expirationTime=0
assert(MBT.ReadTrackedAuras("target")[47813].expirationTime==621,"diagnostic snapshot mutated live data")
event("UNIT_AURA","target")
advance(602)
assert(last.A.expirationTime==621)
UnitDebuff,C_UnitAuras=classic,nil
print("PASS nameplate/target reacquisition, personal auras beyond 40 and C_UnitAuras")
zone(kara)
auras[target]={id=47813,duration=18,expires=631}
feed(613,"AURA_APPLIED",47813)
feed(615,"DAMAGE",47809)
local mark=adds
MBT:FireEvent("MultiBossTracker_UnitDied","15687",target)
dead[target]=true
event("UNIT_AURA","target")
dead[target]=nil
advance(616)
assert(adds==mark,"stale retry wrote to dead unit")
class="PRIEST"
MBT:FireEvent("STATUS")
zone(kara)
auras[target]={{id=48125,duration=18,expires=718},{id=48160,duration=15,expires=715}}
feed(700,"AURA_APPLIED",48125)
feed(700,"AURA_APPLIED",48160)
advance(701)
auras[target][1].expires=719
auras[target][2].expires=716
feed(701,"DAMAGE",1303676)
advance(701.2)
local priest=MBT.BossFrames.A.dotSlots
assert(priest["Shadow Word: Pain"].expirationTime==719 and priest["Vampiric Touch"].expirationTime==716)
class="DEATHKNIGHT"
MBT:FireEvent("STATUS")
zone(kara)
auras[target]={id=55095,duration=21,expires=821}
feed(800,"AURA_APPLIED",55095)
advance(801)
auras[target].expires=822
feed(801,"CAST_SUCCESS",50842)
advance(801.2)
assert(last.A.expirationTime==822,"glyph-dependent cast must verify a real refresh")
print("PASS death, priest and DK trigger validation")
for _,sample in ipairs({
    {"HUNTER",49001,900}, {"MAGE",55360,1000}, {"SHAMAN",49233,1100}, {"DRUID",48463,1200},
}) do
    local token,id,t=unpack(sample)
    class=token
    MBT:FireEvent("STATUS")
    zone(kara)
    auras[target]={id=id,duration=16,expires=t+16}
    feed(t,"AURA_APPLIED",id,target,nil,"Player-2-1")
    assert(not last.A,token.." claimed a foreign caster event")
    event("UNIT_AURA","target")
    advance(t+0.2)
    assert(last.A.spellID==id and last.A.expirationTime==t+16,token.." missed aura without CLEU")
end
print("PASS hunter, mage, shaman and druid without CLEU")
class="PRIEST"
IsEquippedItem=nil
C_Item={IsEquippedItem=function(item) return item==48098 or item==48097 end}
MBT:FireEvent("STATUS")
zone(kara)
guids.target=nil
feed(1230,"AURA_APPLIED",48160)
assert(last.A.duration==21 and last.A.sourceKind=="估算","confirmed T9 set did not contribute to fallback")
C_Item=nil
MBT:FireEvent("STATUS")
feed(1240,"AURA_APPLIED",48160)
assert(last.A.duration==15,"unknown equipment must use base duration")
guids.target=target
print("PASS optional set bonus estimation")
class="WARLOCK"
MBT:FireEvent("STATUS")
zone(kara)
local b=MBT.BossFrames.A
auras[target]={id=1295144,duration=12,expires=1312,stacks=6}
feed(1300,"AURA_APPLIED",1295144)
advance(1312.1)
local expired=b.dotSlots["Ember Brand"]
assert(labelAfterRemoval=="","removed dose left stack text on icon")
assert(expired.expirationTime==nil and expired.stackCount==0 and expired.stacks.value=="",
    "expired timer retained active stack state without CLEU removal")
print("PASS stack cleanup")

zone(kara)
b=MBT.BossFrames.A
auras[target]={id=47813,duration=119,expires=1519}
feed(1400,"AURA_APPLIED",47813)
local timed=b.dotSlots.Corruption
assert(timed.timeText.value=="1:59","minute rollover")
advance(1458)
assert(timed.timeText.value=="1:01")
advance(1459)
assert(timed.timeText.value=="1:00")
advance(1460)
assert(timed.timeText.value=="59")
MBT.ApplyDotRemove(b,{sSlotName="Corruption",sSpellName="Seed of Corruption",spellID=47836,targetGUID=target})
MBT.ApplyDotRemove(b,{sSlotName="Corruption",spellID=47813,targetGUID=guest})
assert(timed.isActive and timed.expirationTime==1519,"stale removal")
auras[target].expires=1530
advance(1519.1)
assert(timed.isActive and timed.expirationTime==1530,"early expiry ignored an extended aura")
advance(1531)
assert(not timed.isActive and timed.stackCount==0 and timed.timeText.value=="")
auras[target]={id=59164,duration=12,expires=1543}
assert(not MBT.ReadPlayerAura("target",48181) and MBT.ReadPlayerAura("target",48181,true).spellID==59164)
MBT.db.profile.tBlacklist["Ember Brand"]=true
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
auras[target]={id=1295144,duration=12,expires=1552,stacks=6}
feed(1540,"AURA_APPLIED",1295144)
local pip=b.dotSlots["Ember Brand"]
assert(pip and not pip:IsShown() and pip.stackCount==6)
advance(1553)
assert(pip.stackCount==0 and not pip.expirationTime and not pip.isActive)
print("PASS timer rollover, stale remove, extension, ranks and hidden pips")

zone(kara)
auras[target]=nil
feed(1600,"AURA_APPLIED",47813)
local stale=MBT.BossFrames.A.dotSlots.Corruption
assert(stale.sourceKind=="估算")
feed(1600.14,"AURA_REMOVED",47813)
auras[target]={id=47813,duration=12,expires=1612}
advance(1600.16)
assert(not stale.isActive,"late cache resurrected a removed estimate with different expiry")
event("UNIT_AURA","target")
advance(1600.48)
assert(not stale.isActive,"old cache resurrected after delayed event")
auras[target]={id=47813,duration=12,expires=1613}
event("UNIT_AURA","target")
advance(1601.1)
assert(stale.isActive and stale.expirationTime==1613,"new aura ignored without CLEU")
auras[target]=nil
feed(1602,"AURA_REMOVED",47813)
feed(1602.01,"AURA_APPLIED",47813)
assert(stale.isActive,"fast reapplication missing")
print("PASS late cache after estimated removal and fast reapplication")

zone(kara)
auras[target]={id=1295144,duration=12,expires=1712,stacks=6}
MBT.db.profile.tBlacklist["Ember Brand"]=false
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
feed(1700,"AURA_APPLIED",1295144)
pip=MBT.BossFrames.A.dotSlots["Ember Brand"]
assert(pip:IsShown() and pip.stackCount==6)
guids.target=nil
MBT.db.profile.tBlacklist["Ember Brand"]=true
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
assert(not pip:IsShown() and pip.stackCount==6,"hidden pip icon remained visible without token")
MBT.db.profile.tBlacklist["Ember Brand"]=false
MBT:FireEvent("MultiBossTracker_BlacklistChanged")
assert(pip:IsShown() and pip.expirationTime==1712,"restoring icon lost the timer")
guids.target=target
auras[target]=nil
feed(1701,"AURA_REMOVED",1295144)
assert(pip:IsShown() and not pip.isActive)
MBT.db.profile.bShowMissingDoTs=false
MBT:RefreshAllDotOrders()
assert(not pip:IsShown(),"grey icon ignored change of profile")
print("PASS hidden pip visibility without a token, placeholder preferences")

zone(kara)
auras[target]={id=47813,duration=18,expires=1818}
feed(1800,"AURA_APPLIED",47813)
advance(1801)
auras[target].expires=1820
feed(1802,"PERIODIC_DAMAGE",47855)
advance(1802.2)
assert(last.A.expirationTime==1820,"channel tick missed real refresh")
feed(1803,"PERIODIC_DAMAGE",47855)
advance(1803.2)
assert(last.A.expirationTime==1820,"channel tick extended without actual refresh")
print("PASS channel damage verifies refresh on the recipient")
