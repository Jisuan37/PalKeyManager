# Codex 复审整合报告 · AutoPick2 本轮改动、主对话复核与同名并行对话复核 · 2026-12-17

- 仓库：`D:\Projects\PalKeyManager-DSH` · 分支 `dsh/development`
- 基线：`59e838a`（版本标识 `0.5.2`）
- 当前 HEAD：`1a77545`（含并行对话提交 `ee3e270`、`1a77545`；工作区已跟踪文件干净，仅保留未跟踪的 `KUPA-接口研究.md`）
- 状态：**仅供 Codex 复审；未合并 `main`、未推送、未发布、未重装正式安装**
- 整合来源：
  1. 主对话 2026-12-17 本轮 AutoPick2 实际开发、隔离验证及文档/证据提交（`1533ce9` → `b2d886d`）
  2. 主对话刚才对当前工作树的只读复核结论
  3. 同名并行对话在其提交 `ee3e270` / `1a77545` 中留下的复核与修正结论
  4. 整合时补充发现：无 PKM 独立启动两次实机运行在退出阶段各生成一个 UE4SS 崩溃转储（见第 6 节）

---

## 1. 本轮改动摘要

### 1.1 新增能力与生产代码

新增受限可改键动作：**`AutoPick2 / ToggleAutoPick`**（中文界面名“自动拾取开关”，英文 `Auto-pick toggle`），仅限 Fork 内部候选，正式安装与发布物未动。

- `src/adapter.hpp`
  - 固定 `AutoPick2/Scripts/main.lua` 的 SHA-256 为 `6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A`（2332 字节），入口指纹不匹配即不生成计划并继承原行为。
  - `autoPickPlan()` 严格解析 `config.lua` 的 5 字段字面量：`DELAY_TIME`、`DEFAULT_RADIUS`、`AUTO_PICKUP_RADIUS` 为非负连续整数/小数；`TOGGLE_KEY` 必须为合法单键（保留大小写，不允许 `+`）；`TOGGLE_MODIFIER` 仅 `CONTROL` / `ALT` / `SHIFT`。空修饰、数组/布尔/数值、变量、函数、转义、缺失/额外/重复字段均拒绝并继承。
  - 计划唯一动作 `ToggleAutoPick`，依赖 `main.lua` 第 72 行内联匿名回调（`CDO_ENABLED = not CDO_ENABLED`），`settingsHash` 记录动态配置哈希。
- `src/direct.hpp`
  - `Reader::settings(bool canonical=true, bool extended=false)`：默认 Profile 保持 PalboxAnywhere 原有严格行为；仅 `extended=true`（AutoPick2）接受 `local _config = { ... }; return _config` 形式与数字字面量。
  - 数字解析记录 token 源码偏移，要求数字与小数点连续；`0 . 5`、`1e3`、`-1`、`0x10`、`1.`、`.5` 等拒绝。
- `ui/Catalog.cs`
  - `AddDirect` 为 AutoPick2 增加固定主脚本哈希校验，并按整行锚定检查 `start`、`settings`（当前 `config.lua` 哈希）、`direct`（主脚本哈希、唯一动作 `ToggleAutoPick` 与当前 base）和 `snapshot.tsv` 精确集合；全部匹配才提升为可编辑，否则保持未知只读。
  - 旧覆盖保留并转 `Invalid/Stale`，不自动迁移；`settings` 与既有 `config` 日志检查从 `Contains` 收紧为整行锚定正则。
  - 测试用可选 `Catalog(..., bool? compatible=null)` 注入仅用于单测，无生产调用方使用。
- 既有 `src/register.lua`、`src/mod.cpp` 无需改动；沿用原入口、协程、路径、回调身份与 key/mask 校验，任一不符恢复 `_G.RegisterKeyBind` 并原样转发；`OFF` 仅跳过本次注册，不吞同键其他回调。

### 1.2 测试、夹具与证据

