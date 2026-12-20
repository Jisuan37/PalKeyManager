# Codex 审查报告 · AutoPick2 严格适配与四轮隔离验证 · 2026-12-17

- 仓库/分支：`D:\Projects\PalKeyManager-DSH` · `dsh/development`（Fork，仅本地提交；未合并 main、未推送、未发布）
- 交接基线：`59e838a`（版本标识仍 `0.5.2`）
- 本轮提交：
  - `1533ce9`：AutoPick2 严格配置键适配、Catalog 对账、单测/UI 反例与四轮隔离夹具
  - `fc0edb6`：隔离夹具离线已知登录提示窄允许、DropItem 只读加载、驱动帧索引与占用日志处理
  - `88ec203`：既有三套夹具统一离线提示窄允许、AutoPick2 证据变异回归（`Test-IsolationReview` 92 项）
  - `de11c1a`：PalScouter 隔离脚本对 `nvngx_update` 占用驱动日志的清理兼容
  - `747a6b5`：既有三套代表模组 r4 复跑证据、`Verify-*` 默认指向 r4、无 PKM 独立启动脚本
  - 本报告与 `proof/dsh-autopick052-r4`、文档、覆盖表随后的证据提交（以 `git log` 为准）
- 审查入口：本报告、[DSH-PROGRESS.md](DSH-PROGRESS.md)、[TESTS.md](TESTS.md)、[MOD-KEY-COVERAGE.md](MOD-KEY-COVERAGE.md)、[ADAPTERS.md](ADAPTERS.md)、[COMPATIBILITY.md](COMPATIBILITY.md)

## 1. 结论摘要

**本轮新增 1 个可独立审核的受限可改键动作：`AutoPick2/ToggleAutoPick`。**
它来自本机已启用且在正式启动快照中真实观察到的 `AutoPick2`（`ALT+L`），之前 PKM 只能作为未知按键仅别名。实现只改 PKM 仓库内源码/测试/文档：固定 `main.lua` 完整哈希、严格解析 `config.lua` 5 字段字面量、以匿名回调行号 72 和实际 key/mask 做运行时身份校验，失败立即恢复原入口继承；不改 AutoPick2 文件、不改正式 `mods.txt`、不写共享/其他模组目录、不加载第三方脚本、不改留游戏或正式安装。**本轮未合并、未发布、未重装正式环境。**

完整 `tools/Build.ps1` 与 CTest **11/11** 通过；`TestUI` 的 `AutoPick2 catalog and permissions OK` 通过；`Test-IsolationReview.ps1` **92 项**守卫/变异拒绝通过；隔离四轮完整重启验证通过，受保护文件 **448→448，变化 0**；离线 `Verify-AutoPick2Isolation.ps1` 通过。

## 2. 核心实现与安全边界

### 2.1 固定来源与配置契约（`src/adapter.hpp`, `src/direct.hpp`）

- 仅当 `AutoPick2/Scripts/main.lua` 的 SHA-256 精确为 `6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A`（2332 字节）时生成计划；主脚本任一字节/版本变更直接返回空计划并继承。
- `Scripts/config.lua` ≤16384 字节，严格字面量读取：仅接受 `return { ... }` 或 AutoPick2 专用 `local _config = { ... }; return _config`，恰好 5 个字段；`DELAY_TIME`、`DEFAULT_RADIUS`、`AUTO_PICKUP_RADIUS` 必须是连续书写的非负整数/小数（`0 . 5`、`1e3`、`-1`、`0x10`、`1.`、`.5` 等拒绝）；`TOGGLE_KEY` 为非空单键名且通过已有 `validChord`（大小写保留，`UP_ARROW`/`NUM_ONE`/`LEFT_MOUSE_BUTTON` 等合法）；`TOGGLE_MODIFIER` 仅 `CONTROL`/`ALT`/`SHIFT`。空修饰键、`CTRL`、小写、数组/表/布尔/数值、缺字段/重复/额外字段、变量、函数、转义、`load`/`require` 全部拒绝并继承。
- 数字/wrapper 放宽仅作用于 AutoPick2 的解析 profile；PalboxAnywhere 使用原有严格默认 profile，`local` wrapper 与 numeric 继续拒绝（已有回归）。
- 计划唯一动作：`ToggleAutoPick`，base=`<MOD>+<KEY>`，局部符号为空，`line=72`；配置哈希动态记入 `session.log`（`settings AutoPick2 <HASH>`）。

