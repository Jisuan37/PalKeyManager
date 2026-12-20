# 已启用模组按键逐动作覆盖表（含 AutoPick2 本轮落地状态）

**2026-12-19 补充，代码 `8c88c14`。** 开发版新增 BPModLoaderMod 的 Insert 及 SmartPause 1.3.17 的 Esc/M/B 四个候选。另在未启用的 LineTraceMod、SplitScreenMod 识别出 F3 和 Ctrl+Y/U/I。四个入口共八个动作已做[离线注册测试](TESTS.md)。只有启动后证据完整的条目才可改绑。下文的历史数量、专用适配优先级和“仅别名”均保留当时口径，不能作为新构建的实机结果。

2026-12-19 更新。AutoPick2 专用适配已合入本地 `main`，仅完成[离线验证](TESTS.md)。下表的正式安装、快照及历史回放仍对应原审计日期。

- 审计时间：2026-12-17 17:29–17:42（Asia/Hong_Kong），原始只读审计报告保留于 `LocalSessions\2026-12-17\work\autopick\coverage.md`（SHA-256 `d166e3b852ee9bf1d0301d2208d4706070a484b7c5d0a321e3ca27285b5324c8`）。审计时未执行 Lua、构建、测试、启动游戏或修改任何正式/第三方/仓库受跟踪文件。
- **本轮落地更新（2026-12-17 18:16 +08:00，后续补充 18:47；历史记录与更正）**：AutoPick2 候选已在 Fork `dsh/development` 落地并提交为 `1533ce9` / `fc0edb6`；完整 `tools/Build.ps1`、`TestUI`、CTest 11/11 与当时 92 项回归为历史结果。历史 `proof\dsh-autopick052-r4` 四轮功能通过，但旧运行器在准备/清理阶段违规写入/删除/还原 lab AutoPick2 与 `mods.txt`，且旧弹窗规则过宽；`proof\dsh-autopick052-nopkm` 原键回调有证据，但停用 PKM 两次退出各产生 UE4SS 崩溃转储（`0xC0000005`，`UE4SS.dll+0xB0B1B2`，绝对地址不同），退出验收未关闭、根因未定，旧 `snapshot.tsv` 是保留旧副本而非本轮新快照。Ring r4 实际提交 `09feadf`，Palbox/PalScouter r4 `de11c1a`。2026-12-17 后续返修（代码 `a4a304c`，文档 `8a6218f`）已完成离线修复，并在干净树实际通过完整 `tools/Build.ps1`、TestUI、CTest **11/11** 与 `Test-IsolationReview.ps1` **117 项**（详见 [CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md](CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md)）；**实机复测待合规环境**。**正式安装仍未合并、未安装、未发布；历史证据保留。**
- 正式安装基线仍为 0.5.2 / 原 `59e838a` 对应安装；审计时的“正式可改键=3（Palbox×2、Ring 键盘）”不变。Fork 本轮新增可改键 **1 个受限动作**：`AutoPick2/ToggleAutoPick`（固定 main.lua `6B4D…E76A`、5 字段配置、仅 CONTROL/ALT/SHIFT 修饰、验证键序列 ALT+L→F20→OFF→ALT+L；空修饰/配置/版本变化均继承）。下文第 1–8 节保留审计时只读口径；其中“未提交候选/待完成”的叙述是 17:42 的历史状态，当前实现与实机证据以本节、`DSH-PROGRESS.md`、`TESTS.md` 与 `proof\dsh-autopick052-r4` 为准。
- 仓库：`D:\Projects\PalKeyManager-DSH`，分支 `dsh/development`。审计时 HEAD `59e838a`；实现/测试提交 `1533ce9`（适配、解析、UI 对账与失败反例、隔离夹具）、`fc0edb6`（离线弹窗窄允许、驱动帧/加载资产/校验修正）。工作树锁定哈希见第 8 节（历史）。
- 正式模组根目录（下文简写 `MODS`）：`D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\Mods`
- 正式 UE4SS：`MODS\..\UE4SS.log`（v4.0.0，SHA `30afe5ff`，本次日志时间 2026-12-17 14:02:55–14:07:36）。
- 正式 PKM：`MODS\PalKeyManager`；`session.log` SHA-256 `8cad64ec15cca1c759b96f165c7257059c61053ed6d3a8b384ceb45b5ead6907`；`snapshot.tsv` SHA-256 `2c32e82e500679c3d5ff854c156667e385d3a32ec092b4dba2e0b79556fc2ad1`；`Scripts\main.lua` SHA-256 `078f5b82c4ceb40e1c07a11e332dd7447e77bf3c25f0238d0b7e439b75d28d79`；`dlls\main.dll` SHA-256 `9cbbfdf2c50360de40050e6c874a1d4e9a1ae0f3cba6d9f5fdd928fd9dd51ba7`；`PalKeyManager.exe` SHA-256 `4f07e5c8ecc538ade140cc4927d65e74661f3f4f8a28d9c788e842dfe44cb767`。10 个运行文件与 `D:\Projects\PalKeyManager-DSH\proof\native052\package.sha256:1-10` 一致，且 `package\Scripts\main.lua` 与已安装文件相同。

## 1. 统计口径、分母与去重

### 1.1 模组分母

- `MODS` 下共 24 个目录：23 个模组目录 + 1 个 `shared` 辅助目录（仅 `UEHelpers\UEHelpers.lua`，不在 `mods.txt`，不是模组）。
- `MODS\mods.txt`（SHA-256 `9f255ef205f55676f51dbc7cd20b6cd8ca03c495da623109a17ceea5d1637387`）列出 22 个模组：14 个 `: 1`、8 个 `: 0`：
  - 启用（14）：`BPML_GenericFunctions`(:6)、`BPModLoaderMod`(:7)、`GuildStorageIndex`(:12)、`ImmersivePalworld`(:13)、`MapUnlocker`(:14)、`RemoteFastTravel`(:15)、`SmartPalFeeding`(:16)、`SmartPause`(:17)、`SphereRecall`(:18)、`TrueMercy`(:19)、`AutoPick2`(:20)、`PalboxAnywhere`(:21)、`PalSquadAllOut`(:23)、`RingOfMercyToggle`(:24)。
  - 禁用（8，全部是残留目录，不计入分母/冲突）：`CheatManagerEnablerMod`(:1)、`ConsoleCommandsMod`(:2)、`ConsoleEnablerMod`(:3)、`SplitScreenMod`(:4)、`LineTraceMod`(:5)、`PalScouter`(:22)、`PalworldKeymapCenter`(:25)、`Keybinds`(:27)。
