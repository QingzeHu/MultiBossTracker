-- Zone Data: T7 (泰坦怀旧时光 P7 — 卡拉赞 / 格鲁尔的巢穴 / 玛瑟里顿的巢穴)
-- NPCID / 中文名核对自 Wowhead TBC 数据（dataEnv=5）；遭遇战编号与 DBM-Raids-BC 交叉核对。
-- 主区域 + encounter 链兜底，战前可用目标 / 名牌 / 悬浮纠正进度；特殊房间直接按子区域出框。
-- 尚未在泰坦 P7 团本内实测，服务器若更换 NPCID，可用 /mbt where 核对。
local addonName, MBT = ...

local bIsHorde = (UnitFactionGroup("player") == "Horde")
local tKarazhan = {
    iStartingFight = 652,
    [652] = { -- 猎手阿图门：午夜 → 徒步阿图门 → 骑乘阿图门，后两者同名但 NPCID 不同
        ["A"] = { sNPCID = "16151", sTarName = "Midnight",             iIcon = 132261 },
        ["B"] = { sNPCID = "15550", sTarName = "Attumen the Huntsman", iIcon = 132355 },
        ["C"] = { sNPCID = "16152", sTarName = "Attumen the Huntsman", iIcon = 132355 },
        iNextEncounter = 653,
    },
    [653] = { -- 莫罗斯：A 固定，六选四，未确认完整阵容时保留全部随从
        bDynamicRoster = true,
        iExpectedAdds = 4,
        ["A"] = { sNPCID = "15687", sTarName = "Moroes",                    iIcon = 132320 },
        ["B"] = { sNPCID = "19875", sTarName = "Baroness Dorothea Millstipe", iIcon = 136207 },
        ["C"] = { sNPCID = "19874", sTarName = "Baron Rafe Dreuger",         iIcon = 135873 },
        ["D"] = { sNPCID = "19872", sTarName = "Lady Catriona Von'Indi",     iIcon = 135987 },
        ["E"] = { sNPCID = "17007", sTarName = "Lady Keira Berrybuck",       iIcon = 135920 },
        ["F"] = { sNPCID = "19876", sTarName = "Lord Robin Daris",           iIcon = 132355 },
        ["G"] = { sNPCID = "19873", sTarName = "Lord Crispin Ference",       iIcon = 132341 },
        iNextEncounter = 654,
    },
    [654] = {
        ["A"] = { sNPCID = "16457", sTarName = "Maiden of Virtue", iIcon = 135920 },
        iNextEncounter = 655,
    },
    [655] = { -- 歌剧院三种剧目共用同一个 encounter ID
        -- 不使用动态阵容：罗密欧、托托、巫婆会在战斗中才出现，安全框必须事先保留。
        -- 共九个槽位；未上演的剧目可在「隐藏单位」中关闭。
        ["A"] = { sNPCID = "17521", sTarName = "The Big Bad Wolf", iIcon = 132225 },
        ["B"] = { sNPCID = "17534", sTarName = "Julianne",         iIcon = 135987 },
        ["C"] = { sNPCID = "17533", sTarName = "Romulo",           iIcon = 132355 },
        ["D"] = { sNPCID = "17535", sTarName = "Dorothee",         iIcon = 135932 },
        ["E"] = { sNPCID = "17543", sTarName = "Strawman",         iIcon = 133136 },
        ["F"] = { sNPCID = "17546", sTarName = "Roar",             iIcon = 132117 },
        ["G"] = { sNPCID = "17547", sTarName = "Tinhead",          iIcon = 133070 },
        ["H"] = { sNPCID = "17548", sTarName = "Tito",             iIcon = 132225 },
        ["I"] = { sNPCID = "18168", sTarName = "The Crone",        iIcon = 136051 },
        iNextEncounter = 656,
    },
    [656] = {
        ["A"] = { sNPCID = "15691", sTarName = "The Curator",  iIcon = 132996 },
        ["B"] = { sNPCID = "17096", sTarName = "Astral Flare", iIcon = 136096 },
        iNextEncounter = 657,
    },
    [657] = {
        ["A"] = { sNPCID = "15688", sTarName = "Terestian Illhoof", iIcon = 136172 },
        ["B"] = { sNPCID = "17229", sTarName = "Kil'rek",           iIcon = 136218 },
        ["C"] = { sNPCID = "17248", sTarName = "Demon Chains",      iIcon = 136243 },
        iNextEncounter = 658,
    },
    [658] = {
        ["A"] = { sNPCID = "16524", sTarName = "Shade of Aran",      iIcon = 135932 },
        ["B"] = { sNPCID = "17167", sTarName = "Conjured Elemental", iIcon = 135862 },
        iNextEncounter = 659,
    },
    [659] = {
        ["A"] = { sNPCID = "15689", sTarName = "Netherspite", iIcon = 134153 },
        iNextEncounter = 660,
    },
    [660] = { -- 国际象棋：只追踪敌方国王；棋子的操控仍使用游戏自身的棋盘技能
        ["A"] = { sNPCID = bIsHorde and "21684" or "21752",
                  sTarName = bIsHorde and "King Llane" or "Warchief Blackhand",
                  iIcon = 132269 },
        iNextEncounter = 661,
    },
    [661] = {
        ["A"] = { sNPCID = "15690", sTarName = "Prince Malchezaar", iIcon = 136172 },
    },
    [662] = { -- 夜之魇为召唤首领，可任意时机打，不强接在王子后面
        ["A"] = { sNPCID = "17225", sTarName = "Nightbane",         iIcon = 134155 },
        ["B"] = { sNPCID = "17261", sTarName = "Restless Skeleton", iIcon = 134187 },
    },
}