### 2.2 运行时包装与回退（`src/adapter.hpp` `script()` + 既有 `src/register.lua`）

- 仅存在 AutoPick2 显式覆盖请求（非 `=`）且覆盖的 `hash`（返修后绑定 `main+config` 依赖哈希，旧记录不自动迁移）、`id`、`from/base` 与当前计划完全一致时生成 wrapper；否则不注入并沿用原行为。
- 既有 `register.lua` 校验原始 C `RegisterKeyBind`、主协程、主脚本路径；AutoPick2 额外依赖回调闭包身份（唯一布尔上值 `CDO_ENABLED`），并与实际传入 key、修饰表 bitmask 与计划比对；行号仅作辅助，不再等同回调身份。任一不符时恢复 `_G.RegisterKeyBind=original`、记录 `unmatched registration, inherited`、原样调用原入口；首次不匹配后不再补接管。
- 命中时仅对本次回调重映射键/修饰表；`OFF` 只跳过本次注册。不吞掉同键其它回调，不改回调体、`CDO_ENABLED` 初值、半径、循环或配置原文，不热卸载。

### 2.3 发现、权限与保存（`ui/Catalog.cs` 等）

- `AddDirect` 仅在 `AutoPick2` 启用、`session.log` 有整行锚定的唯一 `start AutoPick2`、整行锚定的 `settings AutoPick2 <当前config.lua哈希>`、整行锚定的 `direct AutoPick2 <固定main哈希> ToggleAutoPick=<base>`、当前 main/config 哈希匹配、且 `snapshot.tsv` 中来源 `AutoPick2` 的全部键（含重复/额外/错修饰键行）精确等于该唯一动作时，才提升为可编辑；否则保持未知只读。
- 对抗复审发现的子串绕过已修复：`settings` 与 `config` 检查由 `Contains` 改为 `^\d+ settings ...\r?$` / `^\d+ config ...\r?$` 整行锚定；新增诱饵日志反例（兄弟目录名含 `settings AutoPick2 <hash>` 不通过）。
- 旧记录保留：原键/脚本哈希/配置变化时旧 `overrides.pkm` 仍保留并显示 `Invalid/Stale`，不自动迁移；测试覆盖配置漂移后 `Catalog.Commit()` 不删除旧覆盖、`Target/Alias` 保持。保存仍走 PKM2/PKM1、校验和、原子替换、后台独立读回与原生 `script()` 二次校验。

## 3. 测试与验证结果

### 3.1 构建与单元/静态回归

- 历史完整构建日志见 [proof/dsh-autopick052-r4/build.log](proof/dsh-autopick052-r4/build.log)（`fc0edb6`）与修正文档后归档的 [proof/dsh-autopick052-r4/build-final.log](proof/dsh-autopick052-r4/build-final.log)（`ee3e270`/`1a77545`）；均为旧实现历史结果，不是本轮返修补丁的构建日志。
- 提交 `88ec203` 更新 `Test-IsolationReview.ps1` 后手动重跑：历史 **92 项**通过；其中 AutoPick2 专属实为 **21 项拒绝探针**（旧文“14 项”错误）。旧弹窗规则只做子串匹配且未检查右按钮，历史 mock 不能证明完整文案/允许按钮组合；返修已改为完整已知错误 + 允许按钮组合（左 OK/确定/确认、右否/取消/关闭/No/Cancel/Close），并补正文变化与右按钮变化反例。
- `tests/direct.cpp` 覆盖严格配置正反例（合法键/修饰键、空/非法/数组/布尔/数值字段、数字空白/指数/负号/十六进制等）、无请求/错源/错动作/错 base/错 hash、运行期改键 F20、SHIFT+F20、OFF、错键、空修饰表、同源错行、异源回调和实际继承均入原入口。测试使用自动构建的 Lua VM + 真实夹具 `tests/Mods/AutoPick2/Scripts/main.lua`（与安装件逐字节一致）。
- 完整构建后（`fc0edb6`）另重建隔离 `lab_driver.dll`，SHA-256 `6ED2D6222F055D00D4258AF107A437A8310E7E4EDFDC7A4151D4681C3296AD35`，仅用于隔离验收，不进入发布包（[build-driver.log](proof/dsh-autopick052-r4/build-driver.log)）。

### 3.2 AutoPick2 四轮隔离实机