- `PalKeyManager` 不在 `mods.txt` 中，靠 `MODS\PalKeyManager\enabled.txt` 启用；该文件 2 字节 `0D 0A`（空白 CRLF，SHA-256 `7eb70257593da06f682a3ddda54a9d260d4fc514f645237f5ca74b08f8da61a6`）。全目录及 `MODS` 根下均未发现其他 `enabled.txt` 或任何 `disabled.txt`。
- 因此“已启用模组”分母 = **15**（14 个 `mods.txt : 1` + `PalKeyManager`），含 2 个框架/加载器模组；`shared` 与 8 个禁用目录排除。UE4SS 正式日志的启动顺序与此一致：`MODS\..\UE4SS.log:8-10`、`:1121-1125`、`:1126-1300`，实际启用 15 个。

### 1.2 动作口径、去重规则与未知项

- 一个“动作”= 一个可独立识别的输入触发条目（`模组 + 动作 ID + 原组合`）。同一模组的多个键分别计数（如 PalboxAnywhere 开终端/选基地=2；Ring 键盘/手柄=2；PalSquad 的 INI 字段逐项计）。
- 运行时快照按 `(source, vk, mask, kind)` 保留每一行；同 VK 不同 mask/source **不合并**：`PalboxAnywhere` 的 `L`（mask 0）与 `AutoPick2` 的 `ALT+L`（mask 262144）是两项，当前不是冲突。重复日志（Immersive/PKM 多次 attach、GuildStorageIndex 每 30 秒 waiting）只计一次动作；重复扫描 snapshot 不重复计数。
- 静态扫描只用于“声明”，不等于运行时注册，更不等于可改键。注释、变量名 `key`、`IsInputKeyDown` 采样、禁用目录、`shared` 辅助文件均不计为独立动作。未启用目录不产生冲突。
- 分母分层写清，禁止把不同口径相加后冒充“可改键数”：
  1. 已启用模组：**15**。
  2. 本表可辨认的已知动作条目：**25**（不含 SmartPause 被配置关闭的 F8/F9 条件项，也不含 Immersive 仅旁路观测的 F 手势）。另有 **1 个已启用模组（MapUnlocker）动作情况未知**，不能记为 0。未知/待证实项包括 SmartPause 的 3 个延迟注册键、PalSquadAllOut 的 13 条配置键的实际蓝图触发、MapUnlocker 的重度混淆脚本。
  3. 正式启动 `snapshot.tsv`：**5 行 / 4 个来源**，不是 5 个可改键。
  4. 正式安装 PKM 0.5.2 的受管“native rows”：**25 行 = 3 可改键 + 20 仅只读 + 2 仅别名**（与 `UE4SS.log:1348` 的 `native rows=25 game=38` 中 25 可由 HEAD 代码静态重算吻合；38 条游戏原生行是只读行，不计入模组动作分母）。其中 Palium 6 行为独立 DLL 的行，不是启用模组目录；PalSquad 13 行为用户配置只读行。
- 分类标签：
  - **可改键**：正式安装代码有 hash/配置/快照对账的 direct 或专门适配，且本次快照观察到对应注册（本审计未做写测试）。
  - **仅只读**：能显示原键/配置，但无写路径（明确只读或游戏原生只读行）。
  - **仅别名**：观察到未知注册，只能给该快照行起别名，不能改键。
  - **未观察到注册 / 待确认**：有声明或延迟代码，但本次快照/正式日志无对应注册证据。
  - **无按键动作**：仅配置/钩子/蓝图/DLL，没有独立按键动作。
  - **未知**：混淆/二进制/证据不足，不能断言有或没有。

## 2. 已启用模组总表（15 个）

