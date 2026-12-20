# 给 Codex 的 DSH Fork 开发与验证审查报告

日期：2026-12-17
审查对象：`D:\Projects\PalKeyManager-DSH`（分支 `dsh/development`）
报告范围：Fork 隔离基线至 `679a9f4`，即本次按《PalKeyManager 后续开发与测试计划》实施的全部工作。

> **Codex 复核后的修订说明（2026-12-17）**：本报告保留初轮 DSH 实现的原始记录与旧证据 `proof/dsh-*052`；其中原称“回调计数”的数值实际是隔离驱动在 `engine.process_event()` 之前采样的**同键注册候选数**，不是回调执行次数；动作执行情况由模组日志、通知和 HUD 调用等独立佐证。Codex 两轮复核提出的隔离锁、逐轮复查、弹窗识别收窄、严格字节/时间窗与还原双文件校验、反例测试、运行器边界与合并入口问题已修订；第一轮修订证据为 `proof/dsh-*-r2`，固定本地提交 `866432e` 后的当前主证据为 `proof/dsh-*-r3`，修订明细见 [DSH-PROGRESS.md](DSH-PROGRESS.md) 与 [TESTS.md](TESTS.md)。

## 0. 结论先行

- **生产运行源码零改动**：`src/`、`package/`、`ui/`、`tools/`、根 `CMakeLists.txt` 相对 Fork 基线 `f1a4a06`（继承原 0.5.2 `2bdc9da`）无差异。改动仅限测试夹具、隔离驱动、证据、测试/进度/兼容性文档和一处旧文档描述修正。
- **三项第一阶段隔离验证全部通过**：Palbox Anywhere、PalScouter 面板动作、Ring of Mercy Toggle 各完成 4 次独立重启（共 12 个最终隔离进程）：
  - 原键基线 → 改键 → 禁用 → 恢复，全部通过原生游戏内 UI 保存；
  - 每轮均走真实 UE4SS 注册/分发回调；
  - 每套四轮外部保护状态前后均为 440 项、变化 0。
- **最终完整构建与 CTest 9/9 通过**；三套留存证据的离线复核脚本各 4/4 通过。
- **发现的代码级缺陷：无**（未发现需要改动 0.5.2 生产源码的问题）。发现并修正一处文档事实错误、若干 Fork 构建指纹差异，以及测试夹具/环境问题。
- 本轮证据适用于“0.5.2 Fork 完整包 + 固定隔离 lab + 隔离合成键态/真实 UE4SS 回调”的范围；**不等同于实体输入、真实基地终端、真实戒指装备效果、人机画面或正式游戏全套模组验收**。详见第 8 节。
- 当前未推送、未合并；等待 Codex 审查及决定合并方式。

## 1. 基线、任务来源与隔离边界

### 1.1 任务来源

- 用户提供的计划（原仓库只读）：`D:\Projects\PalKeyManager\PalKeyManager-后续开发与测试计划-DSH.md`
- 计划的首要建议：先验证一次完整的真实改键闭环（隔离世界原键有效 → 游戏内保存新键 → 完整重启后新键有效、旧键失效、未改动作正常 → 禁用 → 恢复），推荐顺序 Palbox Anywhere → PalScouter → Ring of Mercy Toggle。
- 计划同时明确：不得改正式安装、用户配置/存档、其他模组文件与加载顺序；没有具体授权不改正式环境、不发布。

### 1.2 原仓库与 Fork 基线

| 项目 | 值 |
|---|---|
| 原仓库 | `D:\Projects\PalKeyManager` |
| 原仓库基线 | `main @ 2bdc9da5640c34d1186189600f31c25113ede4e6`，版本 0.5.2 |
| 原仓库现状 | 仅保留用户原有未跟踪计划文件，HEAD/工作区未被本轮修改 |
| Fork | `D:\Projects\PalKeyManager-DSH` |
| Fork 创建方式 | `git clone --no-local`（独立对象库、无 alternates） |
| Fork 分支 | `dsh/development` |
| Fork 基线提交 | `f1a4a0688c6bc3fd0324a9a65f38f9afcaa55b4a`（只改 `PROGRESS.md`、`NEXT-PROMPT.md`，记录 Fork 路径/隔离规则） |
| 本轮结束 HEAD | `679a9f4c0dffc4451bf52fd10feacf169eb2c2ac`（工作区干净） |

### 1.3 本地 Git 保护（不随仓库分发）

Fork 的本地 `.git/config` 与 `.git/hooks/pre-push` 已配置：

- `remote.origin.url = D:/Projects/PalKeyManager`，保留 fetch/pull 能力；
- `remote.origin.pushurl = DISABLED`；
- 本地 `pre-push` 钩子拒绝 `origin` 或显式指向原仓库路径的 push；
- `git -C D:/Projects/PalKeyManager-DSH fetch --dry-run origin` 通过；
- `git push --dry-run origin dsh/development` 与显式原路径 push 均被拒绝。

此外 Fork 的 `.git/info/exclude` 增加 `/LocalSessions/`，仅用于本地隐藏测试工作目录；不在版本库中。**不要将本地完整仓库或 `proof/`/测试资料上传云端。**

### 1.4 本地隔离测试副本

为严格只在 Fork 内写入，未在原仓库 `LocalSessions` 中运行任何测试。Fork 本地准备了：

- `D:\Projects\PalKeyManager-DSH\vendor\RE-UE4SS`（35 MB，从原仓库只读复制，提交仍为 `30afe5fff94a94c2313e220b2002059a080da9a0`）；
- `D:\Projects\PalKeyManager-DSH\vendor\UE4SS.dll`（从正式安装只读复制，哈希 `3843D81A…C1E2BA`，供构建脚本显式 `-UE4SS` 使用）；
- `D:\Projects\PalKeyManager-DSH\LocalSessions\2026-12-17\work\lab`（从原仓库 `2026-12-16\work\lab` 只读复制，约 40 GB，独立 UserDir/workshop/profile 副本）；
- 仅修改了该 Fork lab 内 `game\Mods\PalModSettings.ini` 的 `WorkshopRootDir`，指向 Fork 的 `lab\workshop`；
- 所有测试进程均带 `pkm-lab-only=isolated`、`steam_appid.txt=1623730`、独立 `-UserDir=<fork lab>\profile`、`-NoSteam`，无 `dsound.dll`，隐藏窗口，不触碰正式存档。

