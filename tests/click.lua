-- Run from the addon's root with Lua 5.1. Exercise the real attributes and macro
-- strings. This model assumes /cleartarget remembers the last non-empty target
-- and conditions read the live target on each line. Check those in game as well.
local locked, original, regen = false, nil, {}
local boss, other, friend, history = "卡翠欧娜·冯因迪女伯爵", "莫罗斯", "队友", "历史目标"
local events, MBT = {}, {}
function MBT:RegisterMDFEvent(key, fn) events[key] = fn end
function InCombatLockdown() return locked end
function UnitExists(unit) return unit == "target" and original ~= nil end
function CreateFrame()
    local f = {}
    function f:RegisterEvent(event) assert(event=="PLAYER_REGEN_ENABLED"); regen[self]=true end
    function f:UnregisterAllEvents() regen[self]=nil end
    function f:UnregisterEvent() regen[self]=nil end
    function f:SetScript(_, fn) self.callback = fn end
    return f
end
function SecureHandlerWrapScript(frame, script, owner, body)
    assert(not locked and script == "OnClick" and not frame.pre)
    frame.pre = assert(loadstring("return function(self, button, down) "..body.." end"))()
    setfenv(frame.pre, {UnitExists=UnitExists})
end
assert(loadfile("ClickCast.lua"))("MultiBossTracker", MBT)
local btn = {frameID="C", attrs={}}
function btn:SetAttribute(key, value)
    assert(not locked, "insecure SetAttribute in combat")
    self.attrs[key] = value
end
function btn:GetAttribute(key) return self.attrs[key] end
MBT.BossFrames = {C=btn}
local mouse = {"LeftButton","RightButton","MiddleButton","Button4","Button5"}
for i=1,5 do btn:SetAttribute("*type"..i, "macro") end

-- Resolve SecureActionButton's exact modifier and virtual button names.
local function click(i, mod)
    local button = mouse[i]
    if btn.pre then button = btn:pre(button, false) or button end
    local suffix = (button == mouse[i]) and tostring(i) or ("-"..button)
    local prefix = mod == "" and "" or mod.."-"
    local function attr(key)
        return btn:GetAttribute(prefix..key..suffix) or btn:GetAttribute("*"..key..suffix)
            or btn:GetAttribute(prefix..key.."*") or btn:GetAttribute("*"..key.."*") or btn:GetAttribute(key)
    end
    if attr("type") == "macro" then return attr("macrotext") or "" end
    return ""
end