- 新增 `tests/Mods/AutoPick2/Scripts/{main.lua,config.lua}` 逐字节夹具（SHA-256 与正式安装 AutoPick2 一致）。
- 扩展 `tests/direct.cpp`、`tests/UI.cs`、`tests/CMakeLists.txt`、`tests/host.cpp`、`tests/Test-IsolationReview.ps1`。
- 新增 `tests/autopick-launch.lua`、`tests/Invoke-AutoPick2Isolation.ps1`、`tests/Verify-AutoPick2Isolation.ps1`、`tests/Invoke-AutoPick2WithoutPKM.ps1`。
- 轻微调整既有夹具与隔离脚本：
  - 四套 Lua 夹具统一加入“离线已知登录错误单按钮确认”窄允许（当前实现过宽，见第 4 节中-1）。
  - `Invoke-PalScouterIsolation.ps1` 兼容 `nvngx_update` 占用驱动日志。
  - `Verify-{Palbox,PalScouter,Ring}Isolation.ps1` 默认证据目录改指 r4，r3/r2 保留历史。
- 新增证据目录：`proof/dsh-autopick052-r4/`、`proof/dsh-autopick052-nopkm/`、`proof/dsh-palbox052-r4/`、`proof/dsh-palpanel052-r4/`、`proof/dsh-ring052-r4/`。
- 文档更新：`ADAPTERS.md`、`COMPATIBILITY.md`、`DSH-PROGRESS.md`、`TESTS.md`、`MOD-KEY-COVERAGE.md`、`CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md`。

### 1.3 提交清单（`59e838a` → `1a77545`）

| 提交 | 内容 |
|---|---|
| `1533ce9` | AutoPick2 严格计划/解析、Catalog 对账、C++/UI/策略反例、四轮隔离夹具 |
| `fc0edb6` | 离线已知登录提示窄允许、DropItem 只读 `LoadAsset`、驱动帧索引、占用日志兼容 |
| `88ec203` | 既有三套夹具统一离线窄允许、AutoPick2 证据回归扩展（`Test-IsolationReview`） |
| `09feadf` | 保存 AutoPick2 四轮证据、覆盖表、审核报告与文档 |
| `de11c1a` | PalScouter 隔离驱动日志清理兼容 |
| `747a6b5` | 三套代表模组 r4 复跑证据、r4 校验默认、无 PKM 脚本与证据 |
| `b2d886d` | 无 PKM 证据与复跑文档整合 |
| `ee3e270` | 并行对话：修正文档 r4/r3/r2 状态口径并记录自复审结论 |
| `1a77545` | 并行对话：保存最终构建日志 `proof/dsh-autopick052-r4/build-final.log` |

---

## 2. 验证结果摘要

### 2.1 构建与单元/静态回归

- 完整构建日志：[proof/dsh-autopick052-r4/build-final.log](proof/dsh-autopick052-r4/build-final.log)（由 `ee3e270`/`1a77545` 归档）与 [proof/dsh-autopick052-r4/build.log](proof/dsh-autopick052-r4/build.log)。
- `TestUI` 输出：`Native request validation and atomic save OK`、`Unknown labels OK`、`AutoPick2 catalog and permissions OK`、`UI tests passed`。
- **CTest 11/11 通过**（`register_semantics`、`native_entry_guard`、`native_fixture_guard`、`palbox_fixture_guard`、`palscouter_fixture_guard`、`ring_fixture_guard`、`autopick_fixture_guard`、`language_preferences`、`direct_plans`、`settings`、`isolation_review_guards`）。
- `Test-IsolationReview.ps1`：**92 项执行、92 通过、skipped=0**。
- `lab_driver.dll` 重构建哈希 `6ED2D6222F055D00D4258AF107A437A8310E7E4EDFDC7A4151D4681C3296AD35`；仅隔离测试用，未进分发包。

### 2.2 AutoPick2 四轮隔离（`proof/dsh-autopick052-r4`）

环境：独立 lab、独立 UserDir、`pkm-lab-only`、`steam_appid.txt=1623730`、`-NoSteam`、独占锁、每轮完整重启。固定运行来源 `Harness commit=fc0edb6`、`Harness worktree=clean`。