这些目录被 `.gitignore` 或本地 exclude 忽略，不进入提交；任何全新克隆都需要重新搭建 lab 才能现场重跑（离线证据复核不需要）。

## 2. 实际做了什么：时间线与工作步骤

1. **只读核对与审计**
   - 核对原仓库干净、HEAD `2bdc9da`、版本 0.5.2、正式安装 10 文件与用户 3 文件基线、无游戏进程。
   - 阅读计划、`AGENTS.md`、`README.md`、`PROGRESS.md`、`NEXT-PROMPT.md`、`TESTS.md`、`NATIVE-UI.md`、`COMPATIBILITY.md`、`ADAPTERS.md`。
   - 并行只读审计了隔离启动脚本、Palbox/PalScouter/Ring 适配与脚本、构建环境、测试夹具与报告范围。
2. **在 Fork 内准备隔离资源**
   - 只读复制 `vendor` 与 lab；修正 lab 的 workshop 根路径；重建完整包。
   - 构建 `lab_driver`（`EXCLUDE_FROM_ALL`，仅测试使用，不进安装包）。
3. **实现隔离夹具**
   - 在唯一允许的 Fork `tests/` 下新增三套 Lua 夹具、PowerShell 编排与离线复核脚本；
   - 对 `tests/host.cpp` 的测试驱动做增量增强（可配置日志文件名、时间戳、Ring 模式）。
4. **调通环境并完成四轮验证**
   - 诊断并处理 Steam 离登导致的隔离登录页网络提示；
   - 修正测试脚本时序/匹配/清理问题；
   - Palbox、PalScouter、Ring 各运行四轮独立进程并全部通过；
   - 将最终原始证据归档到 `proof/dsh-*052/`。
5. **构建回归、文档更新与中文提交**
   - 每完成一个独立功能均运行完整构建 + CTest 并提交；
   - 更新 `TESTS.md`、`COMPATIBILITY.md`、`PROGRESS.md`；
   - 修正 `NATIVE-UI.md` 中两处旧描述；
   - 复核结果：离线验证脚本全过、原仓库/正式安装/用户配置未变、Fork 工作区干净。

## 3. 检查发现的问题与处理

### 3.1 文档与实现不一致（已修正，非生产代码缺陷）

**位置**：`NATIVE-UI.md` 原第 52、60 行。
**问题**：仍写“二次确认在内容区内使用…”“确认窗在内容区内出现”，但 0.5.2 实现（`package/Scripts/main.lua` `confirm()`）以及同文档顶部第 7 行、`TESTS.md`、`NEXT-PROMPT.md` 均为挂到设置根 `CanvasPanel` 全锚点、零偏移居中显示。
**修正提交**：`5ca191a`（同时记录 DSH 进度）。

- 第 52 行改为：二次确认使用 `WBP_CommonPopupWindow_C`，0.5.2 起挂在设置根画布上居中显示；
- 第 60 行改为：确认窗挂在设置根画布上居中显示，取消后恢复原列表。

### 3.2 Fork 完整构建包与历史 0.5.2 包的字节差异（已登记新基线，非源码改动）

Fork 完整重建后的 `dist/PalKeyManager` 与历史 `proof/native052/package.sha256` 有 3 个文件字节不同：

| 文件 | 历史 0.5.2 清单 | Fork 当前构建 | 原因判断 |
|---|---|---|---|
| `dlls\main.dll` | `9CBBFDF2…D51BA7` | `05829DCC…AF8DF` | 不同构建目录/路径进入构建产物；源码输入未变。主程序自查输入的脚本/EXE 哈希一致并 7→8→9 次完整构建保持稳定。 |
| `Get-Keys.ps1` | `0C947E5E…7315FF` | `F0B0B598…5D67BA` | `.gitattributes` 的 `eol=lf` 使 `clone` 检出 LF；原工作区该文件为混合 CRLF/LF。内容忽略行尾一致。 |
| `Set-Keys.ps1` | `C0F5FEDB…4AC70B` | `B6A4179B…AAED486` | 同上。 |
| 其余 7 个文件 | 原值 | 与原值逐字节一致 | `PalKeyManager.exe`、`Scripts\main.lua`、两语言 JSON、`README.txt`、`owner.id`、`enabled.txt` 均相同。 |

**影响**：

- 不能把 Fork 构建包直接对照 `proof/native052/package.sha256`；三套新验证均以 Fork 自己的 `proof/dsh-*/package.sha256`（内容相同的 10 项清单）核对。
- **原 0.5.2 历史证据与清单未改写**；未为了匹配旧 hash 伪造文件或单换文件。
- 若 Codex 要求与 0.5.2 历史包逐字节相同，需要另行决定是否调整 `.gitattributes`/还原两脚本 CRLF 并重建；本轮保持当前 Fork 基线，不改发布物。

### 3.3 环境问题：Steam 离登导致 `PL_Login` 网络提示（非产品 bug）

**观察事实**：

- 进入测试时 Steam 进程存在，但 `connection_log.txt` 显示账号在 **2026-12-17 11:29:41** 前后因远端断开并进入 AutoReconnect/离登状态；`RunningAppID` 为 0。
- 隔离游戏启动后停在 `/Game/Pal/Maps/Login/PL_Login`，出现两条 `WBP_PalDialog_C`。隔离进程内引擎截图（仅在忽略的 `LocalSessions/.../evidence/diag2` 留存，不提交）文字为：
  - “网络错误发生。”
  - “当前无法使用多人游玩功能。”
  - `ConnectLoginNoEAS(0) failed due to the platform OSS giving an empty auth token`
  - 按钮 `OK`。
