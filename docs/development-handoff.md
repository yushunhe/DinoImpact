# DinoImpact 开发交接

换机和日常开发请先看[统一开发流程](development-workflow.md)。本文是阶段性交接记录，其中的提交号、玩法状态和待修项属于当时的快照。

此文档记录 `main` 的 `e860361` 和此后工作区里的驰龙、翼龙更新。DinoImpact 是一个俯视无尽跑酷游戏。角色自动前进，玩家通过转向、射箭和换乘，应对地形、障碍与恐龙。接手时先读 [AGENTS.md](../AGENTS.md)，再根据下面的入口定位任务。

## 1. 先确认版本和运行入口

- **远端源码**在 `main` 的 `e860361`，包含三角龙与甲龙的冲锋免伤、翼龙同帧起飞优先及对应回归测试。
- **可下载的 Windows 版**使用标签 `build-20261208`，指向 `4a2e16d`。这个版本包含自动甩尾羽毛、翼龙飞行层级与普通起飞时的拾取修复，以及可调窗口。要验证 `e860361` 的两项新修复，可直接运行当前源码或重新构建。 [GitHub Release](https://github.com/yushunhe/DinoImpact/releases/tag/build-20261208)
- **启动项目**使用 Unity **2022.3.62f3**。从仓库根目录打开项目，加载 `Assets/Scenes/DinoImpact.unity` 并进入 Play Mode。Lua 入口是 `Assets/StreamingAssets/Lua/main.lua`，它加载 `dino_game.lua`。从仓库根目录用 Lua 5.4 运行快速测试。

```powershell
lua -v
lua tools/luatest/dino_tests.lua
```

Unity 生成项目文件后，可用 `dotnet build Assembly-CSharp.csproj` 和 `dotnet build Assembly-CSharp-Editor.csproj` 快速检查 C# 编译。最终仍用 Unity 场景或成品确认实际表现。

## 2. 当前玩法约定

[《恐龙冲击》设计草案.pdf](《恐龙冲击》设计草案.pdf) 是原始设计依据。[设计差距分析](design-plan.md) 记录了立项时的改造计划。判断某个差异是不是 Bug 时，要结合用户最新要求、后续试玩记录与现有实现。测试说明当前行为，评审时仍要检查它是否符合设计。

| 功能 | 目前的行为 |
| --- | --- |
| 移动与输入 | 自动前进。每按一次 `A` 或 `D` 转一档，共五档。`W` 回正，按住 `S` 刹车。`J` 射普通箭，`K` 换乘，`空格` 用技能。`Esc` 或 `P` 暂停，`R` 重开。 |
| 生命与换乘 | 开局三心、骑似鸟龙。普通受击会扣一心并停顿，`A/W/D` 可恢复移动。树冠碰撞按现有规则施加减速和无敌。睡着的坐骑可按距离换乘，接触无伤害，弓箭仍可命中。 |
| 驰龙 | 骑乘时按 `J` 消耗一格箭量，从尾尖发射三枚扇形羽毛，每枚伤害等同一箭。玩家与敌方驰龙共用羽毛贴图。驰龙跳跃时张开小翅膀。驰龙和暴龙幼崽当前各有 5 次主动跳跃，这是后续测试调整。 |
| 三角龙与甲龙 | 冲锋能撞飞可击杀敌龙，撞开普通阻拦物，并挡住敌方羽毛等普通伤害。追击暴龙和蜥脚类的致命判定仍有效。树与树林是冲锋可穿过的永久地形。 |
| 蜥脚龙 | 按《蜥脚类详解.xlsx》，前方会有 1～3 只蜥脚龙缓慢横穿，各自可向左或向右走。玩家可从身下通过，碰到脚掌即死，飞行可越过。其他地面恐龙遇脚掌会等候，追击霸王龙被整只蜥脚龙挡住后停止追击。可与似鸟龙混合出现，与投粪翼龙群互斥。 |
| 翼龙 | 短时飞行，翼龙和骑手绘制在世界景物上方，越过地面障碍、蛋和果实。落地恢复地面交互。已骑翼龙且可以起飞时，`K` 和 `空格` 同按以起飞优先。从其他坐骑同按换上翼龙时，下一帧在拾取前起飞。 |

按键与跳跃次数的调整可追溯到试玩提交 `ab7a74d`，五档转向在 `6230c87` 复原。驰龙射击以最新的按键散射设定为准。

## 3. 代码入口与职责

Lua 是玩法规则的来源。C# 提供 Unity 实体、相机、渲染、输入、UI、音频和脚本执行。Lua 目录里无 `dino_` 前缀的 `game.lua`、`player.lua` 等属于旧 Surf 原型，当前仍使用的入口和公共模块是 `main.lua`、`input.lua`、`util.lua`、`fx.lua`。

| 要改的内容 | 从这里入手 |
| --- | --- |
| 游戏流程、重开、调试入口 | [dino_game.lua](../Assets/StreamingAssets/Lua/dino_game.lua) |
| 移动、生命、免伤、箭量、坐骑和骑手画面 | [dino_player.lua](../Assets/StreamingAssets/Lua/dino_player.lua) |
| 换乘、主动技能、被动技能 | [dino_mount.lua](../Assets/StreamingAssets/Lua/dino_mount.lua) |
| 地图道具、障碍拾取和碰撞 | [dino_track.lua](../Assets/StreamingAssets/Lua/dino_track.lua) |
| 敌龙、弹体、命中、击杀 | [dino_dinos.lua](../Assets/StreamingAssets/Lua/dino_dinos.lua) |
| 数值与物种数据 | [dino_config.lua](../Assets/StreamingAssets/Lua/dino_config.lua) · [dino_data.lua](../Assets/StreamingAssets/Lua/dino_data.lua) |
| 地貌、植被、光照和界面 | [dino_world.lua](../Assets/StreamingAssets/Lua/dino_world.lua) · [dino_light.lua](../Assets/StreamingAssets/Lua/dino_light.lua) · [dino_ui.lua](../Assets/StreamingAssets/Lua/dino_ui.lua) |
| Unity 加载、Host 接口和贴图 | [DinoBootstrap.cs](../Assets/SurfImpact/Scripts/DinoBootstrap.cs) · [DinoHost.cs](../Assets/SurfImpact/Scripts/DinoHost.cs) · [DinoPixelArt.cs](../Assets/SurfImpact/Scripts/DinoPixelArt.cs) |

每帧推进顺序是先处理翼龙起飞，再更新玩家、世界、赛道和敌龙，然后更新换乘、其他技能、被动和 HUD。改动顺序时，测试同一帧的输入、命中和拾取。Unity 的 `Host.entity.setPos` 会按世界 Y 值重算绘制顺序，翼龙和骑手的高空层级要在更新位置之后设置。 [帧更新](../Assets/StreamingAssets/Lua/dino_game.lua) · [Host 绘制](../Assets/SurfImpact/Scripts/DinoHost.cs)

## 4. 怎么开发和验证

1. 确认目标行为，记录当前提交。先看 `git status --short --branch`，保留同一工作区里的用户改动和本地参考图。按需求查看 PDF、相关代码、历史提交和已有测试。
2. 从真实的 `main.lua` 加载玩法，用 `mock_host.lua` 替代 Unity Host，缩小复现。测试里可用 `startFresh()` 隔离场景，`Game.debugSpawnObstacle/Mount/Enemy` 放置对象，`step(.05, { ... })` 发送单帧输入，`steps` 推进计时。用 `math.randomseed` 固定有随机行为的场景。可从 `Game.debugGetPlayer/Track/Mount/Dinos` 观察状态。 [Lua 测试](../tools/luatest/dino_tests.lua) · [调试手册](ai-debug-workflow.md)
3. 在对应 Lua 模块做最小修复，数值放进 `dino_config.lua`，物种和资源映射放进 `dino_data.lua`。给具体回归补断言，优先覆盖触发前后、同帧状态切换和正常路径。跑完整套件，确认输出 `ALL DINO TESTS PASSED` 及退出码 0。Lua 套件在 `e860361` 上已重新通过。
4. 验证真实场景。层级、颜色、贴图、特效、字体和窗口都需要 Unity 或成品验证。用同随机种子、镜头和分辨率比对。批处理可用 `DinoBootstrap.RunLua` 调用调试入口，画面截图可由相机渲染获得，HUD 用 Game View 或成品窗口检查。Editor 能跑但 exe 异常时，优先查看 Player 日志、包内 Lua、资源导入和 shader 剥离。 [Unity 调试与截图](ai-debug-workflow.md) · [Windows 绿屏排障](green-screen-fix.md)
5. 交接时写清实际验证过的提交、命令、平台和关键结果，并说明哪些结果来自 Lua 断言、Unity 场景或 Windows 成品。提交只纳入当前任务相关的源码、素材、测试和文档。按用户指示推送或发布，并核对远端提交和构建标签。

### 素材和构建

- 运行时贴图在 `Assets/Resources/Dino/`，美术源图与生成脚本在 `tools/art/`。改坐骑动作可用 `python tools/art/make_mount_poses.py`（Pillow）重新导出。保留 Unity `.meta`、已有 GUID、PPU、轴心和动画各帧的对齐。驰龙尾尖的局部坐标由 `Config.feather.tailRight/tailUp` 配置，改动作后要在 Unity 验证弹体位置。 [贴图导出说明](../Assets/Resources/Dino/README.txt)
- Editor 和 Windows 独立成品从 `Assets/StreamingAssets/Lua/` 加载源文件。WebGL 和 Android 使用打包前自动同步的 `Assets/Resources/DinoLua/` 镜像。修改 Lua 时编辑 StreamingAssets 源目录，镜像交给 `DinoLuaResources.Sync()` 生成。 [Lua 构建同步](../Assets/Editor/DinoLuaResources.cs)
- 用 Unity 菜单 `DinoImpact → Build Windows (exe)` 构建 Win64，也可用 `DinoBuildMenu.BuildWindows` 从命令行执行。构建后核对包内 Lua 与目标源码一致，启动 exe，确认 Player 日志加载了 Lua。压缩并分发 exe、`DinoImpact_Data/`、`MonoBleedingEdge/` 和同级 DLL。生成目录与构建包存放在 `Builds/`。 [打包与入库规则](assets-and-packaging.md)

## 5. 已确认的待修问题

以下三个问题在当前基线可独立复现，常规套件仍然通过。

| 优先级 | 复现与预期 |
| --- | --- |
| 1 | **追击暴龙消失时吞龙会报 Lua 错。** 在敌人列表里先放睡眠似鸟龙，再放追击暴龙，令两者重叠且暴龙寿命为 `.01`，推进 `.05`。吞食先移除了前面的敌人，暴龙仍用旧索引退出，`removeAt` 读到 `nil`。修复后检查列表前后位置、当帧退场和剩余实体。 [敌龙逻辑](../Assets/StreamingAssets/Lua/dino_dinos.lua#L512) |
| 2 | **追击暴龙撞上阻拦物的同一帧仍能咬死玩家。** 将阻拦物放进暴龙预测碰撞半径、放在玩家碰撞半径外，暴龙也处于咬击范围。当前先标记退出，然后仍执行死亡判定。应在追击被阻断后停止这一帧的吞食和咬击。与优先级 1 一起回归。 [追击判定](../Assets/StreamingAssets/Lua/dino_dinos.lua#L529) |
| 3 | **驰龙和暴龙幼崽的主动跳跃能穿过高障碍。** 触发跳跃后让玩家接触 `rock`。草案规定大石块、立树等高障碍不可跳过，当前 `airborneT` 会一并屏蔽。调整时分别验证主动跳跃的高低障碍，以及已有翼龙飞行和弹簧草逻辑。 [障碍判定](../Assets/StreamingAssets/Lua/dino_track.lua#L271) |

草案里的坐骑头像目前用名称显示，属于尚未实现的 UI 表现。后续若接手界面或新手体验，再看 [玩法与作品集评估](gameplay-and-portfolio-review.md)。

## 可直接交给下一位 AI 的任务说明

> 阅读 `AGENTS.md` 和 `docs/development-handoff.md`，先核对当前分支及任务范围，然后运行 Lua 基线测试。复现我指定的问题后再改，补上能覆盖该问题的断言，并用 Unity 场景或 Windows 成品验证受影响的路径。汇报实际修改、验证结果和对应的提交或文件。按我这次的要求决定是否提交、推送或发布。
