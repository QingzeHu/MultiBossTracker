-- Run in the add-on directory with Lua 5.1. Only WoW, widgets and external libraries
-- are mocked. The loaded modules, event bus, data, dispatchers and UI are the shipped ones.
local mbt, frames, timers, cleu = {}, {}, {}, {}
local zone, sub, now, locked = "卡拉赞", "", 100, false
local player = "Player-123-12345"
local class = "WARLOCK"
local guids, hp, auras = {player=player}, {}, {}
local names = {
    ["15687"]="莫罗斯", ["19875"]="杜萝希·米尔斯提女伯爵", ["19874"]="拉弗·杜格尔男爵",
    ["19872"]="卡翠欧娜·冯因迪女伯爵", ["17007"]="吉拉·拜瑞巴克女伯爵",
    ["19876"]="罗宾·达瑞斯伯爵", ["19873"]="克里斯宾·费伦斯伯爵",
    ["17256"]="地狱火导魔者", ["18831"]="莫加尔大王",
}
local function noop() end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strsplit(delim, s)
    local out = {}
    for item in s:gmatch("[^"..delim.."]+") do out[#out + 1] = item end
    return unpack(out)
end
function GetTime() return now end
function GetZoneText() return zone end
function GetSubZoneText() return sub end
function InCombatLockdown() return locked end
function GetBuildInfo() return "3.80.2", "71312", "Dec 4 2026", 38002 end
function GetLocale() return "zhCN" end
function GetAddOnMetadata() return "1.18.0" end
function RegisterAddonMessagePrefix() return true end
function SendAddonMessage() end
function IsInGroup() return true end
function IsInRaid() return true end
function IsInGuild() return false end
function GetNumGroupMembers() return 25 end
function GetNumSubgroupMembers() return 4 end
function UnitClass() return class, class end
function UnitFactionGroup() return "Horde" end
function UnitGUID(u) return guids[u] end
function UnitExists(u) return guids[u] ~= nil end
function UnitCanAttack(_,u) return UnitExists(u) and u ~= "player" end
function UnitIsUnit(a,b) return UnitExists(a) and UnitGUID(a) == UnitGUID(b) end
function UnitHealthMax() return 100 end
function UnitHealth(u) return hp[guids[u]] or 73 end
function UnitIsDead(u) return UnitHealth(u) == 0 end
function UnitName(u)
    if u == "player" then return "术士甲" end
    local id = guids[u] and select(6, strsplit("-", guids[u]))
    return names[id]
end
function UnitSpellHaste() return 50 end
function GetSpellInfo(id) return "技能"..id, "", 136118, 1500 end
function UnitCastingInfo() return "暗影箭", "", 136118, now * 1000, (now+1.5) * 1000 end
function IsSpellInRange() return 1 end
function IsEquippedItem() return false end
function GetRaidTargetIndex() end
function SetPortraitTexture() end
function CombatLogGetCurrentEventInfo() return unpack(cleu,1,16) end
function UnitDebuff(u,i)
    local list = auras[guids[u]]
    local a = list and list[i]
    if a then return "腐蚀术",136118,1,nil,a.duration,a.expires,a.caster,nil,nil,a.id or 47813 end
end
C_NamePlate = {GetNamePlates=function()
    local result = {}
    for u in pairs(guids) do
        if u:match("^nameplate") then result[#result + 1] = {namePlateUnitToken=u} end
    end
    return result
end}
function geterrorhandler() return function(msg) error(debug.traceback(msg),2) end end

local chat, callbacks = {}, {}
local AceAddon = {RegisterChatCommand=function(self,k,f) chat[k]=f end,Print=noop}
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k,s in pairs(v) do out[k]=copy(s) end
    return out
end
function LibStub(lib, optional)
    if lib == "AceAddon-3.0" then return {NewAddon=function() return AceAddon end} end
    if lib == "AceDB-3.0" then return {New=function(_,_,defaults)
        local db = copy(defaults)
        db.RegisterCallback = function(_,k,f) callbacks[k]=f end
        function db:GetCurrentProfile() return self.activeProfile or "Default" end
        function db:SetProfile(name)
            if name ~= self:GetCurrentProfile() then
                self.activeProfile, self.profile = name, copy(defaults.profile)
                callbacks.OnProfileChanged()
            end
        end
        function db:ResetProfile(_,quiet)
            self.profile = copy(defaults.profile)
            if not quiet then callbacks.OnProfileReset() end
        end
        return db
    end} end
    if not optional then return {RegisterOptionsTable=noop,AddToBlizOptions=function() return {} end} end
end

local methods = {}
local function mutable(f)
    assert(not locked or not f.protected, "protected widget changed during combat: "..tostring(f.name))
end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:RegisterUnitEvent(e) self:RegisterEvent(e) end
function methods:UnregisterAllEvents() wipe(self.events) end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:SetScript(k,f) self.scripts[k]=f end
function methods:HookScript(k,f) self.scripts[k]=f end
function methods:GetScript(k) return self.scripts[k] end
function methods:GetFrameLevel() return 10 end
function methods:GetScale() return 1 end
function methods:GetFont() return "font", 12, "" end
function methods:SetPoint() mutable(self) end
function methods:ClearAllPoints() mutable(self) end
function methods:SetText(s) self.text=s end
function methods:GetText() return self.text end
function methods:SetValue(v) self.value=v end
function methods:GetValue() return self.value end
function methods:SetSize(w,h) mutable(self) self.w,self.h=w,h end
function methods:SetWidth(w) mutable(self) self.w=w end
function methods:SetHeight(h) mutable(self) self.h=h end
function methods:GetWidth() return self.w or 260 end
function methods:GetHeight() return self.h or 60 end
function methods:IsShown() return self.shown end
function methods:SetShown(s) mutable(self) self.shown=s end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:SetAttribute(k,v) mutable(self) self.attrs[k]=v end
function methods:GetAttribute(k) return self.attrs[k] end
function methods:RegisterForClicks(...) mutable(self) self.clicks={...} end
function methods:CreateTexture() return CreateFrame("Texture") end
function methods:CreateFontString() return CreateFrame("FontString") end
function methods:SetCooldown(start,duration) self.ends=start+duration end
function methods:Clear() self.ends=nil end
function SecureHandlerWrapScript(btn, key, _, code)
    mutable(btn)
    assert(key == "OnClick" and type(code) == "string")
    btn.wrapped = code
end
local mt={__index=function(_, k)
    if methods[k] then return methods[k] end
    if k:match("^[A-Z]") then return noop end
end}
function CreateFrame(kind,name,parent,template)
    local f = setmetatable({name=name,shown=true,scripts={},events={},attrs={},template=template},mt)
    if template and template:find("SecureActionButtonTemplate",1,true) then
        f.protected = true
        if parent and parent ~= UIParent then parent.protected = true end
    end
    if name then _G[name]=f end
    if kind ~= "Texture" and kind ~= "FontString" then frames[#frames+1]=f end
    return f
end
UIParent = CreateFrame("Frame")
C_Timer={After=function(delay, fn) timers[#timers+1]={at=now+delay,fn=fn} end}
local function step(delta)
    local finish = now + delta
    local count = 0
    repeat
        local idx, due = nil, math.min(now+0.05,finish)
        for i,t in ipairs(timers) do if t.at <= due then idx,due=i,t.at end end
        local elapsed = due-now
        now = due
        if idx then table.remove(timers,idx).fn() end
        for i=1,#frames do
            local f = frames[i]
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f,elapsed) end
        end
        count=count+1
        assert(count < 1000,"unbounded timer")
    until now >= finish
end
local function send(e,...)
    for i=1,#frames do
        local f=frames[i]
        if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f,e,...) end
    end
end
local function log(event, src, dst, id)
    cleu={now,event,false,src,"来源",0,0,dst,"目标",0,0,id,"技能",0,"DEBUFF",1}
    send("COMBAT_LOG_EVENT_UNFILTERED")
end
local function unit(token, npc, spawn, health)
    local g = "Creature-0-1-532-1-"..npc.."-"..(spawn or 1)
    guids[token] = g
    if health then hp[g]=health end
    return g
end
local function see(n, npc, spawn, health)
    local token = "nameplate"..n
    local g = unit(token,npc,spawn,health)
    send("NAME_PLATE_UNIT_ADDED",token)
    return g
end
local function enter(z,s)
    assert(not locked)
    zone,sub = z,s or ""
    wipe(guids)
    guids.player=player
    wipe(auras)
    wipe(hp)
    send("PLAYER_ENTERING_WORLD")
    step(1.1)
end
local function rows(n, first)
    local rows={}
    for _, key in ipairs(mbt.FRAME_IDS) do
        local b=mbt.BossFrames[key]
        if b:IsShown() then
            assert(b.protected and b:GetAttribute("*type1") == "macro")
            assert(mbt.GetClickMacro(b,1)=="/targetexact "..b.bossName,"wrong left click "..key)
            assert(b.bossName == mbt.lastZoneData[key].sTarName)
            rows[#rows+1]=b
        end
    end
    assert(#rows==n, ("expected %d rows, found %d"):format(n,#rows))
    if first then assert(rows[1].npcID == first) end
    return rows
end
local function start(id)
    locked=true
    send("PLAYER_REGEN_DISABLED")
    send("ENCOUNTER_START", id)
end
local function finish(id, success)
    send("ENCOUNTER_END",id,"boss",0,25,success)
    locked=false
    send("PLAYER_REGEN_ENABLED")
    step(1.2)
end

local count = 0
for line in io.lines("MultiBossTracker.toc") do
    local path = line:match("^%s*([^#%s].-%.lua)%s*$")
    if path then
        local mod = assert(loadfile((path:gsub("\\","/"))))
        mod("MultiBossTracker",mbt)
        count = count+1
    end
end
assert(count >= 25)
mbt.AceAddon:OnInitialize()
send("PLAYER_LOGIN")
mbt.AceAddon:OnEnable()
send("PLAYER_ENTERING_WORLD",true,false)
step(1.1)
print("Loaded "..count.." TOC modules, initialized DB, settings, UI and class bindings")
local btn = mbt.BossFrames
rows(3,"16151")
start(2444)
finish(2444,1)
local all=rows(7,"15687")
assert(not mbt.lastZoneData.A.bCandidate and mbt.lastZoneData.B.bCandidate)
for i = 2,7 do
    assert(all[i].awaiting and all[i].pctText:GetText()=="--", "unseen guest displayed as present")
end
assert(#all[1].clicks == 10)
local gBoss=see(1,"15687")
local gRafe=see(2,"19874",1,61)
assert(not mbt.lastZoneData.C.bCandidate and mbt.lastZoneData.B.bCandidate)
local macro=mbt.GetClickMacro(btn.C,1)
start(2445)
see(3,"19872")
see(4,"19876")
see(5,"19873")
send("UNIT_HEALTH","nameplate2")
step(0.3)
rows(7,"15687")
assert(btn.C.hp:GetValue()==61)
assert(not btn.C.awaiting and not btn.C.lost and btn.C.pctText:GetText()=="61%")
assert(not btn.D.awaiting and btn.B.awaiting, "in-combat identification must not rebuild the roster")
assert(mbt.GetClickMacro(btn.C,1)==macro and btn.C.npcID=="19874")
assert(mbt:TrackedGUID("19874") == gRafe)
assert(mbt.GetBoundEncounter()==653 and not mbt.GetPendingEncounter())
auras[gRafe]={{duration=15,expires=now+14,caster="party1"},{duration=9,expires=now+8,caster="player"}}
log("SPELL_AURA_APPLIED",player,gRafe,47813)
step(0.2)
local dot=assert(btn.C.dotSlots.Corruption,"missing Dot despite an available plate")
assert(dot.expirationTime==auras[gRafe][2].expires and dot.cd.ends == dot.expirationTime)
assert(not btn.A.dotSlots.Corruption or not btn.A.dotSlots.Corruption.expirationTime)
auras[gRafe][2].expires=now+6
send("UNIT_AURA","nameplate2")
step(0.25)
assert(dot.expirationTime==auras[gRafe][2].expires)
guids.nameplate2=nil
send("NAME_PLATE_UNIT_REMOVED","nameplate2")
step(0.3)
assert(btn.C.lost and btn.C.pctText:GetText()=="~61%", "lost unit must mark last known HP")
assert(dot.expirationTime==auras[gRafe][2].expires and mbt:TrackedGUID("19874")==gRafe)
see(2,"19874",1,58)
step(0.2)
assert(not btn.C.lost and not btn.C.awaiting and btn.C.pctText:GetText()=="58%")
mbt:FireEvent("MultiBossTracker_ZoneData_LateInit")
assert(dot.expirationTime==auras[gRafe][2].expires)
assert(mbt.GetClickMacro(btn.C,1)==macro)
finish(2445,0)
rows(5,"15687")
assert(btn.B.npcID=="19874" and btn.B.bossName == names["19874"])
assert(btn.B.hp:GetValue()==58, "HP not restored after reducing 7 to 5")
assert(not btn.F.bossName and not btn.G.bossName)
assert(btn.B.dotSlots.Corruption and btn.B.dotSlots.Corruption.expirationTime==auras[gRafe][2].expires,
    "active DoT did not follow the same GUID to its new slot")
print("PASS reserved 7, two pre-pull tokens, lockdown, nameplate HP, lost and reacquired unit, real aura and wipe to 5")
log("SPELL_CAST_START",gRafe,player,1003)
assert(btn.B.cast:IsShown(), "shrinking to 5 lost the mapping for casts from the old C slot")
log("SPELL_CAST_FAILED",gRafe,player,1003)
assert(not btn.B.cast:IsShown())
-- Fixture exported by the unmodified 1.18.0 add-on using an artificial profile.
-- No saved account or game data. Shift+left casts Corruption and 19872 is hidden.
local legacy = "MBT1!cmV0dXJuIHsKICBuYW1lID0gIlQ3IiwKICBwcm9maWxlID0gewogICAgaGlkZGVuTlBDcyA9IHsKICAgICAgWyIxOTg3MiJdID0gdHJ1ZSwKICAgIH0sCiAgICB0Q2FzdGluZ01vZGVCaW5kaW5ncyA9IHsKICAgICAgdFdhcmxvY2sgPSB7CiAgICAgICAgdFNMQ2xpY2sgPSB7CiAgICAgICAgICBzU3BlbGwgPSAi6IWQ6JqA5pyvIiwKICAgICAgICB9LAogICAgICB9LAogICAgfSwKICB9LAp9"
assert(mbt:ImportProfile(legacy))
step(0.2)
rows(4,"15687")
assert(not btn.C:IsShown() and not btn.C.bossName, "hidden guest still bound")
assert(mbt.db.profile.hiddenNPCs["19872"])
local exported, profile = mbt:ExportCurrentProfile()
assert(profile=="T7" and exported:sub(1,5)=="MBT1!")
mbt.db:ResetProfile()
rows(5,"15687")
assert(mbt:ImportProfile(exported))
rows(4,"15687")
local saved=mbt.db.profile
assert(mbt.GetClickMacro(btn.B,1,"shift"):find("腐蚀术",1,true))
assert(mbt.GetClickMacro(btn.B,2):find("/focus",1,true))
start(653)
saved.tCastingModeBindings.tWarlock.tSLClick.sSpell="痛苦诅咒"
mbt:FireEvent("MultiBossTracker_BindingsChanged")
assert(mbt.GetClickMacro(btn.B,1,"shift"):find("腐蚀术",1,true))
finish(653,1)
rows(1,"16457")
assert(mbt.GetClickMacro(btn.A,1,"shift"):find("痛苦诅咒",1,true))
assert(mbt.GetClickMacro(btn.A,1,"shift"):find("贞节圣女",1,true))
print("PASS NPC casts, legacy MBT1 import/export and reset, hidden NPCs, deferred click binding uses new boss")
-- Jump past the first boss and simulate a late server correction.
saved.hiddenNPCs["19872"]=nil
enter("卡拉赞")
start(653)
rows(3,"16151")
assert(mbt.GetPendingEncounter()==653 and mbt.GetBoundEncounter()==652)
finish(653,0)
rows(7,"15687")
-- Existing, eventless tokens visible before the zone load.
enter("达拉然")
rows(0)
zone,sub="卡拉赞","宴会厅"
unit("raid7target","19875")
unit("focus","19874")
unit("nameplate20","19872")
unit("nameplate21","17007")
send("PLAYER_ENTERING_WORLD")
step(1.1)
rows(5,"15687")
unit("raid8target","16457")
send("UNIT_TARGET","raid8")
step(1.1)
rows(5,"15687")
local oldName=btn.D.bossName
names["19872"]="卡翠欧娜·模拟命名"
send("UNIT_NAME_UPDATE","nameplate20")
assert(btn.D.bossName==names["19872"] and btn.D.bossName~=oldName)
assert(mbt.GetClickMacro(btn.D,1)=="/targetexact "..names["19872"])
names["19872"]=oldName
enter("格鲁尔的巢穴")
rows(5,"18831")
start(649)
finish(649,1)
rows(1,"19044")
enter("卡拉赞","歌剧院")
rows(9,"17521")
enter("祖阿曼")
see(1,"24239")
rows(9,"24239")
for i=1,4 do see(i+1,tostring(24239+i)) end
rows(5,"24239")
enter("十字军的试炼")
see(1,"34468")
see(2,"34463")
rows(2,"34468")
enter("达拉然")
rows(0)
print("PASS late encounter, pre-existing raid/focus/plate tokens, live names, Gruul, Opera, ZA and champions")
-- Same NPC ID, two individual enemies. The other unit's death must not clear this row.
enter("玛瑟里顿的巢穴")
rows(3,"17257")
guids.target=unit("nameplate1","17256",1,82)
local first=guids.target
send("PLAYER_TARGET_CHANGED")
local other=see(2,"17256",2,19)
send("UNIT_HEALTH","nameplate2")
step(0.25)
assert(mbt:TrackedGUID("17256")==first and btn.B.hp:GetValue()==82, "two GUIDs mixed their HP")
auras[first]={{duration=17,expires=now+16,caster="player"}}
log("SPELL_AURA_APPLIED",player,first,47813)
step(0.2)
-- Click-cast can briefly change and restore target in the same frame.
guids.target=other
send("PLAYER_TARGET_CHANGED")
guids.target=first
send("PLAYER_TARGET_CHANGED")
step(0.1)
assert(mbt:TrackedGUID("17256")==first)
assert(btn.B.dotSlots.Corruption.expirationTime==auras[first][1].expires)
log("SPELL_CAST_START",other,player,1003)
assert(not btn.B.cast:IsShown(), "a different instance's cast leaked into the pinned row")
log("UNIT_DIED",nil,other,nil)
assert(btn.B.dotSlots.Corruption.expirationTime==auras[first][1].expires)
hp[first]=0
log("UNIT_DIED",nil,first,nil)
assert(not btn.B.dotSlots.Corruption.expirationTime)
print("PASS transient target change, two GUIDs sharing one NPC ID, independent HP, cast, DoT and death")
-- Ensure old and default click settings work for every data section in the TOC.
mbt.db:ResetProfile()
enter("卡拉赞","宴会厅")
for _,token in ipairs({"MAGE","DEATHKNIGHT","PRIEST","DRUID","SHAMAN","HUNTER","WARRIOR","WARLOCK"}) do
    class = token
    mbt:FireEvent("MultiBossTracker_BindingsChanged")
    step(0.15)
    local expected=mbt.classData[token] or mbt.classData.DEFAULT
    assert(mbt.formattedClassData == expected)
    rows(7,"15687")
    assert(mbt.GetClickMacro(btn.A,1,"shift")=="/targetexact 莫罗斯")
end
-- Switching profile in combat must leave the secure attributes and layout intact.
start(653)
assert(mbt:ImportProfile(legacy))
step(0.2)
rows(7,"15687")
assert(mbt.GetClickMacro(btn.A,1,"shift")=="/targetexact 莫罗斯")
finish(653,0)
rows(6,"15687")
assert(not btn.D:IsShown() and not btn.D.bossName)
assert(mbt.GetClickMacro(btn.A,1,"shift"):find("腐蚀术",1,true))
print("PASS seven class profiles plus DEFAULT, protected UI and deferred MBT1 profile in combat")
mbt.db:ResetProfile()
enter("卡拉赞","宴会厅")
function IsPlayerSpell(id) return id==48181 end
function GetNetStats() return 0,0,0,50 end
function UnitChannelInfo() return GetSpellInfo(47855), "", 136118, now*1000, (now+15)*1000 end
local host=see(1,"15687",3,88)
local guest=see(2,"19874",3,68)
guids.target=host
send("PLAYER_TARGET_CHANGED")
step(0.2)
auras[guest]={{id=59164,duration=12,expires=now+10,caster="player"}}
send("UNIT_AURA","nameplate2")
step(0.2)
mbt.db.profile.bShowPlayerCast=false
start(653)
send("UNIT_SPELLCAST_SENT","player",names["19874"],"chan1",47855)
send("UNIT_SPELLCAST_CHANNEL_START","player","chan1",47855)
step(0.1)
assert(btn.C.channelRow:IsShown() and not btn.A.channelRow:IsShown(),"drain on guest attached to restored target")
assert(btn.C.channelRow.hauntTick:IsShown(),"Haunt expiry read from wrong boss")
send("UNIT_SPELLCAST_CHANNEL_STOP","player","chan0",47855)
assert(btn.C.channelRow:IsShown(),"stale channel stop")
mbt.ApplyScale()
mbt.ApplyAnchor()
mbt.ResizeContainer()
mbt.ReanchorRows()
finish(653,0)
assert(not btn.C.channelRow:IsShown(),"channel not cleared after combat")
print("PASS guest channel, Haunt rank, old stop, deferred layout, end of combat")
enter("卡拉赞","宴会厅")
local host=see(1,"15687",6,88)
local guest=see(2,"19874",6,78)
step(0.2)
log("SPELL_AURA_APPLIED",player,guest,47813)
step(0.05)
local guessed=btn.C.dotSlots.Corruption.expirationTime
assert(guessed)
guids.nameplate2=nil
send("NAME_PLATE_UNIT_REMOVED","nameplate2")
step(0.1)
see(3,"19872",6,83)
step(0.1)
assert(btn.C.dotSlots.Corruption.expirationTime==guessed and btn.C.lost, "unchanged row cleared on unrelated guest discovery")
see(4,"19876",6,71)
see(5,"19873",6,66)
step(0.1)
rows(5,"15687")
assert(btn.B.guid==guest and btn.B.dotSlots.Corruption and btn.B.dotSlots.Corruption.expirationTime==guessed,
    "reorder lost a running estimate when unit token unavailable")
print("PASS roster reorder with temporarily unavailable units")
enter("卡拉赞","宴会厅")
start(653)
local add=see(1,"19874",10,90)
hp[add]=0
log("UNIT_DIED",nil,add)
guids.nameplate1=nil
send("NAME_PLATE_UNIT_REMOVED","nameplate1")
step(0.1)
assert(btn.C.dead and btn.C.pctText:GetText()=="0%")
finish(653,0)
assert(not btn.C.dead and btn.C.awaiting and not btn.C.guid,"death persisted across a wipe")
start(653)
local fresh="Creature-0-1-532-1-19874-11"
log("SWING_DAMAGE",fresh,player)
assert(btn.C.guid==fresh and not btn.C.awaiting and not btn.C.dead,"new guest missing without a nameplate")
finish(653,0)
print("PASS same seven reserved buttons after death and wipe with no nameplates")
enter("卡拉赞","宴会厅")
local g=see(1,"19874",20,90)
step(0.02)
hp[g]=87
send("UNIT_HEALTH","nameplate1")
step(0.25)
assert(btn.C.hp:GetValue()==87,"throttled last HP change was dropped")
print("PASS last health update after burst")
print("Integration passed (WoW and Ace mocked; macro execution not simulated)")