| 阶段 | 驱动候选数（ALT+L, F20, ALT+L, F20） | AutoPick2 snapshot | overrides 保存后 | CDO 窗口稳定值 | 结论 |
|---|---|---|---|---|---|
| 0 基线保存 F20 | `1,0,1,0` | `76:262144` | `PKM2\nAutoPick2 … ToggleAutoPick ALT+L F20 -\n` | `160,160,5000,5000` | 通过 |
| 1 改键生效后保存 OFF | `0,1,0,1` | `131:0` | `PKM2\nAutoPick2 … ToggleAutoPick ALT+L OFF -\n` | `5000,160,160,5000` | 通过 |
| 2 OFF 生效后保存恢复 | `0,0,0,0` | 空 | `PKM2\n` | `5000,5000,5000,5000` | 通过 |
| 3 恢复基线重启 | `1,0,1,0` | `76:262144` | `PKM2\n` | `160,160,5000,5000` | 通过 |

- 每轮 UI 保存回读 `native rows=65 game=38 zh-Hans`；CDO 读取为 `DropItem CDO` 的 `PlayDestroyFXPlayerRange`，测试夹具只读调用一次 `LoadAsset`（生产 PKM 无此调用）。
- 离线 Verify 四阶段通过；`protected_before=448`、`protected_after=448`。
- 4 个 `driver-apickr4-stage*.txt` 因 `nvngx_update` 占用留在忽略 lab，`post-restore.txt` 已上报，不涉及正式目录。

### 2.3 无 PKM 独立启动（`proof/dsh-autopick052-nopkm`）

- 固定运行来源 `Harness commit=747a6b5`、`worktree=clean`，命令 `Invoke-AutoPick2WithoutPKM.ps1 -Tag nopkma5`。
- 存在有效 F20 覆盖时：
  - 有 PKM：候选 `0,1,0,1`、snapshot `131:0`、CDO `5000,160,160,5000`、session 有 `adapter AutoPick2` 与请求行。
  - **更正**：旧无 PKM 运行器在准备/清理阶段创建、删除 AutoPick2 并改写/还原 lab `mods.txt`，并非“未改 lab mods.txt/AutoPick2”；停用 PKM 前的运行虽只改 PKM 目录，但整轮脚本不满足只读边界。功能上无 PKM 时原键 ALT+L 生效、F20 不触发（候选 `1,0,1,0`、CDO `160,160,5000,5000`），且 PKM 目录文件字节/mtime 未变；证据中的 `without-pkm/snapshot.tsv` 是停用后保留的旧副本，不是本轮新快照。
- **但本次整合复核发现**：两次无 PKM 运行退出阶段各产生一个 UE4SS 崩溃转储（见第 6 节），因此“正常退出”声明不成立，此证据需修复后重跑，暂不应作为关闭项。

### 2.4 三套既有代表模组 r4 复跑

| 模组 | 证据目录 | 实际来源提交 | 候选数 | 关键计数 | 保护文件 |
|---|---|---|---|---|---|
| Ring of Mercy Toggle | `proof/dsh-ring052-r4` | `09feadf` | `1,0,0` / `0,1,0` / `0,0,0` / `1,0,0` | snapshot `53:0` / `130:0` / 空 / `53:0` | 448→448 |
| PalScouter | `proof/dsh-palpanel052-r4` | `de11c1a` | `2,0,2,0` / `1,1,1,1` / `1,0,1,0` / `2,0,2,0` | HUD DrawText `574/608/0/506`；snapshot `119:0` / `125:0` / 空 / `119:0` | 448→448 |
| Palbox Anywhere | `proof/dsh-palbox052-r4` | `de11c1a` | `1,0,1,0` / `0,1,1,0` / `0,0,1,0` / `1,0,1,0` | 通知 `2/2/1/2`；snapshot `75:0,76:0` / `76:0,130:0` / `76:0` / `75:0,76:0` | 448→448 |

- 三个离线 Verify 脚本对 r4 四阶段均通过；`Test-IsolationReview` 92 项全过。
- 离线 Verify 默认已指向 r4；r3/r2 保留历史。**注意：当前文档错误地把 Ring r4 也记为 `de11c1a`，其摘要实际为 `09feadf`（见第 5 节）。**

### 2.5 正式安装保护核对

只读哈希与基线一致，未发现正式环境被本轮改动：