- 这解释并排除了早期 `timeout title`：不是模组崩溃、不是窗口隐藏阻塞标题页，而是离登环境弹窗等待确认。

**处理**：

- 仅在隔离进程内，Lua 夹具在标题轮询时检测可见 `WBP_PalDialog_C` 并调用 `OnShortcutConfirm()` 关闭提示（每轮 2 次进入 + 2 次返回标题 = 4 次，均在日志记录 `dismissed offline login dialog count=2`）。
- **未操作 Steam 登录、未改网络、未改其他模组/游戏文件、未使用多人功能**。
- 之后游戏进入标题、加载独立世界 `PKM_LAB_HUD01`、执行所有验证。

### 3.4 测试夹具/驱动发现并修复的问题

| 问题 | 根因 | 修复 |
|---|---|---|
| 首轮 `timeout title` | Steam 离登弹窗阻塞标题页（见 3.3） | 轮询可见 `WBP_PalDialog_C` 并在隔离进程调用 `OnShortcutConfirm()`；诊断日志记录次数 |
| `timeout world HUD` | `StartGame` 紧接标题首次可用即调用，切图未实际发生；日志 probe 显示仍是 Title | 标题就绪后额外等待 5 秒再调用 `StartGame`；增加 `world probe n=... map=...`；返回标题后打开选项前亦加 1.5 秒稳定等待 |
| 暂存后找不到行 `Toggle nearby panel` | `stage()` 后行标题带未应用前缀 `* `，精确匹配失败 | 暂存后的草稿断言改为部分匹配（`item(title, true)`）；Palbox 与 PalScouter 均如此修正 |
| `driver.txt` 被占用导致清理失败 | 游戏退出后文件和 `lab_driver` 日志短时被占用，且多轮共用固定文件名 | `host.cpp` 支持 `driver-name.txt` 指定带 Tag/stage 的唯一文件名；runner 逐日志重试复制、清理为 best effort；不再删除 lab 初始 `driver.txt` |
| 清理未还原 PKMLab DLL | 初始 runner 只删 `enabled.txt` 未恢复 DLL | 运行前备份 `PKMLab\dlls\main.dll`，结束还原；同样备份/还原包、profile、PKMInspector 脚本、`hud.ready`（PalScouter）、`PalboxAnywhere.log`（Palbox） |
| 默认环境语言不确定 | 0.5.2 默认跟随设备语言；UI 文本写死简体中文标签 | 每轮在隔离 `PalKeyManager` 目录临时写入 `language.txt=zh-Hans`（不进入包清单，始终随 package 备份还原；从未写入正式目录）；验证 UI 为 `zh-Hans` |
| PowerShell 兼容性 | 使用了仅 .NET 5+ 的 `SHA256.HashData`/`ToHexString`，PS 5.1 不兼容 | 复核脚本改为 `SHA256.Create().ComputeHash` + `BitConverter.ToString`，并由 `pwsh` 运行 |
| 旧日志无时间戳无法对齐按键与回调 | 仅凭候选行计数/ON-OFF 次序难以严格证明哪个键触发 | `host.cpp` 的 `HUD ready`、每步按键、`complete` 前加本地时间戳 `yyyy-MM-dd HH:mm:ss.mmm`；三套离线复核兼容带/不带时间戳的旧日志 |
| Ring 与 panel 模式共用标记冲突 | lab 原本已有 `panel.lab`、`world.lab`，Ring 需独立模式 | `host.cpp` 增加 `ring.lab` 且优先级 ring > box > panel；仅在 ring 模式筛选 `RingOfMercyToggle` 并按 `'5'→VK_F19→VK_F20` 发键 |

### 3.5 测试过程中失败过的试验（未作为最终证据）

失败试验保留在忽略目录 `LocalSessions/2026-12-17/work/evidence/` 供追溯，不进入提交：

- `dshpalbox1`、`dshpalbox2`：`timeout title`（离登弹窗）；
- `dshpalbox3`：`timeout world HUD`（标题稳定等待不足）；
- `dshpalpanel1`：暂存后 `rightCaption(item(title))` 精确匹配 `* Toggle ...` 失败；
- `dshpalpanel2`：基本逻辑通过，但尚无 HUD DrawText 计数；升级为 `dshpalpanel3` 最终证据；
- 诊断 `diag1`/`diag2`/`diag3` 仅用于只读确认登录地图和弹窗。

最终提交证据来自：`dshpalbox4`、`dshpalpanel3`、`dshring1`。

## 4. 验证范围与逐轮结果

所有测试均由 `tests/Invoke-*Isolation.ps1` 在 Fork lab 中完成，每轮：

1. 关闭状态下复制完整 Fork `dist\PalKeyManager`（10 文件逐个哈希相等）；
2. 安装项目自有的 `lab_driver` 到 `PKMLab` 并临时启用；复制项目自有 `PKMInspector` 夹具；不修改第三方模组脚本/配置/加载顺序；
3. 使用新进程、同一 lab/独立 UserDir 启动；
4. 通过原生设置页控件回调完成保存并确认弹窗；
5. 正常退出后复制日志/配置/驱动/包指纹，校验保护状态；
6. 结束恢复 lab 备份并停用夹具。

### 4.1 Palbox Anywhere 四轮

**对象**：Palbox Anywhere 0.4.2-rc1（脚本哈希 `E726A74C…70EC`；配置 `B13C81B0…4FD6`；选择器 UI `E0200992…1E28`）。动作 `Local_handle_open_key` 原 `OpenKey=K`，`Local_handle_selector_key` 原 `SelectorKey=L`、无修饰键。**只改「打开终端」K→F19；L 全程作为未修改对照。**

**隔离驱动**：等待 `box.ready` 后按 `K(75) → F19(130) → L(76) → F20(131)` 注入合成键态；`test fixture` 钩住 `/Script/Pal.PalUtility:SendSystemToPlayerChat`，只统计本地系统通知次数（不读取消息内容/不使用真实聊天）。