| 模组 | 启用依据 | 已知动作数 | 正式运行时观察 | 正式安装 PKM 当前状态 |
|---|---|---:|---|---|
| AutoPick2 | `mods.txt:20` | 1 | `snapshot.tsv:4`：`76/262144`=ALT+L；`UE4SS.log:1288-1289` 启动+Hook；`session.log:13` start，无 settings/direct 行 | **仅别名**（未知按键行，不可改键）；工作树已有未提交 AutoPick direct 候选，见第 4 节 |
| BPML_GenericFunctions | `mods.txt:6` | 0 | `UE4SS.log:1126` 启动；无键注册 | 无按键行 |
| BPModLoaderMod | `mods.txt:7` | 1 | `snapshot.tsv:3`：`45/0`=INS；`UE4SS.log:1149-1155` 启动及加载 PalSquad | **仅别名**（未知按键行） |
| GuildStorageIndex | `mods.txt:12` | 0 | `UE4SS.log:1157-1158` 启动 waiting，无键；原生状态 `unsupported_executable_sha256`、stopped | 无按键行（仅配置/native DLL；DLL 也未激活） |
| ImmersivePalworld | `mods.txt:13` | 3（2 游戏 Player Action + 1 硬编码 FOV 滚轮） | `UE4SS.log:1310-1311` 默认注册 F5/F1，`:1339` 等 attach；不在 UE4SS 输入快照通道 | 2 个 Player Action 作为游戏原生只读行；硬编码 Alt+wheel 无行 |
| MapUnlocker | `mods.txt:14` | 未知 | `UE4SS.log:1266-1267` 仅启动+`NotifyOnNewObject PalGameSetting` | 无行；混淆脚本，动作未知 |
| PalKeyManager | `enabled.txt` | 0（全局模组热键；自身 UI 手势不计） | `UE4SS.log:1299-1300` 启动；`session.log:19-21`；自身无 RegisterKeyBind | 管理器本身；游戏页 38 条原生行只读 |
| PalSquadAllOut | `mods.txt:23` | 13（配置声明，实际触发未证实） | `UE4SS.log:1292-1294` 启动/配置；`:1305-1327` BPModLoader 加载 ModActor；无键注册日志/快照 | **仅只读** 13 行（读 live INI；蓝图触发未确认） |
| PalboxAnywhere | `mods.txt:21` | 2 | `session.log:14-16` direct 两键；`snapshot.tsv:5-6` K/L；`UE4SS.log:1290` | **可改键** 2（direct + settings + hash + 快照精确对账） |
| RemoteFastTravel | `mods.txt:15` | 0 | `UE4SS.log:1268-1270` Loaded；仅有配置与 ShowCommonUI Hook | 无按键行 |
| RingOfMercyToggle | `mods.txt:24` | 2（FIVE + LB+L3） | `snapshot.tsv:2`：`53/0`=5；`UE4SS.log:1295-1296` 声明 5 / LB+L3 | 键盘 FIVE **可改键**；手柄 LB+L3 **仅只读** |
| SmartPalFeeding | `mods.txt:16` | 0 | `UE4SS.log:1271-1277`、`:1303-1304` 仅阈值/行为 Hook | 无按键行 |
| SmartPause | `mods.txt:17` | 3（ESC/M/B，延迟声明）；另 2 个条件键（F8/F9）当前关闭 | `UE4SS.log:1278-1281` 启动后 waiting；无键注册，无 snapshot 行 | **未观察到注册/待确认**，无行 |
| SphereRecall | `mods.txt:18` | 0 | `UE4SS.log:1282-1284` Hook ready；源码仅 Hook | 无按键行 |
| TrueMercy | `mods.txt:19` | 0 | `UE4SS.log:1285-1287` 仅伤害 Hook | 无按键行 |

## 3. 逐动作覆盖表

> 路径中 `MODS\...` 均位于上文绝对路径 `D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\Mods` 下；日志行号为文件内 1 起始行号。