- 正式 PKM：`PalKeyManager.exe` `4F07E5C8ECC538ADE140CC4927D65E74661F3F4F8A28D9C788E842DFE44CB767`；`dlls\main.dll` `9CBBFDF2C50360DE40050E6C874A1D4E9A1AE0F3CBA6D9F5FDD928FD9DD51BA7`；`Scripts\main.lua` `078F5B82C4CEB40E1C07A11E332DD7447E77BF3C25F0238D0B7E439B75D28D79`；`owner.id` `2DBB3969BD4B0C9FD9D4D5A86E24DEA37BD67C92801D3230DF738C7E944432A5`。
- 正式用户配置：`overrides.pkm` `50AB59D6…895B`（70 B）、`language.txt`/`culture.txt` `730D4D98…87F67`；正式 `mods.txt` `9F255EF2…7387`。
- 正式 AutoPick2：`main.lua` `6B4D5F0C…2E76A`、`config.lua` `2927445A…6C52`，均未变。

---

## 3. 主对话刚才复核结论

复核时间：本轮完成后、当前 HEAD 前段；只读复核，未改动文件。总体判定：**生产代码未发现阻断性误接管漏洞；但验证器与证据/文档存在 1 项中等、若干低等问题，建议先修正再作为最终归档验收。**

### 3.1 【中】隔离夹具离线弹窗“窄允许”仍可能确认非预期弹窗