| 轮次 | 启动前配置 | 第 1 个动作（UI 保存） | 保存后 `overrides.pkm` 的 Palbox 行 | 快照 Palbox 行 | 驱动同键注册候选数 K/F19/L/F20（process_event 前采样） | 本地通知 | 期望请求日志 |
|---|---|---|---|---|---:|---:|---|
| 0 基线 | 无 | 原生 UI 选 F19、暂存、应用、确认 | `PalboxAnywhere E726… Local_handle_open_key K F19 -` | `75,76` | `1,0,1,0` | 2 | 无 |
| 1 改键 | `K->F19` | 原生 UI「禁用此动作」、暂存、应用、确认 | `…Local_handle_open_key K OFF -` | `76,130` | `0,1,1,0` | 2 | `Local_handle_open_key K -> F19 requested` |
| 2 禁用 | `K->OFF` | 原生 UI「恢复原始按键」、暂存、应用、确认 | 空 PKM2（记录移除） | `76` | `0,0,1,0` | 1（仅 L） | `Local_handle_open_key K -> OFF requested` |
| 3 恢复 | 空 PKM2 | 不改写 | 空 PKM2 | `75,76` | `1,0,1,0` | 2 | 无 |

**结果**：四轮全部通过；`adapter PalboxAnywhere` 仅第 1/2 轮出现；第 1/2 轮对 `K->F19`/`K->OFF` 的请求日志存在，第 0/3 轮无请求；四轮 UI 回读右侧槽为 `F19`/`已禁用`/`更改按键`（轮 3 未改）。`proof/dsh-palbox052` 35 文件；离线复核 `Verify-PalboxIsolation.ps1` 通过（4/4）。

**边界**：`PKM_LAB_HUD01` 无基地；原模组无合法 BaseCamp 时发送本地系统通知（“无法访问终端/未找到合法 Palbox”类，未读取文案）。故本证据证明真实回调触发、映射切换、禁用/恢复及 `L` 独立；**未验证有基地时实际打开终端 UI、`PalHUDService.Push`、基地选择界面**。

### 4.2 PalScouter 面板动作四轮

**对象**：PalScouter 0.7.0；入口 `Scripts/main.lua` `5CF005E3…2231C2`；`config.lua` `77113382…F36D`；`dlls/main.dll` `37BA7E6F…80517`；`PalScouter.userconfig.lua` 哈希 `0223216e…8bdcf`（与原 lab 一致）。动作 `TogglePanel`，内部 token `"Toggle nearby panel"`，原 `F8`；候选 `F14`；其他动作尤其 `SHIFT+F8` 保留。

**隔离驱动**：等待 `hud.ready` 后按 `F8(119) → F14(125) → F8 → F14` 注入合成键态（与原 `host.cpp` panel 模式一致）。夹具钩住 `/Script/Engine.HUD:DrawText` 统计 `"NEARBY PALS"` 文本提交，每 1 秒记录一个 `frameWindow`，共 14 窗并写 `measure-done.txt`；同时用时间戳把 `[PalScouter] Nearby panel ON/OFF` 对齐到具体按键。

| 轮次 | 启动前配置 | UI 保存动作 / 回读 | PalScouter 快照 | 驱动同键注册候选数 F8/F14/F8/F14* | `Nearby panel ON` 对齐 | `OFF` 对齐 | 14 窗 HUD 文本次数 | 请求日志 |
|---|---|---|---|---|---|---|---|---|
| 0 基线 | 无 | 选 F14、暂存、应用、确认 / `F14` | `119:0` 有，`125:0` 无 | `2,0,2,0` | 按键 1（F8） | 按键 3（F8） | 合计 438，末窗 0 | 无 |
| 1 改键 | `F8->F14` | 禁用并确认 / `已禁用` | `125:0` 有，`119:0` 无 | `1,1,1,1` | 按键 2（F14） | 按键 4（F14） | 合计 495，末窗 0 | `[PalKeyManager] TogglePanel F8 -> F14 requested` |
| 2 禁用 | `F8->OFF` | 恢复原始按键并确认 / `更改按键` | `119:0`、`125:0` 均无 | `1,0,1,0` | 无 ON/OFF | 无 | 合计 0，全窗 0 | `[PalKeyManager] TogglePanel F8 -> OFF requested` |
| 3 恢复 | 空 PKM2 | 未再改写 | `119:0` 有，`125:0` 无 | `2,0,2,0` | 按键 1（F8） | 按键 3（F8） | 合计 451，末窗 0 | 无 |

\* 该计数来自驱动 trace 的 PalScouter 同 VK 候选行数（非执行次数）；F8 的 `1` 来自 `SHIFT+F8`（`119:65536`）仍注册。实际是否执行由 ON/OFF 日志、HUD DrawText 与时间戳对齐共同证明；快照验证 `119:65536` 四轮始终存在。

**结果**：四轮全部通过；`adapter PalScouter` 仅第 1/2 轮出现；UI 保存回读分别为 `F14`/`已禁用`/`更改按键`；`overrides.pkm` 校验和与行内容符合：`PalScouter 5CF0… TogglePanel F8 F14 -` → `… F8 OFF -` → 空 PKM2。`proof/dsh-palpanel052` 39 文件；`Verify-PalScouterIsolation.ps1` 通过（4/4）。

**边界**：HUD 计数是 `DrawText` 调用提交，不是像素/截图/帧率验收；无实体输入、无 Steam Input、无正式游戏其他模组组合。本轮只重验 `TogglePanel`；另外四个 PalScouter 动作及原模组自身保存行为未在本轮逐一重测。

### 4.3 Ring of Mercy Toggle 键盘四轮

**对象**：Ring of Mercy Toggle v1.1.0；脚本哈希 `C522AB80…C34AD2`；动作 `ToggleRing`；原键 `FIVE`（顶行 5，`Key.FIVE=0x35=53`），候选 `F19`，对照 `F20`；`LB+L3` 手柄轮询是独立路径。

