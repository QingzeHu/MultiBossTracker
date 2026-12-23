-- Player Cast Tracker
-- 把玩家自己施放的法术进度显示在对应 boss 框体的顶部条上。
--
-- 解决多目标点击施法时的"我现在的 cast 是对着哪只？"困惑：
--   情景：点 boss A 放影箭（2.5s），施法过程中点 boss B 排队上 dot，
--   再点 boss C —— 中间手忙脚乱时容易忘记 A 的影箭还没落地。
--   现在 A 框体顶部的青条会一直填到 cast 结束，告诉你"还在 A 这边"。
--
-- 信号链：UNIT_SPELLCAST_SENT(target, ...) 给我们 cast 的目标名（本地化），
-- 匹配 btn.targetName 找到对应 boss 框，开始/结束/取消视觉条。
local addonName, MBT = ...

local pendingTargetName, pendingCastGUID   -- 最近一次 SENT 的目标名（本地化字符串）
local activeBtn = nil           -- 当前正在显示 cast 进度的框体
local activeCastGUID = nil      -- 当前正在显示的那次 cast 的 GUID
                                -- 用来过滤"读条过程中乱按其他技能"产生的 FAILED 事件 ——
                                -- 那个 FAILED 是给被拒的第二个 cast 的，不能拿来关当前在跑的条

-- 按本地化名字找当前可见的 boss 框
local function findFrameByName(name)
    if not name or name == "" then return nil end
    local target, match = UnitGUID("target")
    for _, fid in ipairs(MBT.FRAME_IDS) do
        local btn = MBT.BossFrames[fid]
        if btn:IsShown() and not btn.dead and (btn.realName == name or btn.targetName == name) then
            if target and btn.guid == target then return btn end
            if not match or (not match.guid and btn.guid) then match = btn end
        end
    end
    return match
end

-- 点击施法宏可能已恢复之前的目标。引导条与玩家施法条都使用 SENT 中的目标。
function MBT.SentCastFrame(castGUID)
    if castGUID and pendingCastGUID and castGUID ~= pendingCastGUID then return nil end
    return findFrameByName(pendingTargetName)
end

local function startCastVisual(btn, duration)
    if not btn or not btn.playerCast then return end
    duration = math.max(duration or 0.001, 0.001)
    local pc = btn.playerCast
    pc.flash = nil
    pc:SetMinMaxValues(0, duration)
    pc:SetValue(0)
    pc.startTime = GetTime()
    pc.duration = duration
    pc.reverse = false
    pc:Show()
    if MBT.UpdateBossCastTextPosition then MBT.UpdateBossCastTextPosition(btn) end
    pc:SetScript("OnUpdate", function(self)
        local elapsed = GetTime() - self.startTime
        if elapsed >= self.duration then
            self:SetValue(self.reverse and 0 or self.duration)
            self:Hide()
            self:SetScript("OnUpdate", nil)
            -- 玩家条收起后，把 boss 施法名挪回中心
            if MBT.UpdateBossCastTextPosition then MBT.UpdateBossCastTextPosition(btn) end
            return
        end
        if self.reverse then
            self:SetValue(self.duration - elapsed)
        else
            self:SetValue(elapsed)
        end
    end)
end

-- 引导法术：填充方向反过来（剩余时间随条递减）
local function startChannelVisual(btn, duration)
    startCastVisual(btn, duration)
    if btn and btn.playerCast then
        btn.playerCast.reverse = true
        btn.playerCast:SetValue(duration)
    end
end

local function stopCastVisual(btn)
    if not btn or not btn.playerCast then return end
    btn.playerCast.flash = nil
    btn.playerCast:Hide()
    btn.playerCast:SetScript("OnUpdate", nil)
    if MBT.UpdateBossCastTextPosition then MBT.UpdateBossCastTextPosition(btn) end
end

function MBT.StopPlayerCast(btn)
    stopCastVisual(btn)
    if activeBtn == btn then activeBtn, activeCastGUID = nil, nil end