- 位置：[tests/autopick-launch.lua](tests/autopick-launch.lua#L324-L366)，另三套夹具同构。
- 规则对 `titleKnownPatterns` 做**子串**匹配（如 `ConnectLoginNoEAS`、`网络错误发生`、`AutoLogin failed...`）；左右按钮都可见时，只检查左按钮为 `OK`/`确定`/`确认`，不检查右按钮，不要求完整错误文案。
- 若出现“含已知错误标记 + 额外操作语句、无问号、左按钮 OK”的非预期双按钮确认框，仍会被 `OnShortcutConfirm()` 自动确认。
- 当前 [Test-IsolationReview.ps1](tests/Test-IsolationReview.ps1#L186-L212) 只覆盖“精确已知文本 + 左 OK/右 否”，缺少上述反例；[CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md](CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md#L55) 写成“命中已知错误全文”，与实际不符。
- 建议：改为完整错误文案/完整错误码白名单，要求右按钮为取消/否/关闭，并补 mock 反例。仅影响隔离夹具，不影响生产包。

### 3.2 【低】Ring r4 证据来源被文档误记

- [proof/dsh-ring052-r4/summary.txt](proof/dsh-ring052-r4/summary.txt#L12) 实际为 `Harness commit=09feadf48ac5c6001c18e63481a77e42e510e6a3`。
- [COMPATIBILITY.md](COMPATIBILITY.md#L10)、[TESTS.md](TESTS.md#L3)、[TESTS.md](TESTS.md#L26)、[DSH-PROGRESS.md](DSH-PROGRESS.md#L15)、[CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md](CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md#L59) 均把三套统一写作 `de11c1a` 复跑。
- 实际只有 Palbox/PalScouter 是 `de11c1a`；建议改为 Ring `09feadf`，或重跑 Ring 后统一。

### 3.3 【低】Catalog 未强制 AutoPick2 `settings` 行唯一

- [ui/Catalog.cs](ui/Catalog.cs#L194) 使用 `Regex.IsMatch` 只检查存在整行匹配的 `settings AutoPick2 <当前 config 哈希>`，未检查匹配次数为 1。
- `start`/`direct` 与精确 snapshot 已检查唯一，现实日志难以触发绕过；但与文档“唯一 `settings` 对账”的表述不一致。
- 建议：改用 `Regex.Matches(...).Count == 1`，补重复 settings 行的 UI 拒绝用例。

### 3.4 【低】离线验证器允许结果字段缺失、阈值与 Invoke 不一致、文档计数有误

- [Verify-AutoPick2Isolation.ps1](tests/Verify-AutoPick2Isolation.ps1#L115-L119)、[L215-L217](tests/Verify-AutoPick2Isolation.ps1#L210-L218)：`cdo_samples`、`cdo_final`、`dismissed_login_dialogs` 仅存在时校验；缺失或 `dismissed_login_dialogs` 不等于 `4` 仍可能通过。
- [Invoke-AutoPick2Isolation.ps1](tests/Invoke-AutoPick2Isolation.ps1#L455) 接受 `native rows >= 64`，而 [Verify-AutoPick2Isolation.ps1](tests/Verify-AutoPick2Isolation.ps1#L149) 要求精确 `65`，运行/离线门槛不一致。
- [TESTS.md](TESTS.md#L8) 写“含 AutoPick2 的 14 项证据变异拒绝”，实际 `Test-IsolationReview.ps1` 为 15 项通用探针 + 6 项 AutoPick 专属探针 = **21 项拒绝**（另有基线正例），总 92 项。
- 建议：结果字段必填并严格比对，统一 `native rows=65`，修正文档计数并补变异反例。

### 3.5 【低】无 PKM 证据目录可读性不足

- `proof/dsh-autopick052-nopkm/without-pkm/session.log`、`snapshot.tsv` 与 `with-pkm` 对应文件逐字节相同（均为 `3100d15e…`、`f4f80e93…`）；`summary.txt` 同时写 `snapshot=none`，容易误读为无 PKM 运行产生了这些文件。
- 实际含义是“无 PKM 运行未改动这些文件”，建议增加 README/哈希-mtime 对比说明，或明确标注为“未变化副本”。

### 3.6 【低】当前 HEAD 新提交未进入进度索引清单

- 当前 HEAD `1a77545` 含 `ee3e270`、`1a77545`，但 [DSH-PROGRESS.md](DSH-PROGRESS.md#L8) 的“本轮提交”清单止于 `747a6b5`；[TESTS.md](TESTS.md#L8) 仍主要引用 `build.log`，未提及 `build-final.log`。
- 建议补入当前 HEAD 与最终构建日志引用。

---

## 4. 同名并行对话复核结论（来自提交 `ee3e270` / `1a77545`）

并行同名对话未在本报告外留下独立文件；其结论记录于提交 `ee3e270`（`复审修正文档状态口径并记录自复审结论`，见 `CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md` 第 7 节）与 `1a77545`（`保存复审后完整构建日志`）：

1. **文档状态口径修正（已落地）**：确认并修正 `TESTS.md` 顶部仍写“r3 当前 / r2 历史 / 10 项 CTest”、`COMPATIBILITY.md` 三套模组行仅列 r3、`DSH-PROGRESS.md` 修改文件清单漏列 r4 证据与无 PKM 脚本的问题；统一为“r4 当前，r3/r2 历史”，补齐 `Invoke-AutoPick2WithoutPKM.ps1`、各 r4 证据目录与默认校验说明。
2. **干净归档可复现性（通过）**：对 `b2d886d` 执行 `git archive HEAD` 解出到隔离目录检查：
   - `tests/Mods/AutoPick2/Scripts/main.lua` 为 LF，SHA-256 仍为 `6B4D…E76A`；`config.lua` 仍为 `292744…6C52`，未因 `.gitattributes` EOL 规范化改变夹具哈希；
   - 将全部证明文件按 LF 规范化后运行 `Test-IsolationReview.ps1 -Root <clean-archive> -Logic build\tests\logic.exe`，**92 项全部通过**，确认校验不依赖工作区 CRLF 或未跟踪文件。
3. **既有 `PreviousRequest` 说明（未扩大权限）**：确认共享 `PreviousRequest` 仍为既有未锚定日志匹配（Direct/Palbox/Ring 共用）；在不匹配时不会授予写权限：错请求使 `AddDirect` 的精确集合对账失败，`OFF` 仅在确实无该键注册的 snapshot 上成立，且 `Actual==""` 时 `Mode` 仍只读，`script()` 还要复核 hash/id/base 与运行时 key/mask。并行对话选择不修改该共享机制以避免扩大回归面，列为后续统一加固项。
4. **最终构建日志（已归档）**：在修正文档后从干净提交重跑完整 `tools/Build.ps1` 与 CTest，结果与日志保存在 `proof/dsh-autopick052-r4/build-final.log`（11/11 通过）；生产源码与正式安装无改动。

**整合评价**：并行对话的复核覆盖了文档状态、干净归档可复现性与共享日志限制，并认为核心实现及正式安装保护通过；其修复未覆盖第 3 节的弹窗规则、Ring 来源、Catalog 唯一性、验证器必填字段/阈值计数等问题，也未发现第 6 节的无 PKM 退出崩溃转储。两份复核应合并看待：**核心代码通过；证据与验证器仍有未关闭项。**

---

## 5. 整合补充发现：无 PKM 运行退出阶段产生 UE4SS 崩溃转储

这是本轮主对话复核之后、为整合报告检查仓库/证据时新发现的问题，未在之前两份报告中提出：

- 文件位置（忽略 lab，不在 `proof` 中）：
  - `LocalSessions\2026-12-17\work\lab\game\Mods\NativeMods\UE4SS\crash_2026_12_17_18_44_36.2799747.dmp`（70,264,723 字节）
  - `LocalSessions\2026-12-17\work\lab\game\Mods\NativeMods\UE4SS\crash_2026_12_17_18_47_26.5640545.dmp`（70,294,041 字节）
- 时间线：两个转储分别紧随 `without-pkm` 两次运行（`nopkma4`、`nopkma5`）的 `Event loop end` 之后（日志最后写入 `18:44:35.926` / `18:47:26.391`，转储时间 `18:44:36.28` / `18:47:26.56`）。同批 `with-pkm` 运行及四轮 AutoPick2 运行未见对应转储。
- 最小转储头解析（更正）：
  - 两个转储异常码均为 `0xC0000005`（ACCESS_VIOLATION）；nopkma4 异常地址 `0x7FFF5EC2B1B2`（`UE4SS.dll` 基址 `0x7FFF5E120000`），nopkma5 `0x7FFF5F24B1B2`（基址 `0x7FFF5E740000`）；**两者偏移均为 `0xB0B1B2`**（旧整合报告写 `0x10B1B2` 有误；绝对地址因进程不同而不同）。
  - 所属模块均为 lab 内 `UE4SS.dll`。
  - 崩溃转储由 UE4SS 的 `CrashDumper` 在未处理异常时生成（`vendor/RE-UE4SS/UE4SS/src/CrashDumper.cpp:29,47`）。
- 现有 `Invoke-AutoPick2WithoutPKM.ps1` 只检查进程 `ExitCode`，未检查新生成的 `crash_*.dmp`；PowerShell 观测到的退出码为 0，因此脚本仍写入 `Run without PKM passed` 与 `restore=verified`。`proof/dsh-autopick052-nopkm/` 中没有该转储（留在忽略 lab），也未记录该异常。
- 影响：
  1. “无 PKM 独立启动”的**功能结果**（无 PKM 时原键 ALT+L 仍触发、F20 不触发、PKM 文件未被写入）仍有运行日志与 CDO 证据；
  2. 但“正常退出”结论不成立，且不能排除缺少 PKM 与退出阶段 UE4SS.dll 异常相关（也可能由并行加载的其他 mod/测试夹具触发，根因尚未做禁用对照与复现归因）；
  3. 这是验证器漏判：`ExitCode==0` 不能替代无崩溃转储检查，故 `proof/dsh-autopick052-nopkm` 不应被视为完整验收证据。
- 建议：先在隔离副本中复现并对“无 PKM / 有 PKM / 仅最小模组集”做对照，定位是否由缺少 PKM 引起；在 `Invoke-AutoPick2WithoutPKM.ps1` 中对运行前后 `crash_*.dmp` 做存在性/新增断言并记录，修复后重跑并更新证据；在此之前把“停用 PKM 后正常退出恢复”标为**未关闭/待复现归因**。

---

## 6. 综合判定与给 Codex 的复审建议

### 6.1 判定

- **生产代码层面：通过静态与离线复核，未发现阻断性误接管、错绑、部分生效或既有能力回归。** 固定哈希、严格字面量配置、运行时 key/mask/行号校验、失败恢复原入口、Catalog 精确对账与旧覆盖保留逻辑目前成立。
- **验证/证据层面：不建议直接标记最终归档验收通过。** 至少有以下未关闭项：
  1. 隔离夹具离线弹窗允许过宽（中）；
  2. 无 PKM 运行退出阶段 UE4SS 崩溃转储 + 运行器漏判（高优先级验证缺陷；产品归因待复现）；
  3. Catalog `settings` 行唯一性未强制（低）；
  4. Verify 结果必填字段、Invoke/Verify `native rows` 阈值不一致、文档 14 项/21 项计数错误（低）；
  5. Ring r4 来源文档误记（低）；
  6. 无 PKM 证据目录可读性、当前 HEAD 提交与 `build-final.log` 未进入进度清单（低）。

### 6.2 建议修复顺序（均可作为下一轮独立小增量）

1. 收紧四套 Lua 夹具的 `knownLoginDialog`：改为完整错误文案/错误码白名单，要求右按钮为取消/否/关闭；在 `Test-IsolationReview.ps1` 补“已知标记 + 额外操作语句，无问号”和“右按钮为确认/是”的反例，确认数必须为 0。
2. 在 `Invoke-AutoPick2WithoutPKM.ps1` 中加入 `crash_*.dmp` 新增检查与归因对照；修复/复现无 PKM 退出异常后重跑 `nopkma*`，重归档 `proof/dsh-autopick052-nopkm` 或如实退回“未验证”。
3. `ui/Catalog.cs` 的 AutoPick2 `settings` 检查改为精确匹配次数 1，并在 UI 测试添加重复 settings 反例。
4. `Verify-AutoPick2Isolation.ps1` 强制 `stage`、`dismissed_login_dialogs`、`cdo_samples`、`cdo_final` 必填且匹配期望值；Invoke 与 Verify 的 `native rows` 阈值统一为 65；在 `Test-IsolationReview` 添缺失字段/错计数反例。
5. 修正 Ring r4 来源记为 `09feadf`（或重跑统一到新提交）；更新 `TESTS.md` 的 AutoPick2 变异计数为 21（或删除子计数，统一引用 92 项）；在无 PKM 证据目录加“未变化副本”说明。
6. 更新 `DSH-PROGRESS.md` 提交清单加入 `ee3e270`、`1a77545` 与本整合报告提交；补 `build-final.log` 引用。
7. 完成上述修复后重新跑 `tools/Build.ps1`、TestUI、CTest、`Test-IsolationReview` 与受影响隔离验证，再由 Codex 复审决定合并/发布。

### 6.3 可复现验证命令与证据入口

```powershell
# 完整构建 + CTest
pwsh -NoProfile -Command '& "./tools/Build.ps1" -UE4SS "D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\UE4SS.dll"'

# 离线证据复核（只读）
pwsh -NoProfile -File tests/Verify-AutoPick2Isolation.ps1 -Proof D:\Projects\PalKeyManager-DSH\proof\dsh-autopick052-r4
pwsh -NoProfile -File tests/Verify-PalboxIsolation.ps1 -Proof D:\Projects\PalKeyManager-DSH\proof\dsh-palbox052-r4
pwsh -NoProfile -File tests/Verify-PalScouterIsolation.ps1 -Proof D:\Projects\PalKeyManager-DSH\proof\dsh-palpanel052-r4
pwsh -NoProfile -File tests/Verify-RingIsolation.ps1 -Proof D:\Projects\PalKeyManager-DSH\proof\dsh-ring052-r4
pwsh -NoProfile -File tests/Test-IsolationReview.ps1 -Root D:\Projects\PalKeyManager-DSH -Logic D:\Projects\PalKeyManager-DSH\build\tests\logic.exe
```

- 关键证据：`proof/dsh-autopick052-r4/`（AutoPick2 四轮、`build-final.log`、`summary.txt`、`post-restore.txt`）、`proof/dsh-autopick052-nopkm/`（无 PKM 两次运行，但有第 5 节退出崩溃转储缺口）、`proof/dsh-{palbox,palpanel,ring}052-r4/`。
- 未验证边界（与前文一致）：正式安装未重装本轮包；实体键鼠/手柄/Steam Input、真实掉落拾取、多人/权限、正式环境完整模组组合、运行中热切换、SHIFT/CONTROL 改键的隔离四轮未验证；其余模组仍按 `MOD-KEY-COVERAGE.md` 保持只读/未知，不因本轮适配自动升级。