**隔离驱动**：进入独立世界并等待 12 秒（让 `inventory()`/每 3 秒状态循环稳定）后写 `ring.ready`，按 `'5'(53) → F19(130) → F20(131)` 注入合成键态，只筛选 `RingOfMercyToggle` 注册行；每轮结束后等 2 秒收尾。

| 轮次 | 启动前配置 | UI 保存动作 / 回读 | Ring 快照 | 同键注册候选数 5/F19/F20 | 原模组动作日志对齐 | 请求日志 |
|---|---|---|---|---|---|---|
| 0 基线 | 无 | 选 F19、暂存、应用、确认 / `F19` | `53:0` 有，`130:0`/`131:0` 无 | `1,0,0` | `no Ring of Mercy found` 对齐按键 1（5） | 无 |
| 1 改键 | `FIVE->F19` | 禁用并确认 / `已禁用` | `130:0` 有，`53:0`/`131:0` 无 | `0,1,0` | `no Ring of Mercy found` 对齐按键 2（F19） | `[PalKeyManager] ToggleRing FIVE -> F19 requested` |
| 2 禁用 | `FIVE->OFF` | 恢复原始按键并确认 / `更改按键` | `53:0`/`130:0`/`131:0` 均无 | `0,0,0` | 无 Ring 动作日志 | `[PalKeyManager] ToggleRing FIVE -> OFF requested` |
| 3 恢复 | 空 PKM2 | 未再改写 | `53:0` 有，`130:0`/`131:0` 无 | `1,0,0` | `no Ring of Mercy found` 对齐按键 1（5） | 无 |

**结果**：四轮通过；`overrides.pkm` 行依次为 `RingOfMercyToggle C522… ToggleRing FIVE F19 -` → `… FIVE OFF -` → 空 PKM2；`adapter RingOfMercyToggle` 仅第 1/2 轮出现。`proof/dsh-ring052` 35 文件；`Verify-RingIsolation.ps1` 通过（4/4）。

**边界**：`PKM_LAB_HUD01` 无 `Accessory_Nonkilling`，原模组走到 `no Ring of Mercy found`，只证明**键盘注册、改键、禁用、恢复及真实回调执行**。未验证实际装备/卸下、`Ring of Mercy: ON/OFF` HUD 指示与文字绘制、攻击留 1 HP 等实战效果；未验证 `LB+L3` 在改键/禁用后的独立行为；未验证实体输入与完整模组组合。

### 4.4 构建与 CTest

- 命令（Fork 根目录）：
  ```powershell
  pwsh -NoProfile -File .\tools\Build.ps1 -UE4SS .\vendor\UE4SS.dll
  ```
- `Build.ps1` 完成：导出符号/生成导入库 → 构建 WPF EXE/TestUI 并跑离屏 UI 测试 → 生成脚本/EXE/语言哈希 → CMake Release → 构建 `main.dll` → CTest → 复制 `dist\PalKeyManager`。
- 三个提交时点的完整构建均通过并保存在证据中：
  - `proof/dsh-palbox052/build.log`：**7/7 CTest**；
  - `proof/dsh-palpanel052/build.log`：**8/8 CTest**；
  - `proof/dsh-ring052/build.log`：**9/9 CTest**（最终）。
- 最终 9 项测试：`register_semantics`、`native_entry_guard`、`native_fixture_guard`、`palbox_fixture_guard`、`palscouter_fixture_guard`、`ring_fixture_guard`、`language_preferences`、`direct_plans`、`settings`。
- `tests/host.cpp` 只编译进 `lab_driver`（`EXCLUDE_FROM_ALL` 测试目标），**不在安装包 10 文件内**。本次新增/修改的 Lua 夹具与 PowerShell 脚本全部在 `tests/`，不复制进 `dist`/安装包。
- 最终 `dist\PalKeyManager` 10 文件与 `proof/dsh-palbox052/package.sha256`、`proof/dsh-palpanel052/package.sha256`、`proof/dsh-ring052/package.sha256` 完全一致（三处证据同时核对）。

当前 Fork 包 10 项指纹（三套证据相同）：

```text
dlls\main.dll 05829DCCB851D884EBE472127AB970C673CC797EF741D94DFABDB388CF2AF8DF
enabled.txt 7EB70257593DA06F682A3DDDA54A9D260D4FC514F645237F5CA74B08F8DA61A6
Get-Keys.ps1 F0B0B5986D8BED07F862EEBF7131E37C315DBD2C6F734BFB7F297804D65D67BA
locales\en.json A8FDE1670CA362D84F2860EF27F1EFFF98C94CB4C746E075352C78020F1C27F0
locales\zh-Hans.json 963DB983B09A83264E48984A0855CCE02E6808A90120D1BC5751BF540692A279
owner.id 2DBB3969BD4B0C9FD9D4D5A86E24DEA37BD67C92801D3230DF738C7E944432A5
PalKeyManager.exe 4F07E5C8ECC538ADE140CC4927D65E74661F3F4F8A28D9C788E842DFE44CB767
README.txt 4CCF09B0C1D9D2567B2CB421CB46E02AE4A52F32CB07C0B7E92A8808A29027F0
Scripts\main.lua 078F5B82C4CEB40E1C07A11E332DD7447E77BF3C25F0238D0B7E439B75D28D79
Set-Keys.ps1 B6A4179BBEE47D0F2250CBCFE586907A4E43DCAA1434F54FCA7D4F096AAED486
```

### 4.5 完整性与边界

- 三套四轮验证的每一轮都从实际进程结束后复制证据并核对：
  - 进程退出码 0（未强制关停；超时仅向 UnrealWindow 发正常 `WM_CLOSE`）；
  - `session.log` 含 `PalKeyManager 0.5.2`；
  - 包 10 文件与 Fork `dist` 一致；
  - 每轮前后外部保护状态 440 项（真实 `Saved\Config`、正式游戏 `Mods`、Palium、工坊内容 `.ini/.lua/.json/.txt/.dll/.state` 哈希 + 真实 `SaveGames` 文件长度/mtime）`Compare-Object` 差值 0；
  - 目标模组源文件/配置哈希前后不变（Palbox 3 文件、PalScouter 3 文件、Ring 1 文件）；
  - 测试结束恢复 lab 备份并停用 PKMLab/PKMInspector 测试脚本（`PKMInspector` 回到 `scenario="disabled"`）。