-- A failed /targetexact preserves its input. A bare /cast (even with no
-- target) is observable and can open the targeting cursor or auto-cast.
local function run(macro, disposition, mod, clearBlocked)
    local unit, last, effects = original, history, {}
    local function selectUnit(nextTarget)
        if unit and unit ~= nextTarget then last = unit end
        unit = nextTarget
    end
    local function matches(condition)
        local hostile = unit and unit ~= "player" and unit ~= friend
            and not (unit == boss and disposition == "friendly")
        local allowed = {["@target"]=true, exists=unit~=nil, noexists=not unit,
            harm=not not hostile, help=unit~=nil and not hostile,
            nodead=not (unit == boss and disposition=="dead"), nomod=mod==""}
        for key in condition:gmatch("[^,]+") do
            if key:sub(1,4) == "mod:" then
                if key:sub(5) ~= mod then return false end
            else
                assert(allowed[key] ~= nil, "unexpected condition "..key)
                if not allowed[key] then return false end
            end
        end
        return true
    end
    for line in macro:gmatch("[^\n]+") do
        local cmd, args = line:match("^/(%w+)%s*(.*)")
        local condition, arg = args:match("^%[([^%]]+)%]%s*(.*)")
        arg = arg or args
        if not condition or matches(condition) then
            if cmd == "cleartarget" then
                if not clearBlocked then selectUnit(nil) end
            elseif cmd == "stopmacro" then break
            elseif cmd == "tar" and arg == "player" then selectUnit("player")
            elseif cmd == "targetexact" then
                if arg == boss and disposition ~= "absent" then selectUnit(boss) end
            elseif cmd == "targetlasttarget" then selectUnit(last)
            elseif cmd == "focus" or cmd == "petattack" or cmd == "cast" then
                effects[#effects+1] = cmd..":"..arg..":"..tostring(unit)
            else error("unexpected command "..line) end
        end
    end
    return unit, table.concat(effects, ",")
end
local checks=0
local function verify(i,mod,start,disposition,expectedTarget,expectedEffects,blocked)
    original = start
    locked = true
    local macro = click(i,mod)
    local target,effects = run(macro,disposition,mod,blocked)
    locked = false
    local context = ("button=%s mod=%s start=%s guest=%s\n%s\n"):format(
        i,mod,tostring(start),disposition,macro)
    assert(effects == expectedEffects, context.."effects "..effects.." expected "..expectedEffects)
    assert(target == expectedTarget, context.."target "..tostring(target).." expected "..tostring(expectedTarget))
    assert(#macro<=255, "oversized click macro")
    checks=checks+1
end

-- This fails on the former implementation: missing guest casts on Moroes.
MBT.SetupSecureFrame(btn, {tLClick={sSpell="腐蚀术"}}, boss)
verify(1,"",other,"absent",other,"")

local bindings = {
    tLClick={sSpell="target"}, tSLClick={sSpell="痛苦诅咒"},
    tCLClick={sSpell="focus"}, tALClick={sSpell="petattack"},
    tRClick={sSpell="focus"}, tMClick={sSpell="暗言术：痛"},
    t4Click={sSpell="petattack"}, t5Click={sSpell="嗜灵疫病"},
}
MBT.SetupSecureFrame(btn,bindings,boss)
local actions = {
    {1,"shift","cast:痛苦诅咒:"}, {1,"ctrl","focus::"}, {1,"alt","petattack::"},
    {2,"","focus::"}, {3,"","cast:暗言术：痛:"}, {4,"","petattack::"}, {5,"","cast:嗜灵疫病:"},
}
for _, value in ipairs({other,friend,"player",false,boss}) do
    local start=value or nil
    verify(1,"",start,"live",boss,"")
    if start ~= boss then verify(1,"",start,"absent",start,"") end
    verify(1,"alt-shift",start,"live",start,"")
    verify(2,"ctrl",start,"live",start,"")
    for _, v in ipairs(actions) do
        verify(v[1],v[2],start,"live",start,v[3]..boss)
        if start ~= boss then
            for _, state in ipairs({"absent","dead","friendly"}) do
                verify(v[1],v[2],start,state,start,"")
            end
        end
        if start==other then verify(v[1],v[2],start,"absent",start,"",true) end
    end
end
-- Diagnostic reads must agree with the actual current secure click.
for _, value in ipairs({other,false}) do
    original=value or nil
    assert(MBT.GetClickMacro(btn,1)==click(1,""))
    for _, v in ipairs(actions) do assert(MBT.GetClickMacro(btn,v[1],v[2])==click(v[1],v[2])) end
end
-- Malformed or empty names/skills cannot append a second command, or fall
-- through to an old binding after editing settings.
for _,bad in ipairs({"","   ","a\n/cast 其他","a;其他","[@player] 神圣之火",string.rep("a",1024)}) do
    MBT.SetupSecureFrame(btn,{tRClick={sSpell=bad}},boss)
    verify(2,"",other,"live",other,"")
    MBT.SetupSecureFrame(btn,bindings,bad)
    verify(2,"",other,"live",other,"")
end
-- Changing bindings while locked must not reinstall a previous encounter
-- after the zone dispatcher has switched to a new one.
MBT.formattedClassData = {tCastingModeBindings=bindings}
MBT.lastZoneData = {C={sTarName=other}}
MBT.RefreshAllClickCast(MBT.lastZoneData)
locked=true
events.MultiBossTracker_ClassData_Formatted()
events.MultiBossTracker_ClassData_Formatted()
locked=false
MBT.lastZoneData={C={sTarName=boss}}
events.MultiBossTracker_RefreshClickCast(nil,MBT.lastZoneData)
for f in pairs(regen) do f:callback("PLAYER_REGEN_ENABLED") end
verify(1,"",other,"live",boss,"")
MBT.RefreshAllClickCast({})
verify(1,"",other,"live",other,"")
assert(not btn.bossName)
-- Every old t[modifier][button]Click key reaches its own spell. Unbinding an
-- action must discard it even if the corresponding unmodified binding exists.
local all = {}
for _,prefix in ipairs({"", "S", "C", "A"}) do
    for _,suffix in ipairs({"L","R","M","4","5"}) do
        all["t"..prefix..suffix.."Click"] = {sSpell="测试"..prefix..suffix}
    end
end
MBT.SetupSecureFrame(btn,all,boss)
for i,suffix in ipairs({"L","R","M","4","5"}) do
    for mod,prefix in pairs({[""]="",shift="S",ctrl="C",alt="A"}) do
        for _,start in ipairs({other,false}) do
            verify(i,mod,start or nil,"live",start or nil,"cast:测试"..prefix..suffix..":"..boss)
        end
    end
end
MBT.SetupSecureFrame(btn,bindings,boss)
verify(3,"shift",other,"live",other,"")
verify(5,"alt",nil,"live",nil,"")
events.MultiBossTracker_ChangeZone(nil,"",nil)
verify(1,"",other,"live",other,"")
-- Older clients lacking virtual-button support must never select history.
SecureHandlerWrapScript=nil
btn={frameID="A",attrs={},SetAttribute=btn.SetAttribute,GetAttribute=btn.GetAttribute}
for i=1,5 do btn:SetAttribute("*type"..i,"macro") end
MBT.SetupSecureFrame(btn,bindings,boss)
verify(1,"",nil,"live",boss,"")
verify(1,"shift",nil,"live",nil,"")
verify(1,"shift",other,"live",other,"cast:痛苦诅咒:"..boss)
verify(1,"shift",other,"absent",other,"")
-- A client rejecting the optional wrapper must not abort setup for every row.
SecureHandlerWrapScript=function() error("unsupported wrapper") end
btn={frameID="B",attrs={},SetAttribute=btn.SetAttribute,GetAttribute=btn.GetAttribute}
for i=1,5 do btn:SetAttribute("*type"..i,"macro") end
MBT.SetupSecureFrame(btn,bindings,boss)
verify(1,"",nil,"live",boss,"")
verify(1,"shift",other,"absent",other,"")
print("PASS click: "..checks.." macro simulations plus diagnostics and deferred refresh")
