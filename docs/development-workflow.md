# DinoImpact 统一开发流程

这份手册适用于本地开发、Codex、Claude Code 和其他能操作仓库的工具。默认用仓库里的脚本和文件完成工作，Unity MCP、IDE 插件和某台电脑的配置可按需使用。

## 1. 换电脑后先确认环境

从包含 `Assets/`、`Packages/` 和 `ProjectSettings/` 的仓库根目录执行：

```text
git status --short --branch
git rev-parse --short HEAD
git remote -v
```

记录当前分支及提交，区分已有改动和本次任务。换机续做时，用 Git 交接已确认的源码、素材和测试。账号、Unity 许可、工具路径和缓存在新机器上各自配置。

| 工具 | 对应工作 | 换机检查 |
| --- | --- | --- |
| Git | 查看改动、切换版本、交接 | `git --version` |
| Lua 5.4 | 跑玩法回归，无需启动 Unity | Linux 用 `lua5.4 -v`，Windows 用 `lua -v` 确认是 5.4 |
| Unity Hub / Editor | 导入场景、实际游玩、构建 | 以 [ProjectVersion.txt](../ProjectSettings/ProjectVersion.txt) 为准，当前是国际版 **2022.3.62f3 (96770f904ca7)**。通过 Hub 打开仓库根目录并等首次导入完成 |
| .NET SDK | 快速检查运行时与 Editor 的 C# 编译 | `dotnet --info`。缺少 `.csproj` 时通过 Unity 的 External Tools 重新生成项目文件 |
| Python 3 | 生成或检查像素图、搭本地 WebGL HTTP 服务 | 按脚本安装依赖。植物检查脚本用 Pillow 和 NumPy，建议装在虚拟环境中 |
| Node.js、Chromium | WebGL 冒烟检查、Pixel It 转图 | `node --version`。脚本已使用 Node 26，WebGL 脚本依赖内置 `fetch` 和 `WebSocket`。Pixel It 可用 `CHROME` 指定浏览器路径 |

用 `command -v`（Bash）或 `Get-Command`（PowerShell）查本机命令。Unity 通常由 Hub 管理，可在 Hub 查看安装位置，再把实际的 `Unity` 或 `Unity.exe` 路径传给批处理命令。国际版与国服后缀版本是不同安装，构建模块要装在实际调用的编辑器下。MoonSharp DLL 已在 `Assets/Plugins/MoonSharp/` 入库，Unity 包依赖从 `Packages/` 解析。

## 2. 从任务找到源码并完成一轮开发

1. **确认行为。** 读 [AGENTS.md](../AGENTS.md)，检查相关实现和测试。涉及设计时对照 [设计计划](design-plan.md) 和最新需求。 [阶段性交接](development-handoff.md) 可用于定位模块和追溯历史。
2. **建立基线。** 玩法问题先跑 Lua 套件，再用 `startFresh()`、`Game.debugSpawn...` 和测试的 `step` 注入单帧输入。随机问题先固定种子，必要时在 Unity 用同一场景重现。 [调试手册](ai-debug-workflow.md)
3. **改职责对应的文件。** 玩法入口是 `Assets/StreamingAssets/Lua/main.lua` → `dino_game.lua`。调参在 `dino_config.lua`，物种数据在 `dino_data.lua`。Unity 桥接在 `Assets/SurfImpact/Scripts/`，构建脚本在 `Assets/Editor/`。新增或移动 Unity 资源时保留对应的 `.meta` 与 GUID。
4. **回归并交接。** 玩法改动在 `tools/luatest/dino_tests.lua` 增加可复现的断言。运行对应的验证层，记录实际命令、结果及未验证项。准备提交时查看暂存区，保留已有的其他任务改动。

## 3. 按改动选择验证

| 改动 | 验证步骤 |
| --- | --- |
| Lua 玩法、碰撞、换乘、数值、生成 | 跑完整 Lua 套件，再到 Unity Play Mode 检查受影响的操作和手感 |
| C# 宿主、输入、编辑器脚本 | 用生成的项目文件做 C# 编译检查，再用 Unity 确认导入及对应的场景或菜单行为。改 Host API 时同时检查 Lua 调用和 `mock_host.lua` |
| 贴图、动画、HUD、相机、音频 | 打开 `Assets/Scenes/DinoImpact.unity` 进入 Play Mode。检查所改的状态和过渡。画面对比固定镜头和分辨率，HUD 用 Game View 或成品窗口 |
| 构建、资源加载、着色器、平台输入 | 构建目标平台并运行成品。检查启动、开始一局、关键操作和 Player 日志或浏览器控制台 |
| 纯文档 | 核对路径、命令和交叉链接，运行 `git diff --check` |

