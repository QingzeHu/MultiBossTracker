# 多目标 Boss 追踪 (MultiBossTracker)

在泰坦怀旧时光服同时追踪最多 10 个目标的血量、DoT 和读条。使用原有按键和配置即可，升级无需重建档案。

## 莫罗斯和玛拉卡斯

- 识别到莫罗斯时，插件会提前绑定本体和六名候选嘉宾。灰色姓名和 `--` 表示尚未确认，按钮已预留。不需要逐个扫怪，也不用打开姓名板。玛拉卡斯的八名随从候选同理。
- 脱战时，确认四名不同的随从后只保留本体和这四名随从。手动隐藏的单位仍会隐藏。战斗中只更新原位置上的提示，避免移动鼠标下的按钮。
- 暂时看不到单位时，`~61%` 表示最后一次读到的血量。重新发现后自动恢复。点击仍需游戏能选中对应名字的单位。同名小怪共用一行时，血量和 DoT 优先跟踪当前选中的那一只。
- 副本进度、房间和可见单位都可以帮助识别遭遇。若战斗锁定时游戏才首次给出正确遭遇，已锁定的按钮保留原先的名字和动作，脱战自动切换。

## 界面预览

| 极简 | 标准 |
|---|---|
| ![极简模式](assets/minimal.png) | ![标准模式](assets/standard.png) |
| 单条窄血条 + 右侧 DoT，最省空间 | 头像 + 血条 + 施法条 + 下方 DoT 行 |

▶ 动画演示：[极简模式](assets/minimal.gif) · [标准模式](assets/standard.gif)

## 功能

### 核心
- 进入副本/主城自动识别区域，最多显示 10 个 boss 框体（A–J）
- 每个框体显示：boss 实时 3D 模型（可切换 2D 头像）、HP 条、Boss 施法条、玩家施法条、DoT 图标行
- **点击框体选中目标、设焦点、指挥宠物或施法**（左键 / 右键 / 中键 / 侧键 4 / 侧键 5 + Shift / Ctrl / Alt 修饰，每职业 20 个绑定槽）
- DoT 倒计时和层数优先采用本人施加的实际光环，无法读取时暂用估算并自动校准
- 当前 target 的框体高亮（HP 变亮 + 左侧金色竖条）