- 未启动正式游戏；未写正式安装、正式用户配置/存档；原仓库保持只读。

## 5. 逐提交改动明细

### 5.1 `f1a4a0688c6bc3fd0324a9a65f38f9afcaa55b4a` — 建立 DSH 独立开发仓库并记录隔离基线

- `NEXT-PROMPT.md`：维护路径指向 Fork，新增 DSH 隔离规则、push 禁用和等待 Codex 审查说明；明确原仓库 `LocalSessions`/`build`/`dist` 未克隆。
- `PROGRESS.md`：记录 Fork 路径、分支、基线、隔离配置、验证结果、范围边界。
- 2 文件，+17/-3。此提交完成前已做 `git clone --no-local`、独立对象库/alternates 检查、`git fsck`、fetch 成功和两种 push 拒绝验证。

### 5.2 `22b343afb99c200e943864dc5c728db3361f4bc4` — 补充 Palbox Anywhere 四轮隔离验证夹具与证据

非证据文件 7 个，+849/-3；连同证据共 42 文件，+6854/-3：

- `tests/host.cpp`（+10/-2）：新增 `driverPath(fs::path)`（行 36 起）：读取 `driver-name.txt`，限制文件名 `[A-Za-z0-9._-]`、≤64 字符、拒绝 `..`，否则回退 `driver.txt`；构造函数 `trace(driverPath(dir))`。
- `tests/palbox-launch.lua`（新增 366 行）：Fork lab 路径守卫、原生 UI 搜索/选键/暂存/应用/确认、阶段 0–3 状态机、离线登录提示关闭、Palbox 通知统计、结果/完成/错误标记；仅复制到 lab `PKMInspector`。
- `tests/Invoke-PalboxIsolation.ps1`（新增 370 行）：Fork 根/Steam/无游戏/隔离标记/哈希检查、包复制、lab 备份恢复、逐阶段驱动与文件证据、退出与保护状态断言、清理。
- `tests/Verify-PalboxIsolation.ps1`（新增 87 行）：离线复核 `proof/dsh-palbox052` 的摘要、包清单、4 个阶段 driver/UE4SS/session/snapshot/PKM2/通知/请求。
- `tests/CMakeLists.txt`：新增 `palbox_fixture_guard`（用项目 Lua VM 对夹具做语法/守卫测试；该提交时 7 项 CTest）。
- `proof/dsh-palbox052/`（35 文件）：`build.log`、`package.sha256`、`summary.txt`、`stage0..3/{UE4SS.log,session.log,snapshot.tsv,driver.txt,overrides.pkm,palbox-result.txt,palbox-done.txt,package.sha256}`。
- `TESTS.md`、`COMPATIBILITY.md`：新增 Palbox 轮次结果、证据、Steam 离登/无基地边界与兼容说明。

### 5.3 `5ca191aa0415e06616e6110f420777ff9954891a` — 修正原生确认窗文档并记录 DSH 验证进度

- `NATIVE-UI.md`：修正第 52、60 行旧 0.5.0“内容区内确认窗”描述，改为 0.5.2 设置根画布全锚点居中显示（+2/-2）。
- `PROGRESS.md`：新增 Palbox 阶段进展、修改文件、测试、未验证项、已知环境/残留、下一步建议（+10）。
- 2 文件，+12/-2。

### 5.4 `ad4b15b10dffb5ea8a5360a2729da376d5bec1fa` — 增强隔离驱动并补充 PalScouter 四轮隔离验证

非证据文件 10 个，+900/-11；连同证据共 49 文件，+6961/-11：

- `tests/host.cpp`：新增 `localStamp()`（当前行 45 起）并在 `HUD ready`、每按键步、`complete` 写入本地时间戳；新增 `ring` 模式（当前行 64、93–107、133–139 附近）：`ring.lab` 优先级高于 `box.lab`/`panel.lab`，过滤 `RingOfMercyToggle`，等待 `ring.ready` 后按 `5(53)→F19(130)→F20(131)` 发键；panel/box 原序列保持不变。注：Ring 模式在该提交已就绪，Ring 夹具与证据在下一提交补齐。
- `tests/Invoke-PalScouterIsolation.ps1`（新增 389 行）与 `tests/palscouter-launch.lua`（新增 353 行）：PalScouter 原生 UI 编辑、世界恢复、HUD DrawText 14 窗口统计、`measure-done.txt`、驱动/ON-OFF 时间对齐、阶段状态机。
- `tests/Verify-PalScouterIsolation.ps1`（新增 103 行）：离线复核 HUD 窗口、ON/OFF 时间戳/key 对齐、快照、PKM2、包哈希、会话/请求日志。
- `tests/Invoke-PalboxIsolation.ps1`、`tests/Verify-PalboxIsolation.ps1`：各 ±2 行，让旧 Palbox 证据与后续带时间戳驱动日志都兼容（剥离可选时间戳前缀）。
- `tests/CMakeLists.txt`：新增 `palscouter_fixture_guard`（该提交时 8 项 CTest）。
- `proof/dsh-palpanel052/`（39 文件）：`build.log`、`package.sha256`、`summary.txt`、`stage0..3/{UE4SS.log,session.log,snapshot.tsv,driver.txt,overrides.pkm,palpanel-result.txt,palpanel-done.txt,measure-done.txt,package.sha256}`。
- `TESTS.md`、`COMPATIBILITY.md`、`PROGRESS.md`：PalScouter 结果/边界/进度。

### 5.5 `679a9f4c0dffc4451bf52fd10feacf169eb2c2ac` — 补充 Ring of Mercy Toggle 键盘四轮隔离验证