- 环境：独立 `LocalSessions\2026-12-17\work\lab`，独立 `profile` UserDir、`pkm-lab-only`、`steam_appid.txt=1623730`、`-NoSteam`；`Steam` 运行且 `RunningAppID=0`、无其它游戏/PKM 进程；独占 `work\lab.lock`；每次正常退出；不启动正式游戏。
- 运行：`Invoke-AutoPick2Isolation.ps1 -Tag apickr4 -TimeoutSeconds 180`，固定提交 `fc0edb6`、`Harness worktree=clean`（完整摘要见 [summary.txt](proof/dsh-autopick052-r4/summary.txt)）。结果为基线与恢复轮恢复原行为、禁用轮无该动作、改键轮只由新键触发；详见 [TESTS.md](TESTS.md)。
- 关键结果（历史）：四轮候选数（同键注册候选数，非执行次数）`1,0,1,0` → `0,1,0,1` → `0,0,0,0` → `1,0,1,0`；snapshot `76:262144` → `131:0` → 空 → `76:262144`；overrides/ CDO/UI 回读见 `proof`；每轮 `dismissed_login_dialogs=4` 与当时日志一致，但旧规则并非“完整错误全文 + 右按钮约束”，返修已收紧并允许在线 0 次，不固定为 4。
- 还原（历史更正）：`protected_before=448`/`protected_after=448` 仅证明最终相同；**旧运行器实际在准备与清理阶段复制/删除/还原了 lab AutoPick2，并插入/还原了 lab `mods.txt`**（r4 摘要 `preexisting=False`，lab mods.txt 哈希 `902ACA50…E366A` → `977D34C6…E6CC0`）。返修已删除全部上述写入/删除/还原路径，改为只接受既有、启用、来源与指纹匹配的预置样本，缺失/冲突/禁用时在写入前退出。
- 离线重验：`Verify-AutoPick2Isolation.ps1 -Proof proof/dsh-autopick052-r4` 四阶段通过；`Test-IsolationReview.ps1` 92 项通过。
- **存在有效覆盖时缺少 PKM 的独立启动**：`Invoke-AutoPick2WithoutPKM.ps1 -Tag nopkma5`（固定 `747a6b5`，`proof/dsh-autopick052-nopkm`）功能上原键 ALT+L 生效、F20 不触发，PKM 文件字节/mtime 未变；**但两次 `without-pkm` 退出阶段各产生 UE4SS 崩溃转储（`0xC0000005`，`UE4SS.dll+0xB0B1B2`），旧脚本仅看退出码而写“通过”。原键回调有证据，退出验收失败、根因未定，不得归因 PKM/AutoPick2/UE4SS 任一。且旧脚本同样创建/删除 AutoPick2 并改写/还原 `mods.txt`；旧 `without-pkm/snapshot.tsv` 是保留旧文件副本而非本轮新快照。**
- **既有三套代表模组复跑**：Ring 实际提交 `09feadf`/clean（`proof/dsh-ring052-r4`），PalScouter / Palbox 实际提交 `de11c1a`/clean（`proof/dsh-palpanel052-r4`、`proof/dsh-palbox052-r4`）；旧文误把三套统一记作 `de11c1a` 已更正。三套历史四轮通过与保护 448→448 记录保留为历史证据。

## 4. 第三方写入、部分生效与停用恢复

- **第三方/正式环境写入（更正）**：正式目录仅只读核对哈希；**但隔离 lab 运行器确实写入/删除/还原了第三方 AutoPick2 目录与 `mods.txt`**，违反任务“隔离副本同样适用”的只读边界，不能用最终哈希相同证明无写入。返修删除这些路径并改预置样本校验。
- **部分生效**：四轮中每轮均由单次完整重启生效；阶段间无热改写；`OFF` 轮按键候选数全 0、CDO 恒定 5000；改键轮旧键不触发（窗口内 CDO 保持/无新动作）、新键触发（CDO 变化）；失败继承反例（错键/错修饰/错行/异源/配置变更）均在单元/模拟路径验证原入口收到原参数且不改写。未观察到部分生效。
- **停用 PKM 后恢复（更正）**：功能回调证据存在；但无 PKM 两次退出出现 UE4SS 崩溃转储，退出稳定性未关闭、根因未定，旧运行器也未检查转储与严格结束日志，故不得写成“正常退出通过”，待合规环境复测。

## 5. 未验证项 / 已知限制