### 视觉提示
- **玩家自己的施法条** —— 顶部 4px 青条，多目标切换时一眼定位"当前 cast 在哪只 boss 上"
- **超出范围 / 面对目标** —— HP 内嵌右上角鲜黄文字提示，距离用 `IsSpellInRange`（自动跟天赋/雕文加成），朝向通过 `UI_ERROR_MESSAGE` 反应式捕捉
- **团长设置的团标** —— 星星 / 圈圈 / 菱形等标记叠在 boss 头像左上角（紧凑模式下贴在 target 黄竖线左侧），监听 `RAID_TARGET_UPDATE` 实时刷新
- **术士印记 combo glow** —— 单印记 6 层 → DoT 图标金色旋转火花；双印记同时 6 层 → 整框周长流动光圈（终结技信号）
- 满层提示由 [LibCustomGlow](https://github.com/Stanzilla/LibCustomGlow) 驱动，未来易扩展（pandemic 警告 / 低血提示 / cast target 高亮等）

### 自定义
- 极简 / 标准两种外观可切换
- 拖拽位置（多配置档独立保存）
- DoT 图标大小（16-48px）/ 倒计时字号 / 行间距 滑动调节（DoT 大小驱动整框尺寸）
- DoT 排序（每职业独立）+ DoT 黑名单（按需屏蔽）+ 隐藏单位（按副本阶段组织）
- 血量刷新间隔（默认 0.1 秒，DPS 关键判断）
- 各类显示开关：3D/2D 头像、Boss 施法条、玩家施法条、距离 / 朝向提示、团标、未上的 DoT 占位、小地图按钮

## 设置面板预览

| 总设置 | DoT 排序 |
|---|---|
| ![总设置](assets/screenshots/settings.png) | ![DoT 排序](assets/screenshots/dot-order.png) |
| 外观 / 显示 / 位置等通用选项 | 每职业独立的 DoT 左右顺序 |

| DoT 黑名单 | 点击施法 |
|---|---|
| ![DoT 黑名单](assets/screenshots/dot-blacklist.png) | ![点击施法](assets/screenshots/click-cast.png) |
| 屏蔽不想看的 DoT，按职业分组 | 鼠标按键 + 修饰键自由绑定 |

| 隐藏单位 | 配置保存与分享 |
|---|---|
| ![隐藏单位](assets/screenshots/hide-units.png) | ![导入导出](assets/screenshots/profile-share.png) |
| 按副本阶段勾选要隐藏的 boss / 小怪 | 配置档导出成字符串发给朋友 |

## 目录结构

```
MultiBossTracker/
├── MultiBossTracker.toc      # 插件清单
├── Core.lua                  # 入口 + AceDB + 事件总线
├── ClickCast.lua             # SecureActionButton 宏生成
├── Locale/                   # 中文本地化
├── Data/
│   ├── Classes/              # 各职业 DoT / 伤害咒语数据
│   └── Zones/                # 各副本 boss NPCID 数据库 (T1-T10)
├── Dispatchers/              # 事件派发层
│   ├── ZoneDispatcher.lua    # 区域 / 遭遇战切换
│   ├── DotDispatcher.lua     # 玩家光环与战斗日志校准
│   ├── CastDispatcher.lua    # NPC 施法监听
│   └── HealthUpdater.lua     # 共享单位索引与血量更新
├── Frames/                   # 框体 UI
├── Options/                  # 设置面板 (AceConfig)
└── Libs/                     # Ace3 依赖
```

## 斜杠命令

```
/mbt                  打开设置面板
/mbt where            显示当前区域和目标的 NPCID（用于排查）
/mbt roster           查看当前阵容、待确认单位与待切换的遭遇
/mbt check            核对目标名、绑定名、点击记录和客户端版本
/mbt dotdebug         对照目标上的游戏光环和框体剩余时间
/mbt showmacro [A-J] [shift|ctrl|alt]  查看指定按键组的宏
/mbt lock             锁定框体位置
/mbt unlock           解锁拖动
/mbt reset            复位到屏幕中央
```

## 技术备注

- **客户端适配**  在插件清单中声明时光服 38002 和原有的 50503。点击使用 SecureActionButtonTemplate，受保护的绑定和布局在脱战后更新。
- **DoT 时长**  同一 NPC ID 下按 GUID 区分实体。优先读取个人光环，以技能 ID 判断共用格子的当前法术。伤害和引导只触发核对。仅在没有实际数据时使用估算。
- **本地化**：内部数据用英文 key，运行时翻译为中文匹配 `GetSubZoneText()` 返回值。
- **事件总线**：自实现的 `MBT:FireEvent` / `MBT:RegisterMDFEvent` pub/sub。

## 第三方库

`Libs/` 下包含的所有第三方依赖，均通过 LibStub 加载：

| 库 | 用途 | 来源 |
|---|---|---|
| Ace3 全套（AceAddon / AceConfig / AceDB / AceEvent / AceTimer / AceConsole / AceGUI / AceDBOptions / CallbackHandler / LibStub）| 插件框架 | https://www.wowace.com/projects/ace3 |
| LibDataBroker-1.1 / LibDBIcon-1.0 | 小地图按钮 | https://github.com/tekkub/libdatabroker-1-1 |
| **LibCustomGlow-1.0** | 4 种风格的 glow 特效（PixelGlow / AutoCastGlow / ButtonGlow / ProcGlow），WeakAuras / ElvUI 同款 | https://github.com/Stanzilla/LibCustomGlow |

LibCustomGlow 调用方式（LCG = `LibStub("LibCustomGlow-1.0")`）：

```lua
LCG.AutoCastGlow_Start(frame, {r,g,b,a}, N, frequency, scale, xOff, yOff, key)
LCG.AutoCastGlow_Stop(frame, key)

LCG.PixelGlow_Start(frame, color, N, frequency, length, thickness, xOff, yOff, border, key)
LCG.ButtonGlow_Start(frame, color, frequency)
LCG.ProcGlow_Start(frame, options)
```

库本身要求 Legion+ 的 `CreateTexturePool` / `CreateFramePool` API；MoP 客户端没有这俩，
所以在 `Libs/LibCustomGlow-1.0/Compat.lua` 里写了个 polyfill 顶住，**不修改 lib 本体**。
将来升级 lib 直接覆盖 `LibCustomGlow-1.0.lua` 即可。
