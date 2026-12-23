-- Run from MultiBossTracker with Lua 5.1. Drive the registered /mbt command,
-- including the real ClickCast bindings and DotDispatcher aura reader.
local MBT, addon, lines = {}, {}, {}
local locked, now = false, 100
local mob = "Creature-0-1-532-1-19873-01"
local twin = "Creature-0-1-532-1-19873-02"
local boss = "Creature-0-1-532-1-15687-01"
local name = "克里斯宾·费伦斯伯爵"
local units, raw = {target=mob, mouseover=boss}, {[mob]=name, [twin]=name, [boss]="莫罗斯"}
function InCombatLockdown() return locked end
function GetTime() return now end
function UnitExists(u) return units[u]~=nil end
function UnitName(u) return raw[units[u]] end
function UnitGUID(u) return units[u] end
function GetZoneText() return "卡拉赞" end
function GetSubZoneText() return "宴会厅" end
function GetBuildInfo() return "3.80.2", "71312", "Dec 2026", 38002 end
C_AddOns={GetAddOnMetadata=function(key,tag)
    assert(key=="MultiBossTracker" and tag=="Version"); return "test-version"
end}
function strsplit(sep,s)
    local t={}
    for word in s:gmatch("[^"..sep.."]+") do t[#t+1]=word end
    return unpack(t)
end
function LibStub(lib)
    if lib=="AceAddon-3.0" then return {NewAddon=function() return addon end} end
    if lib=="AceDB-3.0" then return {New=function(_,_,defaults)
        return {profile=defaults.profile,RegisterCallback=function() end}
    end} end
end
function addon:RegisterChatCommand(key,callback) assert(key=="mbt"); self.cmd=callback end
function addon:Print(msg) lines[#lines+1]=msg end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
function geterrorhandler() return error end
local function loadModule(path) assert(loadfile(path..".lua"))("MultiBossTracker",MBT) end
loadModule("Core")
loadModule("ClickCast")
loadModule("Dispatchers/DotDispatcher")
MBT.BossFrames={}
addon:OnInitialize()
local function command(input, expected, forbidden)
    lines={}
    addon.cmd(input)
    local text=table.concat(lines,"\n")
    for _,s in ipairs(expected or {}) do assert(text:find(s,1,true),input.." missing "..s.."\n"..text) end
    for _,s in ipairs(forbidden or {}) do assert(not text:find(s,1,true),input.." leaked "..s.."\n"..text) end
end
local function row(key,id,guid,bind)
    local b={npcID=id, guid=guid, attrs={}, dotSlots={}, targetName=bind, shown=true}
    function b:IsShown() return self.shown end
    function b:SetAttribute(k,v) assert(not locked); self.attrs[k]=v end
    function b:GetAttribute(k) return self.attrs[k] end
    MBT.BossFrames[key]=b
    MBT.SetupSecureFrame(b, {tLClick={sSpell="target"}, tSRClick={sSpell="腐蚀术"},
        tC4Click={sSpell="focus"}, tA5Click={sSpell="petattack"}},bind)
    return b
end
local a=row("A","15687",boss,"莫罗斯")
row("B","19875",nil,"未到场").awaiting=true
row("C","19872",nil,"旧行").shown=false
row("D","19874",nil,"拉弗").lost=true
row("E","17007",nil,"吉拉").dead=true
local j=row("J","19873",mob,"旧译名")
j.realName=name
function MBT.GetCurrentEncounter() return 654 end
function MBT.GetBoundEncounter() return 653 end
function MBT.GetPendingEncounter() return 654 end
locked=true
assert(#lines==0,"startup diagnostics must be silent")
command("roster", {"卡拉赞","宴会厅","653","654","待确认","失去","死亡","19873",name,"旧译名"},{"旧行"})
command("check", {"test-version","71312","锁定","未记录","姓名不一致",name,"旧译名","鼠标","莫罗斯","姓名一致"})
a.attrs.macrotext1 = nil
command("check",{"左键未绑定"})
a.attrs.macrotext1 = "/targetexact 过期绑定"
command("check",{"绑定「过期绑定」"},{"姓名一致"})
a.attrs.macrotext1 = "/targetexact 莫罗斯"
MBT._lastClickedFrameID, MBT._lastClickedTime="J",98.2
command("check",{"J","1.8"})
command("showmacro j", {"/targetexact 旧译名"},{"腐蚀术","/focus","/petattack"})
command("  showmacro J SHIFT  ", {"右键","腐蚀术"},{"petattack","/focus"})
command("showmacro j ctrl",{"侧键4","/focus"})
command("showmacro j alt",{"侧键5","/petattack"})
command("showmacro",{"莫罗斯"})
command("showmacro c",{"隐藏"},{"旧行"})
command("showmacro k",{"A-J"})
command("showmacro j bogus",{"shift/ctrl/alt"})
command("where",{"卡拉赞","19873"})
local data={tDotAuras={[47813]="Corruption",[47843]="Unstable Affliction",[59164]="Haunt"},
    tSpellsInfos={Corruption={sSlotName="Corruption",bEnabled=true},
        ["Unstable Affliction"]={sSlotName="Immolation",bEnabled=true},
        Haunt={sSlotName="Haunt",bEnabled=true}}}
MBT.formattedClassData=data
MBT:FireEvent("MultiBossTracker_ClassData_Formatted",data)
function UnitDebuff(unit,i)
    assert(unit=="target")
    if i==1 then return "腐蚀术",1,1,nil,18,108,"player",nil,nil,47813 end
    if i==2 then return "鬼影缠身",1,1,nil,12,106,"player",nil,nil,59164 end
end
j.dotSlots={
    Corruption={spellID=47813,spellName="Corruption",sourceKind="估算",expirationTime=118,
        targetGUID=mob,isActive=true},
    Immolation={spellID=47843,spellName="Unstable Affliction",sourceKind="实测",expirationTime=99,
        targetGUID=mob,isActive=true},
}
command("dotdebug",{"47813","8.0","18.0","+10.0","估算","47843","过期","实测"})
if MBT.ReadTrackedAuras then command("dotdebug",{"59164","无计时","6.0"}) end
j.dotSlots.Immolation.isActive=false
j.dotSlots.Immolation.expirationTime=nil
j.dotSlots.Immolation.sourceKind=nil
command("dotdebug",{"47843","已过期或移除"})
j.dotSlots.Corruption.expirationTime=107
command("dotdebug",{"-1.0"})
j.dotSlots.Corruption.targetGUID=twin
command("dotdebug",{"GUID 不同"},{"-1.0"})
j.dotSlots.Corruption.targetGUID=mob
units.target=twin
command("check",{"GUID 不同"})
command("dotdebug",{"GUID 不同"},{"-1.0"})
units.target=nil
command("dotdebug",{"先选"})
command("check",{"鼠标","莫罗斯"})
units.target="Player-1-01"
command("check",{"未匹配可见框体"})
units.target=nil
units.mouseover=nil
command("check",{"没有目标"})
MBT.BossFrames={}
command("roster",{"没有可见"})
assert(locked and a.bossName=="莫罗斯" and j.bossName=="旧译名")
print("PASS diagnostics: roster, check, dotdebug, showmacro, where, stale GUIDs and missing data")