非证据文件 7 个，+800/-1；连同证据共 42 文件，+6763/-1：

- `tests/ring-launch.lua`（新增 334 行）：世界恢复、12 秒稳定等待、Ring 状态机、原生 UI 编辑与验收。
- `tests/Invoke-RingIsolation.ps1`（新增 351 行）：完整包/备份/进程/证据/保护状态校验，Ring 专用 3 键序列与模组日志时间对齐。
- `tests/Verify-RingIsolation.ps1`（新增 91 行）：离线复核 Ring 四轮证据。
- `tests/CMakeLists.txt`：新增 `ring_fixture_guard`（最终 9 项 CTest）。
- `proof/dsh-ring052/`（35 文件）：`build.log`、`package.sha256`、`summary.txt`、`stage0..3/{UE4SS.log,session.log,snapshot.tsv,driver.txt,overrides.pkm,ring-result.txt,ring-done.txt,package.sha256}`。
- `TESTS.md`、`COMPATIBILITY.md`、`PROGRESS.md`：Ring 结果/边界/进度。

### 5.6 没有改动的地方

- `src/`（主模组 C++ 与 `register.lua`、适配器/直接注册解析）无改动；
- `package/`（游戏内原生 Lua UI、语言 JSON、安装辅助脚本、README）无改动；
- `ui/`（WPF 备用编辑器/Catalog/Settings/NativeData）、`tools/`、根 `CMakeLists.txt` 无改动；
- 原仓库 `D:\Projects\PalKeyManager` 未提交/修改任何文件；其原有未跟踪计划文档未动；
- 正式安装目录 `…\UE4SS\Mods\PalKeyManager`：10 个包文件仍匹配原 0.5.2 清单；`overrides.pkm`（70 B）、`language.txt`（7 B）、`culture.txt`（7 B）大小/mtime 基线未变；
- 未向任何远程仓库 push，未合并到 `main` 或原仓库。

## 6. 关键哈希与定位索引

### 6.1 被验证模组入口

| 来源 | 文件 | SHA-256 |
|---|---|---|
| Palbox Anywhere | `Scripts/main.lua` | `E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC` |
| Palbox Anywhere | `Scripts/PalboxAnywhereConfig.lua` | `B13C81B0682675A913EDD26688F397FF36A69C10455FBCB4ED237822ED224FD6` |
| Palbox Anywhere | `Scripts/PalboxSelectorUI.lua` | `E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28` |
| PalScouter | `Scripts/main.lua` | `5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2` |
| PalScouter | `Scripts/config.lua` | `77113382564FFBD8399340626AE0D1DD5332E93268015DF9308D5AD1F2DFF36D` |
| PalScouter | `dlls/main.dll` | `37BA7E6FAB12D476CA9DE13500483A3C21062470FBC5262EE467EFBB5E8B0517` |
| PalScouter | `PalScouter.userconfig.lua` | `0223216E72D9F1179F00477D51CB04E834A84814572DA7455A9017F79E78BDCF`（与原始 lab 一致） |
| Ring of Mercy Toggle | `Scripts/main.lua` | `C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2` |

主模组（未改）：`Scripts/main.lua = 078F5B82…D28D79`，`PalKeyManager.exe = 4F07E5C8…4CB767`，Fork `dlls/main.dll = 05829DCC…AF8DF`。

### 6.2 证据目录与复核脚本

| 套件 | 证据目录 | 离线复核脚本 | 结果 |
|---|---|---|---|
| Palbox Anywhere | `proof/dsh-palbox052/`（35 文件） | `tests/Verify-PalboxIsolation.ps1` | 4/4 通过；摘要 `summary.txt` |
| PalScouter | `proof/dsh-palpanel052/`（39 文件） | `tests/Verify-PalScouterIsolation.ps1` | 4/4 通过；摘要 `summary.txt` |
| Ring | `proof/dsh-ring052/`（35 文件） | `tests/Verify-RingIsolation.ps1` | 4/4 通过；摘要 `summary.txt` |

复核命令（在 Fork 根目录，只读）：

```powershell
pwsh -NoProfile -File .\tests\Verify-PalboxIsolation.ps1
pwsh -NoProfile -File .\tests\Verify-PalScouterIsolation.ps1
pwsh -NoProfile -File .\tests\Verify-RingIsolation.ps1
```

`Verify-*.ps1` 只重验留存证据，不启动游戏；新版本/新源码必须重新进行隔离实机测试。

## 7. 本地环境残留与可复现性

- **已还原**：lab 的 `PalKeyManager` 完整包/日志、`profile`、`PKMInspector/Scripts/main.lua`、`PKMLab/dlls/main.dll` 均按运行前备份还原；`PKMLab/enabled.txt`、`palbox/palpanel/ring` 标记、`overrides.pkm`、临时 `language.txt` 已移除；`hud.ready` 恢复为初始 `lab`，原始 `driver.txt`（196 B）未改。
- **忽略目录残留**：`LocalSessions/2026-12-17/work/lab/game/` 下仍留有部分被系统占用的 `driver-dshpalpanel2-stage*.txt`、`driver-dshpalpanel3-stage*.txt`、`driver-dshring1-stage*.txt` 副本（每轮独立命名，避免互相影响），都在 `.git/info/exclude` 的 `LocalSessions/` 下，不在版本库且不影响后续轮次；`evidence/` 中还留有失败试验 `dshpalbox1..3`、`dshpalpanel1..2`、`diag1..3`（未提交）。
- **未纳入版本库的本地资产**：`vendor/RE-UE4SS`、`vendor/UE4SS.dll`、`build/`、`dist/`、`LocalSessions/`。`lab_driver` 需在 VS 开发环境执行：
  ```powershell
  cmake --build D:\Projects\PalKeyManager-DSH\build --target lab_driver
  ```
  （`Build.ps1` 默认不构建 `EXCLUDE_FROM_ALL` 的 `lab_driver`；最终 `build/tests/lab_driver.dll` 已按 `tests/host.cpp` 重建。）