end

-- 瞬发技能短暂闪烁，到点只收掉本次闪烁。
local function flashCastVisual(btn)
    if not btn or not btn.playerCast then return end
    local pc = btn.playerCast
    pc:SetMinMaxValues(0, 1)
    pc:SetValue(1)
    pc.reverse = false
    pc:Show()
    pc:SetScript("OnUpdate", nil)
    if MBT.UpdateBossCastTextPosition then MBT.UpdateBossCastTextPosition(btn) end
    local flash = {}
    pc.flash = flash
    C_Timer.After(0.25, function()
        if pc.flash == flash and pc:IsShown() then
            pc:Hide()
            if MBT.UpdateBossCastTextPosition then MBT.UpdateBossCastTextPosition(btn) end
        end
    end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("UNIT_SPELLCAST_SENT")
f:RegisterEvent("UNIT_SPELLCAST_START")
f:RegisterEvent("UNIT_SPELLCAST_STOP")
f:RegisterEvent("UNIT_SPELLCAST_FAILED")
f:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
f:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
f:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")

f:SetScript("OnEvent", function(_, event, unit, arg2, arg3)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then
        pendingTargetName, pendingCastGUID = arg2, arg3
        return
    end
    if not (MBT.db and MBT.db.profile and MBT.db.profile.bShowPlayerCast) then return end

    -- 其他所有 UNIT_SPELLCAST_* 事件的 arg 排列都是：unit, castGUID, spellID
    local castGUID = arg2

    if event == "UNIT_SPELLCAST_START" then
        local btn = MBT.SentCastFrame(castGUID)
        if btn then
            local _, _, _, startMS, endMS = UnitCastingInfo("player")
            local duration = (endMS and startMS) and (endMS - startMS) / 1000 or 1.5
            stopCastVisual(activeBtn)
            startCastVisual(btn, duration)
            activeBtn = btn
            activeCastGUID = castGUID
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        local btn = MBT.SentCastFrame(castGUID)
        if btn then
            local _, _, _, startMS, endMS = UnitChannelInfo("player")
            local duration = (endMS and startMS) and (endMS - startMS) / 1000 or 1.5
            stopCastVisual(activeBtn)
            startChannelVisual(btn, duration)
            activeBtn = btn
            activeCastGUID = castGUID
        end
    elseif event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        -- 关键修复：只对当前显示中的那次 cast 的事件做反应。
        -- 读条过程中乱按第二个施法技能，那个被拒的 cast 也会冒出 FAILED ——
        -- 不过滤就会把还在跑的第一条 cast 给收掉。
        if activeCastGUID and castGUID and castGUID ~= activeCastGUID then return end
        stopCastVisual(activeBtn)
        activeBtn = nil
        activeCastGUID = nil
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if activeBtn and activeCastGUID and castGUID == activeCastGUID then
            -- 当前显示中的 cast 完成：bar 已经填满，直接收掉
            stopCastVisual(activeBtn)
            activeBtn = nil
            activeCastGUID = nil
            pendingTargetName = nil
        elseif not activeBtn then
            -- 瞬发：SENT 后没 START，直接 SUCCEEDED —— 闪一下表示"刚落到这只 boss 上"
            local btn = MBT.SentCastFrame(castGUID)
            if btn then flashCastVisual(btn) end
            pendingTargetName = nil
        end
        -- 否则：有 activeBtn 但 GUID 不匹配 —— 别的瞬发法术成功了（比如读条期间的 off-GCD），
        -- 不要影响当前正在跑的 cast 视觉条
    end
end)

-- 用户从设置里关闭时，立刻收掉当前显示的条
MBT:RegisterMDFEvent("STATUS", function()
    if not (MBT.db.profile.bShowPlayerCast) and activeBtn then
        stopCastVisual(activeBtn)
        activeBtn = nil
        activeCastGUID = nil
    end
end)