1. 正式安装尚未重装本轮 Fork 包；未合并 `main`、未推送、未发布。合并/发布前需 Codex 审核并按发布流程另行做完整安装核对。
2. 未验证实体键鼠/实体手柄/Steam Input 输入；隔离驱动仅使用 `Win32AsyncInputSource` 合成键态。未验证真实掉落物拾取效果、多人/权限、运行中热切换、正式环境完整模组组合；隔离夹具为只读 CDO 观测在进程内调用过一次 `LoadAsset` 加载 DropItem 资源，生产 PKM 不含该调用。
3. 隔离四轮使用默认配置 `ALT+L` → 改 `F20`；未对 `TOGGLE_MODIFIER=SHIFT/CONTROL` 或其它合法 Key 的隔离四轮逐一重跑（仅以严格解析/脚本反例覆盖合法字符集和键位；配置改键后的旧覆盖失效由阶段2/3与 UI 单元覆盖）。
4. 其余已启用模组（BPModLoaderMod INS、SmartPause 延迟 ESC/M/B、PalSquadAllOut 13 条、Immersive 原生动作、Ring 手柄、Palium、MapUnlocker 等）按 [MOD-KEY-COVERAGE.md](MOD-KEY-COVERAGE.md) 保持只读/未知/待确认，不在本轮可改键数量中。
5. 隔离环境 `nvngx_update` 会短暂占用 lab driver 日志，不能删除；已按项目既有口径保留在忽略 lab 并在 `post-restore.txt` 如实列出，不影响保护清单与还原核验。

## 6. 建议审查重点

1. `src/adapter.hpp`/`src/direct.hpp` 的 AutoPick2 固定哈希、5 字段 schema、数字连续性、仅 AutoPick Profile 放宽，是否接受该边界与文档。
2. `ui/Catalog.cs` 的整行锚定 `settings`/`config` 与 AutoPick2 唯一动作/精确 snapshot 对账、配置漂移时旧覆盖保留逻辑。
3. 隔离 harness 离线弹窗窄允许策略（已知错误全文、无问号、左按钮必须明确 OK/确定/确认；未知/询问/其它双按钮仍拒绝）及 mock 回归是否满足安全审查。
4. 上述 AutoPick2 四轮、无 PKM 独立启动与三套既有代表模组 r4 复跑均已完成；当前请把本轮视为**待 Codex 复审的受限增量**，正式安装/发布仍需另行批准。

## 7. 本轮自复审记录（2026-12-17）

1. **文档口径一致性（已修正）**：复审发现 `TESTS.md` 顶部仍写“r3 当前 / Verify 默认 r3 / 10 项 CTest”，`COMPATIBILITY.md` 三套既有模组行仍只列 r3，`DSH-PROGRESS.md` 修改文件表漏列 r4 证据与无 PKM 脚本。已统一改为 r4 当前、r3/r2 历史，并补齐 `Invoke-AutoPick2WithoutPKM.ps1`、四个 r4 证据目录及默认校验说明；修正后重新构建/校验。
2. **干净归档可复现性（通过）**：对 `b2d886d` 执行 `git archive HEAD` 解出到隔离目录后检查：
   - `tests/Mods/AutoPick2/Scripts/main.lua` 为 LF、SHA-256 仍为 `6B4D…E76A`（`config.lua` 仍为 `292744…6C52`），不存在 `.gitattributes eol=lf` 改变夹具哈希的问题；
   - 以 LF 规范化的全部证明文件运行 `Test-IsolationReview.ps1 -Root <clean-archive> -Logic build\tests\logic.exe`，**92 项全部通过**，说明校验不依赖工作区 CRLF 或未跟踪文件。
3. **既有 `PreviousRequest` 说明（共享历史限制，未扩大权限）**：它仍是既有未锚定日志匹配（direct/Palbox/Ring 共用）。复审确认它不会在线索不匹配时授予写权限：错请求会让 `AddDirect` 的精确集合对账失败；`OFF` 仅在确实无该键注册的 snapshot 上成立，且 `Actual==""` 时 `Mode` 仍返回只读，`script()` 还要复核 hash/id/base 与运行时 key/mask。本轮不修改该共享机制以避免扩大回归面，保留为后续统一加固项。
4. **最终构建日志**：修正文档后从干净提交再跑完整 `tools/Build.ps1` 与 CTest，结果与日志记录在 `proof/dsh-autopick052-r4/build-final.log`（11/11）；生产源码及正式安装无改动。