- **Steam 状态**：测试时 Steam 进程在但账号离登（11:29:41 断开）；当前报告中所有结果来自该环境并经过隔离进程内关闭登录提示。若需复测线上登录或多人环境，需用户在 Steam 恢复登录后重新在隔离副本按同一脚本执行。
- **证据匹配提示**：`proof` 原始日志在 Git 提交时按 `.gitattributes` 自动规范化为 LF；工作区文件在测试时由运行生成；验证脚本对行尾/时间戳格式兼容。原始日志中本地绝对路径属于本机隔离路径，不涉及正式存档内容。

## 8. 尚未验证与已知边界（必须保留）

1. **Palbox Anywhere**
   - 未验证有基地世界中实际 `PalHUDService.Push` / 终端打开界面 / 基地选择列表和授权条件。
   - 本轮只改「打开终端」；选择器 `L` 仅验证作为未修改动作仍工作，未执行选择基地。
   - 已证明无基地通知变化与真实回调执行，不等于终端 UI 成功打开。
2. **PalScouter**
   - 只重验 `Toggle nearby panel`；其余 4 个动作（设置、排序、瞄准卡、翻页）、导航/选择器只读键、原模组自行保存行为未在本轮逐一重验（历史证据仍在旧 `proof`）。
   - `DrawText` 调用计数不是像素/截图/真实人眼画面或帧率；`frameWindow` 是统计调用次数而非性能基准。
3. **Ring of Mercy Toggle**
   - 世界无 `Accessory_Nonkilling`，日志仅到 `no Ring of Mercy found`；未验证真实摘戴、HUD 指示、战斗留 1 HP 等效果，也未验证 `LB+L3` 轮询在改键/禁用后的独立性。
4. **共同未验证**
   - 实体键鼠/滚轮/拖滚动条/焦点/失焦、中文 IME、真实手柄导航、Steam Input；
   - 正式游戏完整模组组合与加载顺序差异、Palium 独立轮询重叠、其他用户配置；
   - 画面分辨率/DPI/超宽/中文长文本的像素验收、性能/长期稳定性（属计划后续阶段）；
   - 因 Steam 离登，未验证在线/多人状态下的启动路径；只使用单机隔离世界。
5. **已知非阻塞事项**
   - Fork 包 `main.dll`、`Get-Keys.ps1`、`Set-Keys.ps1` 字节与历史 0.5.2 清单不同（见 3.2），需要 Codex 决定接受“新 Fork 基线”还是要求恢复历史字节；当前所有新证据以 Fork 自身清单为准。
   - 旧原文 `proof/native052` 仍是原 0.5.2 历史证据，未更新，不应拿它验证 Fork 当前构建。

## 9. 建议 Codex 审查重点

1. **范围与隔离**：确认 `git diff 2bdc9da..HEAD -- src package ui tools CMakeLists.txt` 为空；所有改动只在 `tests/`、`proof/`、根文档。
2. **测试代码 review**：
   - `tests/host.cpp` 是 lab-only（`EXCLUDE_FROM_ALL`）且不进包；检查新增的 `driverPath`、`localStamp`、`ring` 分支是否仅在项目自有隔离 lab 下生效，是否保留原 `box`/`panel` 行为。
   - 检查三套 Lua 夹具与 PowerShell 脚本的路径守卫、备份恢复、preflight 保护、日志断言是否有遗漏或过拟合（例如仅检查自生成日志，不验证真实过程）；可对照 `proof/dsh-*` 原始日志与 `tests/Verify-*`。
3. **文档与基线**：确认 `NATIVE-UI.md` 修正符合 0.5.2 代码；确认三套新包清单（`05829DCC…`）与旧 `proof/native052` 的关系可接受。
4. **环境说明**：确认 Steam 离登场景下关闭隔离进程内网络弹窗不影响单机测试结论的定位；如需线上登录状态下验证，由用户操作实体/登录环境后重跑。
5. **后续建议**：合并前保持提交历史不变；合并到正式仓库/安装由 Codex/用户决定。下一步计划项若继续自动化，可优先补异常保存（并发修改、写失败、重复提交、保存中切页）、分辨率/长循环/压力，以及需用户参与的实体键鼠、中文输入、失焦、真实手柄、真实基地和戒指条件验证。

## 10. 复现与核对命令

```powershell
cd D:\Projects\PalKeyManager-DSH
git status --short --branch
git log --oneline origin/main..HEAD
git diff --stat 2bdc9da..HEAD -- src package ui tools CMakeLists.txt

# 离线复核（只读，不需要启动游戏）
pwsh -NoProfile -File .\tests\Verify-PalboxIsolation.ps1
pwsh -NoProfile -File .\tests\Verify-PalScouterIsolation.ps1
pwsh -NoProfile -File .\tests\Verify-RingIsolation.ps1

# Fork 完整构建（需要本地 vendor/RE-UE4SS 与 vendor/UE4SS.dll，或由 Build.ps1 下载/读取）
pwsh -NoProfile -File .\tools\Build.ps1 -UE4SS .\vendor\UE4SS.dll
```

最终提交链：

```text
679a9f4c0dffc4451bf52fd10feacf169eb2c2ac  补充 Ring of Mercy Toggle 键盘四轮隔离验证
ad4b15b10dffb5ea8a5360a2729da376d5bec1fa  增强隔离驱动并补充 PalScouter 四轮隔离验证
5ca191aa0415e06616e6110f420777ff9954891a  修正原生确认窗文档并记录 DSH 验证进度
22b343afb99c200e943864dc5c728db3361f4bc4  补充 Palbox Anywhere 四轮隔离验证夹具与证据
f1a4a0688c6bc3fd0324a9a65f38f9afcaa55b4a  建立 DSH 独立开发仓库并记录隔离基线
2bdc9da5640c34d1186189600f31c25113ede4e6  原仓库 main 基线（0.5.2）
```

本报告仅陈述已取得证据和明确边界；请 Codex 按上述审查重点复核后决定是否合并。
