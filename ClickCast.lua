-- ClickCast: one action per button and modifier. All macros are bound out of combat.
local _, MBT = ...

local buttons = {"L", "R", "M", "4", "5"}
local emptySuffix = {
    "-emptyLeftButton", "-emptyRightButton", "-emptyMiddleButton", "-emptyButton4", "-emptyButton5",
}
local modifiers = {[""] = "", shift = "S", ctrl = "C", alt = "A"}

-- A binding is a single spell name, never a second command or macro branch.
local function nameOnly(value)
    if type(value) ~= "string" or value:find("[%c%[%];]") then return nil end
    local name = value:match("^%s*(.-)%s*$")
    if name ~= "" then return name end
end

local function buildPair(action, bossName)
    action = nameOnly(action)
    if not bossName or not action then return nil, nil end
    local target = "/targetexact " .. bossName
    if action == "target" then return target, target end

    -- /targetexact leaves the previous target selected when the NPC is absent.
    -- Clear first. Even if clearing is blocked, never act on the previous target.
    -- Explicit @target avoids the client's self-cast and focus-cast modifiers.
    local guard = " [@target,exists,harm,nodead]"
    local command
    if action == "petattack" or action == "focus" then
        command = "/" .. action .. guard
    else
        command = "/cast" .. guard .. " " .. action
    end
    local body = target .. "\n" .. command
    local restore = "/cleartarget\n/stopmacro [exists]\n" .. body .. "\n/targetlasttarget"
    local clear = body .. "\n/cleartarget"
    return restore, clear
end

-- A player with no target may still have a last target. Use a virtual button
-- for that case, so we never pull an unrelated unit out of history. The secure
-- wrapper only routes clicks; it doesn't write attributes or call addon code.
local routeClick = [[
    if not UnitExists("target") then return "empty" .. button end
]]

local function macroKey(modifier, suffix)
    return (modifier == "" and "" or modifier .. "-") .. "macrotext" .. suffix
end

-- Read the attribute that would be used for the current target state.
function MBT.GetClickMacro(btn, i, modifier)
    modifier = (modifier or ""):lower():gsub("%-$", "")
    if not btn or not buttons[i] or not modifiers[modifier] then return "" end
    local suffix = btn.mbtClickWrapped and not UnitExists("target") and emptySuffix[i] or i
    return btn:GetAttribute(macroKey(modifier, suffix)) or ""
end

local function SetupSecureFrame(btn, bindings, bossName)
    if not btn or InCombatLockdown() then return end
    bossName = nameOnly(bossName)
    if bossName and btn.mbtClickWrapped == nil then
        btn.mbtClickWrapped = SecureHandlerWrapScript
            and pcall(SecureHandlerWrapScript, btn, "OnClick", btn, routeClick) or false
        if btn.mbtClickWrapped then
            for _, suffix in ipairs(emptySuffix) do
                btn:SetAttribute("*type" .. suffix, "macro")
            end
        end
    end
    btn.bossName = bossName
    for i, button in ipairs(buttons) do
        for modifier, prefix in pairs(modifiers) do
            local binding = bindings and bindings["t" .. prefix .. button .. "Click"]
            local action = type(binding) == "table" and binding.sSpell
            local restore, clear = buildPair(action, bossName)
            if not btn.mbtClickWrapped and restore and clear ~= restore then
                -- No secure routing on this client. Don't pull a historical
                -- target when an action is attempted with no target selected.
                restore = "/stopmacro [noexists]\n" .. restore
            end
            -- An accidentally pasted block in the skill field could truncate
            -- the restore line. Never install a partial RunMacroText command.
            if restore and #restore > 1023 then restore, clear = nil, nil end
            btn:SetAttribute(macroKey(modifier, i), restore)
            btn:SetAttribute(macroKey(modifier, emptySuffix[i]), clear)
        end
    end
end
MBT.SetupSecureFrame = SetupSecureFrame

local pending
local function RefreshAll(zoneData)
    if InCombatLockdown() then
        if not pending then
            pending = CreateFrame("Frame")
            pending:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                -- The active zone or encounter might have changed since the request.
                RefreshAll(MBT.lastZoneData)
            end)
        end
        pending:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local class = MBT.formattedClassData
    local bindings = class and class.tCastingModeBindings
    for fid, btn in pairs(MBT.BossFrames) do
        local slot = zoneData and zoneData[fid]
        if slot or btn.bossName then
            SetupSecureFrame(btn, bindings, slot and slot.sTarName)
        end
    end
end
MBT.RefreshAllClickCast = RefreshAll

MBT:RegisterMDFEvent("MultiBossTracker_RefreshClickCast", function(_, zoneData)
    RefreshAll(zoneData)
end)

MBT:RegisterMDFEvent("MultiBossTracker_ClassData_Formatted", function()
    if MBT.lastZoneData then RefreshAll(MBT.lastZoneData) end
end)

-- Layout hides the whole container without firing RefreshClickCast on exit.
MBT:RegisterMDFEvent("MultiBossTracker_ChangeZone", function(_, _, zoneData)
    if not zoneData then RefreshAll(nil) end
end)