Linux 上从仓库根目录运行：

```bash
lua5.4 tools/luatest/dino_tests.lua
```

Windows 上运行：

```powershell
lua tools/luatest/dino_tests.lua
```

成功应同时看到 `ALL DINO TESTS PASSED` 和退出码 0。测试通过 `mock_host.lua` 跑真实玩法入口。Unity 用 MoonSharp 执行 Lua，场景导入、渲染、输入和平台打包要在对应环境验证。改完 Lua，退出再进入 Play Mode 以重新加载脚本。

改 C# 时，Unity 导入并生成项目文件后运行：

```text
dotnet build Assembly-CSharp.csproj
dotnet build Assembly-CSharp-Editor.csproj
```

若缺少项目文件、Unity 模块或可用图形会话，先完成可运行的检查，并在结果里写明受阻的验证层。Unity 批处理和截图可在临时项目副本运行，避免与正在打开的项目争用。 [隔离副本、场景探针和日志检查](ai-debug-workflow.md#2-给-unity-准备一份隔离副本)

## 4. 出包和成品检查

| 目标 | Unity 菜单 | 产物 |
| --- | --- | --- |
| Windows | `DinoImpact > Build Windows (exe)` | `Builds/Win64/DinoImpact.exe` |
| Linux | `DinoImpact > Build Linux` | `Builds/Linux/DinoImpact` |
| WebGL | `DinoImpact > Build WebGL (itch)` | `Builds/WebGL/index.html` |

- 在 Hub 按目标安装对应构建支持，Windows 跨平台出包使用 **Windows Build Support (Mono)**，WebGL 使用 **WebGL Build Support**。批处理用 [打包命令](assets-and-packaging.md#菜单--命令行)，核对日志中的 `[DinoBuildMenu] Succeeded:` 和生成文件。
- Windows/Linux 成品从包内 `StreamingAssets/Lua/` 加载代码。检查包内脚本版本，启动目标平台成品，分发时保留整个运行目录。Windows 字体、窗口和输入以原生 Windows 的结果为准。
- WebGL 构建时会将 Lua 自动同步到 `Assets/Resources/DinoLua/`。只编辑 StreamingAssets 的源文件，修改后重建 WebGL。可从仓库根目录运行 `python3 -m http.server 8123 --bind 127.0.0.1 --directory Builds/WebGL`（Windows 把 `python3` 换成 `py -3`），再访问 `http://127.0.0.1:8123/`。检查加载完成、能进入一局及控制台报错。自动截图可用 `node tools/webgl_smoke_test.mjs`，需先在 Chromium 用本地调试端口 9223 打开该页。脚本保存截图并打印页面状态和日志，需检查输出。
- 按目标平台打 ZIP，WebGL 的 `index.html` 放在压缩包根目录。 [打包与素材规则](assets-and-packaging.md) · [绿屏和着色器排障](green-screen-fix.md)

## 5. 提交、推送与换机交接

- 提交当前任务的源码、测试、文档、现用素材及其 `.meta`。`Library/`、`Builds/`、`obj/`、生成的 `.csproj/.sln` 和 `Assets/Resources/DinoLua/` 由本机生成。
- 提交前看 `git status --short`、`git diff --check` 和 `git diff --cached`。核对暂存文件和当前任务一致。提交标题用简短的动作描述，省略助手署名。
- 按本次任务确定是否提交、推送或发布。换机时交接目标分支、提交号、验证平台、结果和剩余事项。涉及分发时一并记录成品对应的提交或标签。

可直接给新助手的任务开头：

> 先读仓库根目录的 AGENTS.md 和 docs/development-workflow.md。核对当前分支、已有改动和本机可用工具。按本次任务复现并修改，从仓库根目录运行相关检查，交接时列出实际执行的命令、结果和未验证项。