| # | 模组·动作 | 原键 | 源/运行时证据 | snapshot | 正式进行 PKM 分类 | 写支持前仍缺的证据 |
|---:|---|---|---|---|---|---|
| 1 | AutoPick2·`ToggleAutoPick`（CDO_ENABLED 切换） | ALT+L | `MODS\AutoPick2\Scripts\main.lua:5,72-74`，`config.lua:8-12`；SHA-256 main `6b4d…e76a`、config `292744…6c52`；`session.log:13`、`snapshot.tsv:4`、`UE4SS.log:1288-1289` | 已观察 1 行 | **仅别名**（正式安装 DLL 无 AutoPick 分支/字符串，session 无 settings/direct） | 见第 4 节：提交+全量构建/CTest+隔离四轮+完整包重装+新正式日志/快照 |
| 2 | BPModLoaderMod·手动重载 BP 模组 `LoadMods` | INS | `MODS\BPModLoaderMod\Scripts\main.lua:269-273`（`RegisterKeyBind(Key.INS,…)`），SHA-256 `40d02e6c…77ebd7`；`snapshot.tsv:3`；`UE4SS.log:1149-1155` | 已观察 1 行 | **仅别名**（未知按键行） | 需决定是否把加载器框架键纳入改键；若要：固定脚本哈希/回调审计、适配或专门计划、隔离四轮；否则保持仅别名 |
| 3 | PalboxAnywhere·打开终端 `handle_open_key` | K | `MODS\PalboxAnywhere\Scripts\main.lua:2150,2211-2248`；`PalboxAnywhereConfig.lua:6-17`；`session.log:15-16`、`snapshot.tsv:6`、`UE4SS.log:1290`；main SHA `e726a7…e70ec`、config `b13c81…4fd6`、UI `e02009…1e28` | 已观察 1 行 | **可改键**（direct 名称+配置哈希+快照对账） | 已有基线；新包仍需完整四轮回归，不改其他模组 |
| 4 | PalboxAnywhere·基地选择 `handle_selector_key` | L | `MODS\PalboxAnywhere\Scripts\main.lua:2154,2215-2268`；`config.lua:14-17`；`session.log:15-16`、`snapshot.tsv:5` | 已观察 1 行 | **可改键** | 同上 |
| 5 | RingOfMercyToggle·切换戒指标记 `onKey` | FIVE（键盘 5） | `MODS\RingOfMercyToggle\Scripts\main.lua:9,11,217-227`；SHA `c522ab…34ad2`；`snapshot.tsv:2`；`UE4SS.log:1295-1296` | 已观察 1 行 | **可改键**（`src\register.lua:144-148` 专门匹配；`ui\Catalog.cs:92-97`） | 已有基线；新包回归即可 |
| 6 | RingOfMercyToggle·手柄组合 LB+L3 | LB+L3（轮询） | `MODS\RingOfMercyToggle\Scripts\main.lua:14-20,233-249`：`IsInputKeyDown` 轮询，不经过 `RegisterKeyBind` | 不在该通道 | **仅只读**（`ui\Catalog.cs:96` 轮询行） | 要写支持需轮询适配/上游配置化；当前无配置且非 UE4SS 注册，不建议本批 |
| 7 | ImmersivePalworld·`Toggle First/Third Person` | F5（默认，原生 Player Action） | `MODS\ImmersivePalworld\Scripts\main.lua:7-9,1786-1815,6160-6215,16242-16266,16301-16384`；`UE4SS.log:1310,1339,1352`（注册+attach）；SHA `f313a5…e10f1` | 不在 UE4SS 快照通道 | **仅只读**：作为游戏原生 KeyConfig 行（安装 `Scripts\main.lua:67-103`，`:98-99` 明确只读） | 若 PKM 要写，需先解决与游戏原生 KeyConfig/保存的所有权和重启生效边界；否则保持游戏内改键+PKM只读 |
| 8 | ImmersivePalworld·`Toggle HUD` | F1（默认，原生 Player Action） | `MODS\ImmersivePalworld\Scripts\main.lua:1812-1815,6221-6261,16253-16265,16301-16384`；`UE4SS.log:1311,1339` | 同上 | **仅只读**（原生游戏行） | 同上 |
| 9 | ImmersivePalworld·相机 FOV 调整 | Alt+滚轮（硬编码） | `main.lua:7-10` 声明；`:4504-4522` `IsInputKeyDown(KEY_LALT/RALT)` + `:19584-19597` `JustPressed(KEY_SCROLL_UP/DOWN)` | 不在该通道 | **无 PKM 行 / 硬编码不可改键** | 上游无配置化；要可写须先改 Immersive 自身并提供稳定契约，不建议本批 |
| 10 | SmartPause·退出/关闭菜单键 | ESC | `MODS\SmartPause\Scripts\main.lua:2217-2230` 在 `start()` 内注册；`:2266-2268` Hook 后 `scheduleGameThread(3000,start)`；`config.lua:88,105` 两个测试键关闭；`UE4SS.log:1278-1281` 仅 loaded/waiting，全程无 active | **未观察到（延迟）** | **未建行/不可改键** | 需要进入可玩世界并在 `ServerAcknowledgePossession` 后 ≥3s 刷新快照，确认实际注册与冲突；审批能否覆盖原生 ESC |
| 11 | SmartPause·地图菜单切换键 | M | `main.lua:2225-2227`（同上延迟注册） | 未观察到 | 未建行/不可改键 | 同上；另确认 M 与原生地图键冲突策略 |
| 12 | SmartPause·建造菜单切换键 | B | `main.lua:2228-2230`（同上延迟注册） | 未观察到 | 未建行/不可改键 | 同上；另确认 B 与原生建造键冲突策略 |
| 13 | SmartPause·原生突袭测试/诊断键（**条件关闭，不计入已知 25**） | F8/F9（仅配置开启时） | `main.lua:2231-2253`；`config.lua:88,105` 均 false；`UE4SS.log:1279` 0 setting changed | 未观察到 | 当前不启用/无行 | 若要支持须先由用户启用并取得新哈希/新快照；默认不纳入 |
| 14 | PalSquadAllOut·`ToggleSelected` | Z | live `C:\Users\Admin\AppData\Local\Pal\Saved\Config\Windows\PalSquadAllOut.ini:34`（SHA `fe1d49…548a`）；`MODS\PalSquadAllOut\Scripts\PalSquadAllOut.default.ini:37-48` 为默认模板（不同）；`UE4SS.log:1292-1294,1305-1327`；main SHA `34104c…7cbd` | 无行 | **仅只读**（`ui\Catalog.cs:280-293` 读 live INI；实际蓝图触发未确认） | 需确认实际触发/输入实现（main 为编译字节码，pal_squad/*.lua 仅保护包装）；当前无回调证据，不能写 |
| 15 | PalSquadAllOut·`Slot1` | NumPad1 | 同上 live INI`:35`；默认模板`:38` | 无行 | 仅只读 | 同上 |
| 16 | PalSquadAllOut·`Slot2` | NumPad2 | 同上 live INI`:36`；默认模板`:39` | 无行 | 仅只读 | 同上 |
| 17 | PalSquadAllOut·`Slot3` | NumPad3 | 同上 live INI`:37`；默认模板`:40` | 无行 | 仅只读 | 同上 |
| 18 | PalSquadAllOut·`Slot4` | NumPad4 | 同上 live INI`:38`；默认模板`:41` | 无行 | 仅只读 | 同上 |
| 19 | PalSquadAllOut·`Slot5` | NumPad5 | 同上 live INI`:39`；默认模板`:42` | 无行 | 仅只读 | 同上 |
| 20 | PalSquadAllOut·`DeployAll` | NumPad0 | 同上 live INI`:40`；默认模板`:43`（默认 Shift+Z，live 已改） | 无行 | 仅只读 | 同上 |
| 21 | PalSquadAllOut·`RecallAll` | Decimal | 同上 live INI`:41`；默认模板`:44` | 无行 | 仅只读 | 同上 |
| 22 | PalSquadAllOut·`Regroup` | Add | 同上 live INI`:42`；默认模板`:45` | 无行 | 仅只读 | 同上 |
| 23 | PalSquadAllOut·`Emergency` | Subtract | 同上 live INI`:43`；默认模板`:46` | 无行 | 仅只读 | 同上 |
| 24 | PalSquadAllOut·`ToggleHud` | F11 | 同上 live INI`:44`；默认模板`:47` | 无行 | 仅只读 | 同上 |
| 25 | PalSquadAllOut·`ToggleSettings` | F9 | 同上 live INI`:45`；默认模板`:48` | 无行 | 仅只读 | 同上 |
| 26 | PalSquadAllOut·`ControllerMenuChord`（手柄） | Gamepad_LeftThumbstick | 同上 live INI`:23-28`（`EnableControllerMenu=true` 在 `:27`，字段在 `:28`）；默认模板`:30-31` | 无行 | 仅只读（Pad） | 同上；需手柄输入路径证据 |
| — | ImmersivePalworld·F 手势旁路观察（**不计入动作**） | F 按住（只观测，不消费/不替换原生交互） | `MODS\ImmersivePalworld\Scripts\main.lua:27731-27741` `IsInputKeyDown` | 无 | 非独立可配置动作 | 仅备注，避免误计 |

> PalSquadAllOut 当前 live INI 共 13 个 `[Input]` 字段：`ToggleSelected`、`Slot1..Slot5`、`DeployAll`、`RecallAll`、`Regroup`、`Emergency`、`ToggleHud`、`ToggleSettings`、`ControllerMenuChord`，对应 `PalSquadAllOut.ini:23-45`。上表把 `Slot1..5` 分列，行数 13。其默认模板与 live 不同，不能拿默认模板冒充当前键。

### 3.1 额外非 MODS 模组目录的按键源：Palium（与 25 行对账用）

- `D:\Program Files\Steam\steamapps\common\Palworld\Pal\Binaries\Win64\dsound.dll` 存在，SHA-256 `23b3ea9363b6c05ba8c77ed1d8720f25a605f188754613d2b73c5849fcb2e276`，命中 `ui\Catalog.cs:274-279`；产生 6 条 **仅只读/只轮询** 行：`F5`、`F6`、`F7`、`F8`(Master)、`F9`(Monitoring)、`F10`(Preset)。代码明确“独立 DLL，可能忽略修饰键；当前运行状态未确认”。它不在 `MODS` 模组目录、不在 `mods.txt`，不计入 15 个已启用模组，但计入正式 PKM 的 25 条 native rows；当前未观察到它与快照键的冲突。
- 25 = Ring 2 + Palbox 2 + Palium 6 + PalSquad 13 + 未知观察行 2（AutoPick2、BPModLoaderMod）。其中可改键仅 3（Ring 键盘、Palbox 两键），只读 20（Ring 手柄 1 + Palium 6 + PalSquad 13），仅别名 2。**不要把 25 当可改键数量。**

## 4. AutoPick2 专项审查（只读，不执行 Lua）

### 4.1 版本/哈希/行号与行为

- 安装目录只有 2 个文件，无独立版本号；以下完整哈希标识版本：
  - `MODS\AutoPick2\Scripts\main.lua`（2332 字节）SHA-256 `6b4d5f0cfee0235b8a6af802cb3697194e6813820b20a419c124657a3ed2e76a`。
  - `MODS\AutoPick2\Scripts\config.lua`（490 字节）SHA-256 `2927445ad9c5dc39c28ee166f6668a3b006fdc50a6bdfcc58971398be6af6c52`。
- `main.lua:1` `require "config"`；`:3` DropItem Blueprint CDO 路径；`:5` `CDO_ENABLED=true`；`:7` `INIT=false`；`:10-12` 在 `ServerAcknowledgePossession` Hook 后置 `INIT=true`；`:14-69` `LoopAsync(1000, …)` 每秒在 `INIT` 且对象有效时反复设置 CDO/模板属性：
  - `ReleasePower=0`、`ObtainDelayTime=0.3`；`PlayDestroyFXPlayerRange` 在 `CDO_ENABLED` 时用 `config.AUTO_PICKUP_RADIUS`，否则 160（`:33-42`）。
  - `BP_InteractableSphere_GEN_VARIABLE` 的 `SphereRadius` 在同开/关分支取 `config.AUTO_PICKUP_RADIUS` 或 160，并设 `bIsEnableInteractingTickInClientOnly=false`（`:44-55`）。
  - Mesh BodyInstance `LinearDamping=0`、`MaxAngularVelocity=0.5`（`:57-66`）。
  - `config.lua:4-6` 的 `DELAY_TIME=500`、`DEFAULT_RADIUS=0.5` 在当前 `main.lua` 中**从未引用**；实际用到的是 `AUTO_PICKUP_RADIUS`、`TOGGLE_KEY`、`TOGGLE_MODIFIER`。`TOGGLE_MODIFIER` 可以是声明的 `SHIFT/CONTROL/ALT` 之一（`config.lua:9-12`）。
- **运行时注册形态**：`main.lua:72-74` 顶部无条件同步调用
  `RegisterKeyBind(Key[config.TOGGLE_KEY], { ModifierKey[config.TOGGLE_MODIFIER] }, function() CDO_ENABLED = not CDO_ENABLED end)`。
  即一个键 + 一个修饰键表 + 匿名内联回调（函数起始行号 72，upvalue 为 `CDO_ENABLED`，初值 true）。不是异步注册、不是条件注册，也不是命名回调。切键只翻转 `CDO_ENABLED`（影响之后循环写入的半径字段；其他属性已写入且 `ReleasePower` 等不随开关回退）；状态不持久化，重启回到 true。`config.lua:11-12` 当前值 `L` + `ALT`。`snapshot.tsv:4` 的 `vk=76 (L), mask=262144 (ALT), kind=1, source=AutoPick2` 与之吻合（`ui\Settings.cs:38-41` 的 mask 映射；`src\register.lua:10,18-19` 的 `1<<18`）。
- 测试夹具 `D:\Projects\PalKeyManager-DSH\tests\Mods\AutoPick2\Scripts\main.lua` 和 `config.lua` 与正式安装文件逐字节一致（同 SHA-256）。

### 4.2 它属于哪类缺口

- **正式安装 0.5.2（HEAD `59e838a`）**：属于“**已观察到 UE4SS 注册但 PKM 无专用 direct 计划 → 仅别名未知行**”缺口。证据：正式 `session.log:13-21` 只有 AutoPick2 `start`，没有 `settings AutoPick2 <cfgHash>` 或 `direct AutoPick2 … ToggleAutoPick=ALT+L`；已安装 `dlls\main.dll`（`9cbb…1ba7`）用只读 `strings` 检查无 `AutoPick2/ToggleAutoPick` 相关字符串；已安装 `Scripts\main.lua` 只是 UI 桥（无嵌入式注册包装器）；HEAD 的 `src\adapter.hpp` 无 AutoPick 分支、`ui\Catalog.cs` 无 AutoPick direct 分支。`ui\Catalog.cs:124-143` 把没有 direct 行的观察键归入 `AddUnknown`：`Observation=true`、`Unknown=true`，只能改名不能改键。不能因为 `snapshot.tsv` 出现 AutoPick2 就把它算成可改键。
- 与 `PalboxAnywhere` 的 `L` 不是冲突：AutoPick2 是 `ALT+L`（mask 262144），Palbox 是裸 `L`（mask 0）。若以后改用裸 `L` 或把 Palbox 改成 `ALT+L`，`Row.Overlap`（`ui\Catalog.cs:20-25`）才应报精确同组合冲突。
- **审计时工作树（未提交候选；不等于已安装 0.5.2）**：已出现 AutoPick 适配代码（`src\adapter.hpp:26,136-160,181-190`、`src\direct.hpp` 的 literal/`local _config` parser 扩展、`ui\Catalog.cs:28-31,191-220`、`tests\direct.cpp`/`tests\UI.cs` 新增夹具与拒绝用例）。这只能标为“**待完成/待验证的候选**”，因为未提交、未完整打包安装，且本次只读审计未运行这些测试，正式日志/快照也没有新形态。

### 4.3 当前工作树候选的精确可验证边界

1. **主脚本固定哈希**：`autoPickEntry=6B4D…E76A`（`src\adapter.hpp:26`）；`inspectDirect` 入口 `:181-190` 校验 `Scripts\main.lua` digest 等于固定哈希，再读 `config.lua`；`script` 候选分支 `:229-232` 再校验计划 hash/id/base。主脚本任一字节或更新版本改变 → 计划为空、保持原行为，不会猜测拦截。
2. **配置严格字面量**：`autoPickPlan`（`adapter.hpp:138-160`）要求 `config.lua` 解析后恰为 5 个字段；`DELAY_TIME/DEFAULT_RADIUS/AUTO_PICKUP_RADIUS` 各恰为一个 `#number`；`TOGGLE_KEY/TOGGLE_MODIFIER` 各一个字符串。key 必须非空、≤40 字节、无 `+`、通过 `validChord`（`adapter.hpp:35-50`）；modifier 必须精确为 `CONTROL/ALT/SHIFT`。额外字段、重复字段、变量/表达式、转义/小写键/不支持键、错误 alias 均 fail-closed（`tests\direct.cpp` 新增拒绝断言；未执行）。`config.lua` 作为用户可编辑配置保留大小写（`settings(false)`）。
3. **回调身份**：计划只有一条 `{id="ToggleAutoPick", base=mod+"+"+key, local="", line=72}`（`adapter.hpp:159`）。匿名回调没有局部函数名，运行时 `src\register.lua:128-136` 依赖完整 main 哈希 + `debug.getinfo(fn,"S").linedefined == 72` + 解析回调所在 `main.lua` 源文件 + 依赖主协程和原始 C `RegisterKeyBind` 形态（`:5-9,164-165`）；任一不满足则恢复原入口、原样继续。`register.lua:175-181` 在最后一个请求完成/无 request 时只把目标键（含修饰键时）或 `OFF` 交给原入口，不改回调语义。
4. **启动对账**：工作树 `ui\Catalog.cs:174-222` 仅在 `session.log` 有唯一 `start AutoPick2` + `settings AutoPick2 <当前config哈希>` + `direct AutoPick2 <main哈希> ToggleAutoPick=<原组合>`，且当前两个文件哈希均匹配、snapshot 中该来源的全部键恰好等于 direct 记录（无剩余/重复行）时，才提升为可编辑；否则回退未知只读。即只改磁盘 DLL 但未重装产生新日志也不会解锁（fail-closed）。
5. **只改绑定，不改模组状态/数值**：PKM 只重映射 `ToggleAutoPick` 注册键；不会改 `CDO_ENABLED`、不会改 `TOGGLE_KEY/TOGGLE_MODIFIER` 原文、不改变半径数值或循环；`OFF` 仅使该注册不落到 UE4SS（原回调不执行）。`CDO_ENABLED` 初始 true/不持久化这一语义仍由 AutoPick 自己决定。
6. **非目标/不可验证项**：不会由 PKM 重绑定 `CDO_ENABLED` 以外的行为；不修改 `AUTO_PICKUP_RADIUS`、`DELAY_TIME`、`DEFAULT_RADIUS`；不负责 `LoopAsync` 的 CDO 效果、其他 mod 的键冲突或“旧提示文本仍显示旧键”（UI 仅提示重启，见 `ui\Catalog.cs:239`）。真实游戏内切换后的掉落拾取行为、联机/权限效果仍需实机行为证据，不能由哈希/单元测试代替。

## 5. 正式快照窗口与延迟注册确认

- 机制：`D:\Projects\PalKeyManager-DSH\src\mod.cpp:117-122` 每个模组 `start` 设置 `due=now()+2500`；`:102-115` 的 `tick` 仅在到期或 `native::state==queued` 时调用 `scan()`；`:61-100` 遍历 `UE4SSProgram::get_all_input_events` 写 `snapshot.tsv`，`:99` 记录 `snapshot rows=… us=…`。因此**启动快照窗口为最后启动模组 start 后约 2500 ms**。
- 本次正式证据：
  - `session.log:3` 最早 mod start 时间戳 `18666669`；`:19` `start PalKeyManager` 时间戳 `18666874`；`:21` `snapshot rows=5 us=18` 时间戳 `18669384`。差值：距 PKM start **2510 ms**，距最早 start **2715 ms**；`session.log:20` options bridge ready 之后仅这一条 snapshot 记录。
  - 文件 mtime 2026-12-17 14:03:02（`snapshot.tsv`、`session.log` 均显示），与 UE4SS 日志 14:03:00 加载模组、14:03:02.17 仍在注册脚本 Hook 的时间线一致。
  - `snapshot.tsv` 仅 5 数据行（`:2-6`），无 SmartPause/PalSquad/Immersive/GuildStorageIndex/MapUnlocker/RemoteFastTravel/SmartPalFeeding/SphereRecall/TrueMercy 行。`overrides.pkm` 只有 `7E35…B59D\nPKM2\n`（SHA `50ab…5895`；无用户覆盖），因此本次是默认继承状态。
- 结论口径：**正式 snapshot.tsv 是启动约 2.5s 的一次性窗口结果**；不能把窗口外未出现当成没有注册。尤其：
  - **SmartPause**：`main.lua:2217-2268` 的 `start()` 在 `ServerAcknowledgePossession` Hook 后还要 `scheduleGameThread(3000,start)`（`:2267`），`start()` 内才注册 ESC/M/B；`config.lua:88,105` 两个 F8/F9 条件均 false，日志 `:1279` 明确“0 setting(s) changed from defaults”；正式 `UE4SS.log` 全部 1395 行只有 `:1278-1281` 的 loaded/waiting，无 `active` 或 key registered 行。即使进入世界事件发生于 14:03:02，注册也最早在 14:03:05 以后，晚于本快照，故只能标“未在快照中观察/待运行时确认”。
  - **ImmersivePalworld**：不经过 UE4SS `RegisterKeyBind`；它通过 `InputSettings:AddActionMapping` 写原生 Player Action（`main.lua:6160-6261`），所以即使日志在 14:03:02.616/618 已确认 F5/F1 默认注册（`UE4SS.log:1310-1311`），也不会出现在 `snapshot.tsv` 的 UE4SS 输入通道。后续 `:1339` 等 attach 同样不在快照。
  - 进入游戏后若 UI 触发 `PKM_Request`，`tick` 会再 `scan()`；但若事件集合未变，去重逻辑（`mod.cpp:90-94`）不写文件/不记新 `snapshot rows`。因此只能确认“持久化的 snapshot 内容来自启动窗口且之后未发生内容变化”，不能据此排除未来更晚注册需要更长窗口/新扫描验证。
- 延迟/未观察项清单：SmartPause ESC/M/B（延迟≥3s，未确认）；MapUnlocker（启动日志仅 NotifyOnNewObject，混淆脚本无法静态定论）；PalSquadAllOut 13 条（仅 live INI 声明，蓝图实际触发/输入机制未证实）；Ring 手柄 LB+L3（轮询非注册）；Immersive Alt+wheel（硬编码轮询）；Immersive F 手势（仅旁路观测，不计动作）。

## 6. 禁用目录与其他文件证据

- 禁用目录（`mods.txt : 0`，均实际存在但不得计入启用/冲突）：`CheatManagerEnablerMod`、`ConsoleCommandsMod`、`ConsoleEnablerMod`、`SplitScreenMod`、`LineTraceMod`、`PalScouter`、`PalworldKeymapCenter`、`Keybinds`。其中 `PalScouter`（含配置/UI/C# 管理所支持的 5 个键域）与 `PalworldKeymapCenter`（含 `Scripts/bindings.lua` 等）源码存在但本次未启用，绝不计入当前冲突或可改键分母；`Keybinds` 被 `mods.txt:26-27` 明确标为内置且禁用。
- 无按键动作模组证据：
  - `BPML_GenericFunctions\Scripts\main.lua:29-67` 仅 `RegisterCustomEvent`（`PrintToModLoader`、`ConstructPersistentObject`），无 `RegisterKeyBind`；SHA `df87c3…8d38f`。
  - `GuildStorageIndex\Scripts\settings.lua:2-11` 仅共享开关/超时配置；`Scripts\main.lua` SHA `1f8e33…ffddd` 可读但无键注册；`Scripts\gct_native.dll` SHA `68d706…7d9216`，明文 `strings` 无键盘 API；`GuildStorageIndex\Scripts\gct_native.status.txt:2,7` 为 `state=stopped`、`detail=unsupported_executable_sha256`，正式日志 `:1157-1158` waiting、`:1350` 等重复 waiting。
  - `RemoteFastTravel\Scripts\config.json:1-4` 仅距离开关/阈值；`main.lua:282-285` 仅 LoadMap/Hook，SHA 不必固定但无键盘；正式日志 `:1268-1270` Loaded/disabled。
  - `SmartPalFeeding\Scripts\SmartPalFeeding.ini:5-13` 仅喂食阈值；`FeedingController.lua:49-82` 仅 Hook/Notify；SHA main `10e121…c0fac`；正式日志 `:1271-1277,1303-1304` 表明只挂 `ChangeActionEat`，无键。
  - `SphereRecall\Scripts\main.lua:4327-4340` 仅 `RegisterHook(...TrySphereRecovery...)`；SHA `161326…48d58`；配置 `config.lua:1-11` 无键；正式日志 `:1282-1284` Hook ready。
  - `TrueMercy\Scripts\main.lua:270,317` 仅伤害 Hook；`config.lua:1-15` 仅保护开关；SHA `36bd78…c566f`；正式日志 `:1285-1287`。
  - `MapUnlocker\Scripts\main.lua`：67170 字节、**0 个换行**、单行 VM/重度混淆 Lua（SHA `42a70f…d5223`）；明文中检索 `RegisterKeyBind*/Key.*/ModifierKey.*/GetAsyncKeyState` 等 0 命中，但混淆使“0 命中”不能证明无绑定；正式日志仅 `:1266-1267` 启动 + `NotifyOnNewObject /Script/Pal.PalGameSetting`，无 snapshot 行 → **未知项**，不得写成 0 或无键。
  - `PalSquadAllOut\Scripts\main.lua`（453399 字节，1351 行，SHA `34104c3c…7cbd`）是 `LuaT` 字节码/保护容器；`pal_squad\*.lua` 仅 77–96 字节 `error("protected module … embedded in Scripts/main.lua")` 包装；明文检索无 `RegisterKeyBind`，不能据此确认真实输入实现。配置声明见第 3 节；`ui\Catalog.cs:280-293` 要求启用+`[General] Enabled=true`+上述 main 哈希才添加只读行。正式日志 `:1292-1294,1305-1327` 仅证实 1.6.3 Lua core/BPModLoader Actor 加载，`runtime role changed startup -> unknown`（`:1322`），无按键注册证据。

## 7. 下一批优先级与每个动作的写支持门槛

**建议先做 AutoPick2，而不是其他。** 理由：它是当前唯一“正式快照已观察到 UE4SS 注册、语义/回调/配置依赖清楚、仅 1 个动作、主/配置哈希可固定”的未管理键；工作树已有针对性未提交候选，把它完整验证后可直接将正式覆盖表的仅别名行提升为可改键，收益/风险比最高。建议顺序：

1. **P0 AutoPick2（完成 4.1–4.3 的未提交候选并验证）**
   - 仍缺证据：提交候选并完成全量构建+CTest；在隔离目录做“基线→改键→OFF→恢复”四轮完整重启（核对原回调/`CDO_ENABLED` 行为、快照/日志/指纹、恢复轮=基线）；用完整新包安装（不能单换 DLL）；正式重启后新 `session.log` 必须有唯一 `start AutoPick2`、`settings AutoPick2 <config哈希>`、`direct … ToggleAutoPick=ALT+L`，且新 `snapshot.tsv` 恰好 1 行匹配；然后才能写“正式可改键”。未取得前保持仅别名/不宣称完成。
   - 可验证边界：仅 `ToggleAutoPick` 的 ALT+L 一键，不改变半径/循环/`CDO_ENABLED` 初值；哈希/配置不匹配即 fail-closed。
2. **P1 BPModLoaderMod·INS（先决定政策，再决定是否适配）**
   - 已观察但仅别名；若目标确为“所有模组按键”，它是下一个单动作候选。仍缺：确认用户是否需要改加载器热键、固定脚本哈希 `40d02e6c…` 与回调行/`LoadMods` 语义、针对其多函数脚本的严格计划或专门批处理、隔离四轮；若不想暴露框架键，则明示永久只读/仅别名，不浪费高风险适配。
3. **P1（证据优先）SmartPause ESC/M/B**
   - 先做长窗口/进世界后 ≥ServerAcknowledgePossession+3s 的新鲜运行时采样，确认三键是否实际注册、是否与原生 ESC/M/B 冲突、是否用户需要改键；现无运行时注册证据前不得写支持代码或列可改键。F8/F9 仅在用户启用对应配置后再作为条件项处理。
4. **P2 PalSquadAllOut 13 条**
   - 仍缺真实输入调用链/蓝图触发证据（main 为字节码，包装为保护桩）；先确认 live INI 到实际触发的字段映射和按键语义；在无独立回调/可核验契约前保持配置只读，不做批量“看起来可改”。
5. **P2 ImmersivePalworld F5/F1（可保持游戏原生只读）**
   - 游戏自带 Controls/KeyConfig 页面已可改这两个原生 Player Action；PKM 当前安装的 38 条 game rows 也是只读（`MODS\PalKeyManager\Scripts\main.lua:67-103`）。若坚持由 PKM 可写：先明确与游戏 `SetKeyConfigSettings`/保存/重启的所有权边界、读取用户保存覆盖、冲突和回滚证据；Alt+wheel 与 F 手势是硬编码轮询，若要可写必须改上游模组，不应算入 PKM 适配范围。
6. **P3 Ring 手柄 LB+L3、Palium、MapUnlocker**
   - Ring 手柄是 100ms `IsInputKeyDown` 轮询，非 UE4SS 注册，上游无配置；若要可写需轮询适配器/上游改造及实体手柄验收，否则永久只读。Palium 是独立 `dsound.dll`，可能忽略修饰键且运行状态未确认，先取证再谈。MapUnlocker 是混淆脚本且只有 NotifyOnNewObject 日志，先做只读运行时探针/更长观察，确认是否真的有按键后再排期；当前标未知，不能计入 0。
7. **无动作组**：BPML_GenericFunctions、GuildStorageIndex、RemoteFastTravel、SmartPalFeeding、SphereRecall、TrueMercy 无需改键支持；若上游更新改变哈希/新增输入，重新审计。PalKeyManager 自身不注册全局热键；其 `Shift` 轻按切语言与捕获对话框采样属 UI 交互（`src\native.hpp:131-159`、已安装 `Scripts\main.lua:1016`），不混入模组按键分母。

## 8. 审计时工作树并发状态与限制

- 正式安装 PKM 0.5.2 对应 `proof\native052\package.sha256`，审计时安装文件 mtime 2026-12-17 09:20 左右，未被本次审计改动。`D:\Projects\PalKeyManager-DSH` 审计开始时 `git status --short` 仅见未跟踪 `KUPA-接口研究.md`；17:31 起观察到其他进程正在修改工作树，至 **2026-12-17 17:42:48 +0800** `git status --short` 为：修改 `src\adapter.hpp`、`src\direct.hpp`、`tests\CMakeLists.txt`、`tests\Test-IsolationReview.ps1`、`tests\UI.cs`、`tests\direct.cpp`、`tests\host.cpp`、`ui\Catalog.cs`；未跟踪 `KUPA-接口研究.md`、`tests\Invoke-AutoPick2Isolation.ps1`、`tests\Mods\AutoPick2\`、`tests\Verify-AutoPick2Isolation.ps1`、`tests\autopick-launch.lua`。这些均不是本审计写入，也不视为已提交/已验证。
- 本报告引用的“工作树候选”哈希锁定（17:42:48）：`src\adapter.hpp` `6377fc8c20d7dfb9e56c3ee6798be167ea5da5d0580c2cea1de66597f2ad97ae`；`src\direct.hpp` `f5d6ef4ae37d334d9bc88e71234636b7331ba91640cd41dde75eda3e3e1e3b9b`；`ui\Catalog.cs` `76738e3ee59d4721c9656ead5c0b684b8512705c728b4b86bccd281a48abbeba`；`tests\direct.cpp` `4122c009d4616ed7dd86fa46e0c5dfcd79d32efbb0be198b15c1bb7dca6963c0`；`tests\UI.cs` `b33c1f12e759119d811b86b6c22c615cbc84d774cae4ed99fbad5e125f7f9559`。`src\mod.cpp` `11f5f38d133c046ac82617e8a651b8d9e6f655a1b232df66f99416e7c0a644c4`、`src\register.lua` `91140741fc0d4d3c4c5d742ac33dde9a86071055b63dc0f3a6d9ca7810ad20a4`、`ui\NativeData.cs` `81be48769680d26892fe3b74451763315ef911d977aa81716153b94a53886188`、`ui\Settings.cs` `db84431fd8e5e4e1fa1fcf17cf89df413407f30a1bd6aa205692ab02e13264b7` 未改。
- 限制：未运行任何 `tools\Build.ps1`、CTest、隔离驱动、Lua 执行器或正式游戏；未做改键/禁用/恢复写测试；未打开游戏画面验证。所有“可改键”均指正式代码/既有日志对账结论，不代表本审计实机验收；所有“待确认/未知”均不可在最终覆盖表中升级为已验证。