local tGruul = {
    iStartingFight = 649,
    [649] = { -- 莫加尔大王 + 四议会成员
        ["A"] = { sNPCID = "18831", sTarName = "High King Maulgar",   iIcon = 132355 },
        ["B"] = { sNPCID = "18836", sTarName = "Blindeye the Seer",   iIcon = 135987 },
        ["C"] = { sNPCID = "18835", sTarName = "Kiggler the Crazed",  iIcon = 136051 },
        ["D"] = { sNPCID = "18834", sTarName = "Olm the Summoner",    iIcon = 136218 },
        ["E"] = { sNPCID = "18832", sTarName = "Krosh Firehand",      iIcon = 135932 },
        iNextEncounter = 650,
    },
    [650] = {
        ["A"] = { sNPCID = "19044", sTarName = "Gruul the Dragonkiller", iIcon = 134154 },
    },
}

-- TBC Classic 使用另一组 encounter 编号；别名共用同一阵容，兼容两套事件编号。
for modern, original in pairs({
    [2444] = 652, [2445] = 653, [2446] = 654, [2447] = 655,
    [2448] = 656, [2449] = 657, [2450] = 658, [2451] = 659,
    [2452] = 660, [2453] = 661, [2454] = 662,
}) do
    tKarazhan[modern] = tKarazhan[original]
end
tGruul[2455] = tGruul[649]
tGruul[2456] = tGruul[650]

local tMagtheridon = { -- 整个副本只有一场战斗，直接出框，不依赖开战事件
    ["A"] = { sNPCID = "17257", sTarName = "Magtheridon",        iIcon = 136172 },
    ["B"] = { sNPCID = "17256", sTarName = "Hellfire Channeler", iIcon = 136209 },
    ["C"] = { sNPCID = "17454", sTarName = "Burning Abyssal",    iIcon = 135830 },
}

local tZonesData = {}
tZonesData.sName = "T7"
tZonesData.tBlacklistKey = "tT7"
tZonesData.tZones = {
    ["Karazhan"] = {
        Encounters = tKarazhan,
        -- 仅在卡拉赞内使用。客户端不报此子区时，仍走击杀推进和单位检测。
        tSubZoneEncounters = { ["宴会厅"] = 653, ["Banquet Hall"] = 653 },
    },
    ["Opera Hall"] = tKarazhan[655],
    ["Master's Terrace"] = tKarazhan[662],
    ["Servants' Quarters"] = { -- 地下室随机稀有首领三选一，无独立 encounter 编号
        -- 希亚其斯潜行，可能到开战才被发现；预留三个槽位，避免安全框在战斗中无法补建。
        ["A"] = { sNPCID = "16179", sTarName = "Hyakiss the Lurker",  iIcon = 136113 },
        ["B"] = { sNPCID = "16180", sTarName = "Shadikith the Glider", iIcon = 132182 },
        ["C"] = { sNPCID = "16181", sTarName = "Rokad the Ravager",   iIcon = 132224 },
    },
    ["Gruul's Lair"] = { ["Encounters"] = tGruul },
    ["Magtheridon's Lair"] = tMagtheridon,
    ["马瑟里顿的巢穴"] = tMagtheridon, -- 兼容常用写法；客户端标准译名为「玛瑟里顿的巢穴」
}

MBT:RegisterZonesSection(tZonesData)
