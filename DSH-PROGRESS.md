# DSH 进展 · Codex 复核修订（隔离、弹窗识别、严格校验、合并入口） · 2026-12-17

本文件保存 DSH Fork 专用开发/验证进展。按 Codex 复核意见，主仓库交接入口 [NEXT-PROMPT.md](NEXT-PROMPT.md) 与 [PROGRESS.md](PROGRESS.md) 已恢复为 `main@2bdc9da` 原内容；本文件为 Fork 专用补充，不替换主仓库维护入口。

## AutoPick2 严格适配与四轮隔离验证（2026-12-17）

- **开工检查**：本轮在 `D:\Projects\PalKeyManager-DSH`、分支 `dsh/development`、基线 HEAD `59e838a` 开始；开工时本机最近 Codex 五小时用量元数据 `primary.used_percent=15`（约余 85%，高于 AGENTS.md 的 3% 停工线）；Steam 17:28 启动并保持运行，游戏启动前 `RunningAppID=0`，无其他 Palworld/PKM/UE4SS 进程；本地任务队列为空。后按隔离契约在 `LocalSessions\2026-12-17\work\lab` 串行执行，未并发启动任何隔离副本。
- **本轮提交**：`1533ce9`（AutoPick2 严格计划/解析、Catalog 权限对账、C++/UI/回归反例与四轮隔离夹具）；`fc0edb6`（离线已知登录错误弹窗的窄 OK 允许、DropItem 只读资源加载、驱动索引校验及旧驱动日志清理兼容）；`88ec203`（三套既有夹具统一离线窄允许并加强证据回归）；`09feadf`（AutoPick2 证据/文档；Ring r4 实际运行来源）；`de11c1a`（PalScouter 隔离驱动日志占用兼容；Palbox/PalScouter r4 实际运行来源）；`747a6b5`（三套既有模组 r4 复跑证据、r4 默认校验、`Invoke-AutoPick2WithoutPKM.ps1` 与无 PKM 验证）；`ee3e270`（并行对话修正 r4/r3/r2 文档口径与自复审）；`1a77545`（归档 `proof/dsh-autopick052-r4/build-final.log`）。当前版本标识仍为 `0.5.2`；正式安装、`main`、发布包和正式用户配置均未改动，尚未合并/推送/发布。
- **新能力**：`AutoPick2/ToggleAutoPick`，固定 `main.lua` SHA-256 `6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A`，严格 5 字段字面量 `config.lua`（`TOGGLE_KEY` 单键、`TOGGLE_MODIFIER` 仅 CONTROL/ALT/SHIFT、3 个连续数字），匿名回调行号 72；运行时复核来源/行号/实际 key+mask，任一不符即恢复原入口并继承。Catalog 仅接受整行锚定的唯一 `start`、`settings`（当前 config 哈希）、`direct`（固定 main 哈希）和精确 snapshot 集合；原键/配置/版本变化保留旧记录并转 `Invalid/Stale`，不静默迁移。其余既有模组与来源支持保持。
- **修改文件**：`src/direct.hpp`（仅 AutoPick 解析 Profile 放开 wrapper/连续数字）、`src/adapter.hpp`（固定入口与 config 计划）、`ui/Catalog.cs`（AutoPick 权限与 session 整行校验）、`tests/direct.cpp`、`tests/UI.cs`、`tests/host.cpp`、`tests/CMakeLists.txt`、`tests/Test-IsolationReview.ps1`、`tests/autopick-launch.lua`、`tests/palbox-launch.lua`、`tests/palscouter-launch.lua`、`tests/ring-launch.lua`、`tests/Invoke-AutoPick2Isolation.ps1`、`tests/Verify-AutoPick2Isolation.ps1`、`tests/Invoke-AutoPick2WithoutPKM.ps1`、`tests/Invoke-PalScouterIsolation.ps1`、`tests/Verify-{Palbox,PalScouter,Ring}Isolation.ps1`、`tests/Mods/AutoPick2/Scripts/{main.lua,config.lua}`（逐字节夹具）、`proof/dsh-autopick052-r4/`、`proof/dsh-autopick052-nopkm/`、`proof/dsh-{palbox,palpanel,ring}052-r4/`、`ADAPTERS.md`、`COMPATIBILITY.md`、`TESTS.md`、`MOD-KEY-COVERAGE.md`、`CODEX-REVIEW-REPORT-2026-12-17-AutoPick2.md`、本文件。
- **构建与 CTest（固定 `fc0edb6`，工作树 clean，完整构建前重新跑）**：`pwsh -NoProfile -Command '& "./tools/Build.ps1" -UE4SS "D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\UE4SS.dll"'` 成功；`TestUI` 输出 `Native request validation and atomic save OK`、`Unknown labels OK`、`AutoPick2 catalog and permissions OK`、`UI tests passed`；CTest **11/11** 通过（新增 `autopick_fixture_guard`，`direct_plans` 覆盖配置/运行时拒绝，`isolation_review_guards` 重跑既有 70 项并扩展回归）。日志：`proof/dsh-autopick052-r4/build.log`；`tests/host.cpp` 变更后另用 `LocalSessions\2026-12-17\work\build-driver.ps1` 重建 `lab_driver.dll`（SHA-256 `6ED2D6222F055D00D4258AF107A437A8310E7E4EDFDC7A4151D4681C3296AD35`，`proof/dsh-autopick052-r4/build-driver.log`），未打入分发包。
- **隔离四轮（`proof/dsh-autopick052-r4`，Tag `apickr4`，固定 `fc0edb6`/worktree=clean）**：四轮功能结果历史记录为基线 ALT+L → F20 → OFF → 恢复 ALT+L，快照与 CDO 窗口数值见 `proof/dsh-autopick052-r4`。**更正**：旧运行器 `Invoke-AutoPick2Isolation.ps1` 在准备/清理阶段复制了 AutoPick2 并改写/还原 lab `mods.txt`（r4 摘要 `preexisting=False`，lab mods.txt 哈希从 `902ACA50…E366A` 变为 `977D34C6…E6CC0`），违反第三方只读边界；旧弹窗规则还是子串匹配且只判左按钮，实际 `dismissed_login_dialogs` 为 4 而非固定口径。保留原始证据不改写，本轮后续返修已删除全部第三方写入/还原路径并改为只读预置样本校验。`native rows` 固定样本核对值 65（Invoke/Verify 统一）；变异拒绝现为 6 项通用探针之上的更大集合，历史 92 项与“AutoPick2 14/15/21 项”口径以旧文件为准并在新报告更正。
- **夹具特定说明**：隔离世界初始未加载 DropItem 资源，`tests/autopick-launch.lua` 在隔离进程内只读调用一次 `LoadAsset` 加载 `BP_MapObject_CommonDropItem3D`，随后只读反射 CDO 的 `PlayDestroyFXPlayerRange`；**生产 PKM 代码不加载/不写任何游戏资源**。`proof/dsh-autopick052-r4/UE4SS.log` 保留了实际 `property` 读取和初始 10000→AutoPick2 5000 的启动过渡，验证器允许 `initial` 启动过渡并严格要求按键前稳定为 5000、按键窗口稳定值及最终采样。自测日志中曾遇到 `nvngx_update` 文件占用导致驱动日志清理失败，脚本按既有 precedent 报告为忽略 lab 的残留而非还原失败；所有证据均在 `proof` 保留。
- **存在有效覆盖时缺少 PKM 的独立启动（`proof/dsh-autopick052-nopkm`，固定 `747a6b5`/worktree=clean）**：**功能证据与退出结论必须分开**。原键回调证据：无 PKM 时 AutoPick2 仍按原键 ALT+L 运行、F20 不触发，PKM 目录文件未变；但两次 `without-pkm` 运行都在 `Event loop end` 后生成 UE4SS 崩溃转储（异常码 `0xC0000005`，模块 `UE4SS.dll`，偏移均为 `+0xB0B1B2`，两个进程绝对地址不同），旧脚本只看退出码/`Event loop end`，错误写入通过。**退出验收失败、根因未定**，不能归因 PKM/AutoPick2/UE4SS 任一；旧证据的 `without-pkm/snapshot.tsv` 是停用后保留的旧文件副本而非本轮新快照。同时旧运行器也创建/删除了 lab AutoPick2 并改写/还原 lab `mods.txt`（禁止）。保留现场与原始证据；新运行器已去写入、逐轮校验独占锁/Steam 会话/UserDir/-NoSteam/隔离标志/steam_appid/WorkshopRootDir/路径链/完整包/指纹，并共用退出验收检查转储基线与 `Event loop end` 等。
- **三套既有代表模组当前复跑（标签与摘要）**：Ring r4 实际运行提交 `09feadf`，Palbox/PalScouter r4 实际运行提交 `de11c1a`（均为 clean；旧文误把三套都记作 `de11c1a`，已更正）。在离线 Steam 环境下重新实机四轮（未改生产代码/正式安装）：
  - Ring `r4ringa` → `proof/dsh-ring052-r4`：候选 `1,0,0`/`0,1,0`/`0,0,0`/`1,0,0`；snapshot `53:0`/`130:0`/空/`53:0`；四轮通过，保护 448→448。
  - PalScouter `r4panelb` → `proof/dsh-palpanel052-r4`：候选 `2,0,2,0`/`1,1,1,1`/`1,0,1,0`/`2,0,2,0`；HUD DrawText 合计 574/608/0/506；snapshot `119:0`/`125:0`/空/`119:0`；四轮通过，保护 448→448。
  - Palbox `r4boxa` → `proof/dsh-palbox052-r4`：候选 `1,0,1,0`/`0,1,1,0`/`0,0,1,0`/`1,0,1,0`；通知 `2,2,1,2`；snapshot `75:0,76:0`/`76:0,130:0`/`76:0`/`75:0,76:0`；四轮通过，保护 448→448。
  离线 `Verify-Palbox/Verify-PalScouter/Verify-Ring` 默认改指 r4 并四阶段复核通过；`Test-IsolationReview` 以 r4 为当前基线跑 92 项全过（含原 r3 文件保留为历史）。
- **未验证/边界**：正式安装尚未重装本轮包；未验证实体键鼠/实体手柄/Steam Input、真实掉落物拾取效果、多人/权限行为、正式环境完整模组组合、运行中热切换；未验证 `TOGGLE_MODIFIER` 改为 SHIFT/CONTROL 或键改为其它合法 Key 的隔离四轮（仅在单元/解析反例中覆盖合法字符集与配置在校验时生效，运行时仅使用默认 ALT+L→F20 四轮）。`BPModLoaderMod` 的 INS、SmartPause ESC/M/B、PalSquadAllOut 13 条、Immersive 原生动作、Ring 手柄、Palium、MapUnlocker 等仍按 [MOD-KEY-COVERAGE.md](MOD-KEY-COVERAGE.md) 保持只读/未知。等待 Codex 审核后再决定合并或下一批。

## r2 复审收尾与固定提交重跑（2026-12-17）

Codex 对未提交 r2 工作区复审后的 4 项收尾已处理，并先保存本地提交 `866432e1c6f1c3993ec53b72c3bf60c3defc0cb9`（`按 Codex r2 复审收窄弹窗识别并加强还原与边界校验`），再从该提交（`Harness worktree=clean`）重跑三套受影响现场。

1. **收窄登录弹窗识别**：三份 Lua 夹具的 `titleKnownPatterns` 仅保留已知错误码或完整文案（`ConnectLoginNoEAS`、`empty auth token`、`网络错误发生`、`當前無法使用多人遊玩功能` 等），删除 `auth token`、`network error`、`multiplayer features`、`failed to connect` 等宽泛匹配；同时拒绝含 `?`/`？` 的询问文本及同时显示左右两按钮的选择题。回归脚本对 `Enable multiplayer features?`、带错误码的问句、双按钮已知文本三种 mock 均验证确认次数为 0。
2. **核对还原结果两份文件**：共享 `Assert-RestoreArtifacts` 统一校验 `summary.txt` 与 `post-restore.txt`：各只能有 1 条 `Restore verified:` 与 `All four stages passed; protected files before=N after=N changes=0`，完成行必须是摘要最后非空内容且位于还原行之后；`post-restore.txt` 必须 `restore=verified`、`protected_before == protected_after >= 447` 并与摘要数值一致；出现 `RESTORE FAILED`/`FAILED:` 标记即拒绝。三套 `Verify-*` 已接入；回归脚本新增 post-restore 失败/缺失/计数不一致、摘要追加 `RESTORE FAILED`、尾随内容等反例并全部拒绝。
3. **统一运行器边界**：Palbox 补齐 `$workshop` 目录存在性与整树 reparse 检查；三套启动脚本 Tag 改为大小写敏感 `^[a-z][a-z0-9]{2,23}$`（3–24 字符，与 `host.cpp` driverPath 的 tag ≤24 一致）；`Resolve-VerifiedLab` 显式 `-Lab` 只接受 `LocalSessions\2026-12-16\work\lab` 或 `LocalSessions\2026-12-17\work\lab`，与 Lua 路径守卫日期一致，并新增两个未核准日期的拒绝反例。
4. **固定版本重跑与证据溯源**：三个 `Invoke-*` 在摘要写入 `Harness commit=`、`Harness worktree=` 及 invoke/common/fixture/driver 的 SHA-256。缺任一 `r3` 证据时回归脚本直接失败（不再跳过），通过时输出 `executed=69, skipped=0`。

### 提交 866432e 的三套 r3 重跑

- **Palbox（标签 `c866palbox`，`proof/dsh-palbox052-r3`）**：四轮通过；候选数 `1,0,1,0`/`0,1,1,0`/`0,0,1,0`/`1,0,1,0`；通知 2/2/1/2 且按键窗口符合；`Restore verified`；保护 447→447 变化 0。摘要记录 `Harness commit=866432e1c6f1c3993ec53b72c3bf60c3defc0cb9`、`worktree=clean`；脚本指纹：invoke `BEDCD68CF788EDE9A457DA8E820FB77311EA8C32266452838808BD5551CAB9D6`，common `D4C67592B60DDF934D3EBA0456D3C59DCCD5F5311AE93389EDE1C2CF590781AA`，fixture `AB371892998743F1CE598869194601627186416A6C2B009F5610FF3AFF86EE44`，driver `1DD2D14350392ABD9258E8BE4C1B66BF952F7FC23DA134C5E586B9138ABDC689`。
- **PalScouter（标签 `c866palpanel`，`proof/dsh-palpanel052-r3`）**：四轮通过；候选数 `2,0,2,0`/`1,1,1,1`/`1,0,1,0`/`2,0,2,0`；HUD DrawText 合计 476/599/0/568（末窗均 0）；`dismissed_login_dialogs=0`；`Restore verified`；保护 447→447 变化 0。摘要记录同一 commit 与 `worktree=clean`；invoke `FE54CEE0D7B0FAEB43C9A91B14325A184DED4CF7ED5AAD9AF6D9FD5C4EE85697`，common 同上，fixture `EC4C4DFC539B2A062E612594A60E6E178116739BE0E39783CC5DD06E7BA71772`，driver 同上。
- **Ring（标签 `c866ring`，`proof/dsh-ring052-r3`）**：四轮通过；候选数 `1,0,0`/`0,1,0`/`0,0,0`/`1,0,0`；动作窗口 0/1/无/0；`Restore verified`；保护 447→447 变化 0；`driver_logs_left=`（本次无残留）。摘要记录同一 commit 与 `worktree=clean`；invoke `C11A2EC42D54DF10E0C22E990B52BE4C3F6C1B44B2AC62A43766A28C82B6DF21`，common 同上，fixture `279F246BE49D15C19B408EBE38E3D2AA1FE1BE10BD87173D836B40B5628695FC`，driver 同上。
- 三套 `Verify-*` 默认证据目录已指向 `proof/dsh-*-r3`，离线复核 4/4 通过；`Test-IsolationReview.ps1` 执行 **69 项检查、skipped=0**（含 3 套基线、48 项证据变异拒绝、3 项 Lua 弹窗 guard mock 等）。上一轮 `proof/dsh-*-r2` 与初轮 `proof/dsh-*052` 保留为历史证据。

## 复核依据与范围

- 审核文档（主仓库只读）：`D:\Projects\PalKeyManager\LocalSessions\2026-12-17\review-e8933b5\DSH-合并审核-2026-12-17.md`。
- 版本仍为 0.5.2；生产运行源码 `src/`、`package/`、`ui/`、`tools/`、根 `CMakeLists.txt` 相对 `2bdc9da` 保持零差异。本轮只修改 `tests/`、Fork 文档与证据，未改 UI。
- 原 `proof/dsh-palbox052`、`proof/dsh-palpanel052`、`proof/dsh-ring052` 保留为初轮历史证据（其中 Palbox 旧驱动无时间戳）；`proof/dsh-*-r2` 为第一轮复核修订证据；`proof/dsh-*-r3` 为固定提交 `866432e` 后的当前主证据。

## 已修订事项（对应审核 5 条）

1. **隔离条件与独占锁**
   - 新增共享 [tests/Isolation.Common.ps1](tests/Isolation.Common.ps1)：三个 `Invoke-*Isolation.ps1` 共用 `work\lab.lock` 独占锁（`FileShare.None`），同一 lab 第二套测试在写入前即失败。
   - preflight、每轮部署前、启动前、还原前分别复查：Steam 进程存在、无 `Palworld*`/`Pal-Win64*`/`PalKeyManager` 竞争进程、`RunningAppID=0`（刚退出游戏的短暂残留会等待清 0，最多 15 秒；真实竞争进程立即拒绝）、`pkm-lab-only`/`steam_appid.txt`/UE4SS/EXE 哈希、无 `dsound.dll`、lab 标记与源哈希、包/夹具/驱动哈希、驱动目标不存在。
   - 逐级路径链与整树重解析点检查：`profile`、`workshop`、中间目录及每一级写入目标都拒绝 junction/symlink/reparse；递归复制/删除前校验整棵树；所有删除/复制/还原锚定仓库根目录。
   - Palbox 不再写回其他模组目录的 `PalboxAnywhere.log`（仅采集到证据；运行时日志留在一次性隔离副本）；三个脚本统一备份/精确还原包、`profile`、`PKMInspector`、`PKMLab` DLL，PalScouter 额外备份/还原 `hud.ready`；还原前复查条件，成功摘要仅在还原复核与受保护状态零差异后写入 `Restore verified:` 与 `All four stages passed; ...`。
   - 还原失败或跳过时写 `RESTORE FAILED: ...; lab NOT restored; backups kept at ...`，保留备份且退出非 0，不写成功行。NGX GPU Updater（`nvngx_update`）短暂占用 lab 内测试 driver 日志时，不视作还原失败：`post-restore.txt` 和 `Restore verified:` 行会列 `driver_logs_left=...`，包/profile/inspector/lab driver/标记仍逐项校验一致。
2. **弹窗识别**
   - 三个 Lua 夹具（[palbox-launch.lua](tests/palbox-launch.lua)、[palscouter-launch.lua](tests/palscouter-launch.lua)、[ring-launch.lua](tests/ring-launch.lua)）的 `titleReady()` 不再无条件确认 `WBP_PalDialog_C`：只有登录地图 `/Game/Pal/Maps/Login/PL_Login` 且从弹窗文本提取到已知网络提示特征（`ConnectLoginNoEAS`、`auth token`、`网络错误`、`无法使用多人游玩` 等）才调用 `OnShortcutConfirm()`；未知弹窗、非登录地图或提取失败一律确认数 0，并输出节流诊断（`title dialog guard ... status=unidentified ... confirmed=0`）。
   - 新 PalScouter 证据 stage0 的 `UE4SS.log` 记录到 1 次真实已知离线登录弹窗被识别并关闭（`dismissed known offline login dialog count=1 total=1`），其余轮次 0 次。
3. **输入与执行证据**
   - 驱动 [tests/host.cpp](tests/host.cpp) 日志格式保留，文档/报告统一将原“回调计数”更正为**同键注册候选数（`engine.process_event()` 前采样，非执行次数）**；动作执行由图模组日志、本地通知、HUD `DrawText` 调用等独立佐证。
   - PalScouter 离线与在线断言：**所有轮次（含禁用轮）**先校验完整 driver 帧（18 行：HUD ready + 4 键×按下/保持/释放/空闲 + complete，每行带时间戳）与候选数 `2,0,2,0`、`1,1,1,1`、`1,0,1,0`、`2,0,2,0`；缺文件、错键、记录不完整、候选数改动均失败。
   - Palbox：按驱动每个键首个按下时间戳划分窗口 `[press[i], press[i+1])` 与末键 `+3000ms`，逐键核对通知数量（stage 0/1/2/3 = `[1,0,1,0]`、`[0,1,1,0]`、`[0,0,1,0]`、`[1,0,1,0]`）；不再以整段通知总数替代。
   - PalScouter ON/OFF 与 Ring 动作日志改为严格按键窗口判定（对应键之后、下一键之前，末键 ≤3 秒），提前、跨键、晚到、重复动作均失败；Ring driver 完整帧形候选数为 `1,0,0`、`0,1,0`、`0,0,0`、`1,0,0`。
4. **配置与日志严格校验**
   - `Verify-*Isolation.ps1` 与 `Invoke-*Isolation.ps1` 的 `overrides.pkm` 校验改为原始字节精确比对：无 CR、末尾 LF、校验和覆盖 byte 65 之后正文；stage0/1 只允许精确单条记录（F19/F14 或 OFF），stage2/3 只允许空 `PKM2\n`；删末尾换行、替换其他来源合法配置、增删空行均失败。
   - `session.log` 的启动 `config` 串联：stage0 为 `inherit`，stage1/2/3 必须等于上一轮保存后的 `overrides.pkm` 校验和；前 3 轮核对 `manager entered`、`saved caption=`（并需 `options entry attached` 与至少 2 次 `native rows=64 game=38 zh-Hans` 保存回读），第 4 轮不得出现保存日志且须有 `complete` 与 `Event loop end`。
   - 受保护清单显式覆盖正式 `PalKeyManager` 完整包（含 `.exe`、`.ps1`、`.id` 等）与 `overrides.pkm`/`language.txt`/`culture.txt`；当前计数 447，三套新证据均记录 `protected files before=447 after=447 changes=0`。
5. **合并范围与驱动路径防护**
   - [NEXT-PROMPT.md](NEXT-PROMPT.md)、[PROGRESS.md](PROGRESS.md) 恢复为 `main@2bdc9da` 交接文件；Fork 专用进展迁入本文件。
   - `Invoke-*Isolation.ps1` 移除 Fork 绝对路径/日期硬编码：增加可选 `-Lab`，由共享 `Resolve-VerifiedLab` 在项目 `LocalSessions\2026-12-16\work\lab` 或 `2026-12-17\work\lab` 中自动选择唯一存在者并保留 `LocalSessions\<日期>\work\lab` 路径防护；Tag 通用化为 `^[a-z][a-z0-9]{2,31}$`，默认值分别为 `palbox1`/`palpanel1`/`ring1`。
   - 三个 Lua 夹具路径守卫同时接受主仓库 `PalKeyManager` 与 Fork `PalKeyManager-DSH` 下的 `LocalSessions\2026-12-16|17\work\lab`，拒绝其他目录、`..` 与无效日期。
   - [tests/host.cpp](tests/host.cpp) 的 `driverPath` 仅接受 `driver-<小写字母数字 tag>-stage<0..3>.txt`，拒绝超长、多行、非法字符与已存在目标（`ofstream` 不再截断任意文件）；不合法时 `start_mod` 捕获异常返回 `nullptr` 拒绝加载。已用隔离运行注入 `driver-name.txt=pkm-lab-only` 验证：`pkm-lab-only` 与 legacy `driver.txt` 字节均未被截断（`LocalSessions/2026-12-17/work/evidence/driverpath-guard`）。

## 新验证结果

- **构建与 CTest**：`pwsh -NoProfile -File .\tools\Build.ps1 -UE4SS .\vendor\UE4SS.dll` 完整构建通过，**10/10 CTest** 通过（新增 `isolation_review_guards`，运行 52 项守卫/反例检查，耗时约 5 秒）。记录见各 `proof/dsh-*-r2/build.log`。
- **Palbox Anywhere（标签 `r4palbox`，`proof/dsh-palbox052-r2`）**：新夹具新脚本四轮通过；候选数 `1,0,1,0`/`0,1,1,0`/`0,0,1,0`/`1,0,1,0`，通知窗口计数 `[1,0,1,0]`/`[0,1,1,0]`/`[0,0,1,0]`/`[1,0,1,0]`，通知数 2/2/1/2；`dismissed_login_dialogs=0`（本次在线）；`Restore verified`，受保护文件 447→447 变化 0；离线复核通过。
- **PalScouter 面板动作（标签 `r2palpanel`，`proof/dsh-palpanel052-r2`）**：四轮通过；候选数 `2,0,2,0`/`1,1,1,1`/`1,0,1,0`/`2,0,2,0`；HUD DrawText 窗口合计 470/602/0/490（末窗均 0）；stage0 识别并关闭 1 条真实已知登录网络弹窗，其余 0；`Restore verified`，受保护文件 447→447 变化 0；离线复核通过。
- **Ring of Mercy Toggle（标签 `r5ring`，`proof/dsh-ring052-r2`）**：四轮通过；候选数 `1,0,0`/`0,1,0`/`0,0,0`/`1,0,0`，动作日志按键窗口 0/1/无/0；`Restore verified`，受保护文件 447→447 变化 0；`post-restore.txt` 与摘要如实记录 3 个被 `nvngx_update` 暂占用的 `driver-r5ring-stage*.txt` 留在忽略 lab（包/profile/inspector/lab driver/标记均已校验还原）；离线复核通过。
- **旧证据**：`proof/dsh-*052` 保留未改；新 Verify 默认指向 `r2` 且要求 `Restore verified:` 与 `before>=447`，旧摘要不再被默认接受（旧 Palbox 驱动也无时间戳），仅作历史留存。
- **反例测试**：[tests/Test-IsolationReview.ps1](tests/Test-IsolationReview.ps1) 覆盖公共辅助（普通路径、junction 组件、嵌套 junction 整树、重复加锁/释放、竞争 `Palworld*` 进程、缺备份还原失败且目标不变、受保护清单扩展名）；Lua 三夹具的未知弹窗/MainWorld 已知文本/登录已知文本（GetMainText、Parameter）/登录未知/混合/Title 未知/干净 Title 共 8 类 mock；三套新证据的基线接受与 40+ 变异拒绝（其他来源改键、config invalid、删 UI/回读日志、缺末尾 LF、缺 stage2 驱动、不完整驱动、错键、错候选数、缺 Event loop end、通知改到首键附近/重复、动作提前/跨键/重复）全部通过。

## 环境与中断记录

- 测试期间 Steam 离登/登录状态变化；新 PalScouter stage0 实际遇到 1 条已知网络弹窗并由识别逻辑安全关闭；未修改 Steam、网络或其他模组文件。
- 使用新脚本重跑 Ring 时，NVIDIA `nvngx_update` 曾占用最后写入的 driver 日志导致严格删除检查失败（`r2ring`/`r3ring`/`r4ring` 失败记录保留在忽略的 `work/evidence`）；已将 driver 残留改为可报告的非致命项。最终成功证据为 `r5ring`。
- 13:14 前后检测到外部通过 Steam 启动的正式 Palworld 会话（非本任务启动）；当时未启动/写入/关闭该会话，待其正常退出后才继续 Ring 最终重跑。正式环境文件均未被本任务修改。

## 合并文件分类

- **可合入主仓库的通用测试/文档**：`tests/Isolation.Common.ps1`、`tests/host.cpp`、三份 `tests/*-launch.lua`、三份 `tests/Invoke-*Isolation.ps1`、三份 `tests/Verify-*Isolation.ps1`、`tests/Test-IsolationReview.ps1`、`tests/CMakeLists.txt`、`NATIVE-UI.md` 既有修正，以及 `TESTS.md`/`COMPATIBILITY.md` 的说明更新。
- **Fork 专用/可选历史**：本 `DSH-PROGRESS.md`、`CODEX-REVIEW-REPORT-2026-12-17.md`、旧 `proof/dsh-*052`；新 `proof/dsh-*-r2` 为可复用测试的留存证据（若主仓库只合入脚本，可在主仓库重建或用 `-Proof` 指向独立证据目录）。
- 未提交、未推送；等待 Codex 复核。

---

# 初轮 DSH 进展（保留历史记录）

以下为初轮 DSH 验证的原始进展条目；其中“回调计数”旧称已统一注明为同键注册候选数。

# DSH 审查报告 · 2026-12-17

- 已生成给 Codex 的详尽审查报告：[CODEX-REVIEW-REPORT-2026-12-17.md](CODEX-REVIEW-REPORT-2026-12-17.md)。
- 报告覆盖 `f1a4a06..679a9f4`：Fork 隔离、Palbox/PalScouter/Ring 三套四轮验证、发现的问题与修复、逐文件提交明细、测试结果、未验证边界与复现命令。本提交只新增报告及此索引入口，没有代码或证据变更。

# DSH 进展 · Ring of Mercy Toggle 键盘四轮隔离验证 · 2026-12-17

- 当前版本与提交：仍为 0.5.2；基线 `f1a4a06`，Palbox 验证 `22b343a`，文档修正 `5ca191a`，PalScouter 验证 `ad4b15b`；本轮功能提交紧接 `ad4b15b`。
- 已完成：在 Fork 私有隔离副本完成 Ring of Mercy Toggle `ToggleRing` 的原键 5 → F19 → 禁用 → 恢复四轮验证，通过原生 UI 保存、完整重启、驱动时间戳与真实模组日志验证隔离合成键态下的同键注册候选数（初轮记录称回调计数）与真实模组回调执行。
- 修改的主要文件：`tests/ring-launch.lua`、`tests/Invoke-RingIsolation.ps1`、`tests/Verify-RingIsolation.ps1`、`tests/CMakeLists.txt`、`proof/dsh-ring052/`、`TESTS.md`、`COMPATIBILITY.md`。
- 测试结果：完整构建及 9 项 CTest 通过；离线证据复核 4/4 通过。四轮同键注册候选数依次为 `1,0,0`、`0,1,0`、`0,0,0`、`1,0,0`；动作日志与按键 1/2/无/1 对齐，内容均为 `no Ring of Mercy found`；快照 `53:0`/`130:0` 变化符合预期；每轮保护文件 440 项零变化。
- 尚未验证：隔离世界没有 `Accessory_Nonkilling`，未验证实际摘戴戒指、HUD 指示绘制、攻击留 1 HP 等实战效果；未验证 Ring 的 `LB+L3` 手柄轮询在改键/禁用后的独立性、实体输入及正式环境完整模组组合。Steam 仍离登，夹具只在隔离进程内关闭已知登录网络提示。
- 下一步建议：以本轮 r2 证据为准；实体操作项及需要真实基地/戒指的条件验证仍待用户实测。

# DSH 进展 · PalScouter 面板动作四轮隔离验证 · 2026-12-17

- 当前版本与提交：仍为 0.5.2；基线 `f1a4a06`，Palbox 验证提交 `22b343a`，文档修正 `5ca191a`；本轮功能提交紧接 `5ca191a`。
- 已完成：在 Fork 私有隔离副本完成 PalScouter「Toggle nearby panel」原键 F8 → 改键 F14 → 禁用 → 恢复四轮验证，使用带时间戳的隔离合成键态驱动真实注册回调，验证面板 ON/OFF、HUD DrawText 计数、快照和原生 UI 保存。
- 修改的主要文件：`tests/host.cpp`（驱动日志时间戳及后续 Ring 模式支持）、`tests/palscouter-launch.lua`、`tests/Invoke-PalScouterIsolation.ps1`、`tests/Verify-PalScouterIsolation.ps1`、`tests/CMakeLists.txt`、`proof/dsh-palpanel052/`、`TESTS.md`、`COMPATIBILITY.md`。
- 测试结果：完整构建及 8 项 CTest 通过；离线证据复核 4/4 通过。四轮 ON/OFF 分别对齐按键 1/3、2/4、无、1/3；HUD DrawText 合计 438、495、0、451，末窗均为 0；快照 `119:0`/`125:0` 变化符合预期且 `119:65536` 始终保留；每轮保护文件 440 项零变化。
- 尚未验证：HUD 文本调用计数不代表像素/帧率或人眼画面验收；未覆盖实体键鼠、手柄/Steam Input、其他配置下全局冲突、正式游戏完整模组组合和其他四个 PalScouter 动作。
- 下一步建议：以本轮 r2 证据为准；实体操作项仍待用户实测。

# DSH 进展 · Palbox Anywhere 四轮隔离验证 · 2026-12-17

- 当前版本与提交：仍为 0.5.2。Fork 基线 `f1a4a06`；初轮功能提交 `22b343a`（父提交 `f1a4a06`）。
- 已完成：在 Fork 私有隔离副本完成 Palbox Anywhere「打开终端」原键基线 → `K` 改 `F19` → 禁用 → 恢复四轮完整重启验证；每轮通过游戏内原生设置页保存，由隔离驱动向真实 UE4SS 注册回调注入合成键并统计本地系统通知。
- 修改的主要文件：`tests/host.cpp`（驱动日志文件名可配置）、`tests/CMakeLists.txt`（新增夹具守卫）、`tests/palbox-launch.lua`、`tests/Invoke-PalboxIsolation.ps1`、`tests/Verify-PalboxIsolation.ps1`、`proof/dsh-palbox052/`、`TESTS.md`、`COMPATIBILITY.md`；文档提交同时修正 `NATIVE-UI.md` 中「确认窗在内容区内」的旧 0.5.0 描述为挂载设置根画布居中显示。
- 测试结果：初轮 Fork 完整构建通过，7 项 CTest 全过（新增 `palbox_fixture_guard`）；离线证据复核 4/4 通过。四轮同键注册候选数（初轮记录称回调计数）依次为 `1,0,1,0`、`0,1,1,0`、`0,0,1,0`、`1,0,1,0`，通知次数依次为 2、2、1、2；快照依次为 `75,76`、`76,130`、`76`、`75,76`。每轮外部保护状态 440 项零变化，正式安装、用户配置和存档未写入。
- 尚未验证：现有隔离世界 `PKM_LAB_HUD01` 无基地，只验证回调与无基地通知变化，未验证有基地时实际打开终端界面、基地选择列表、实体键鼠、真实手柄或 Steam Input；未启动正式游戏。
- 下一步建议：以本轮 r2 证据为准；实体操作项及真实基地条件验证仍待用户实测。

# DSH 独立开发仓库 · 2026-12-17

- 独立仓库：`D:\Projects\PalKeyManager-DSH`，开发分支 `dsh/development`，基线为原仓库 `D:\Projects\PalKeyManager` 的 `main @ 2bdc9da5640c34d1186189600f31c25113ede4e6`（版本 0.5.2）。
- 隔离配置：`origin` 保留原仓库 fetch URL，pull/fetch 可用；push URL 设为 `DISABLED`，并添加本地 `pre-push` 保护拒绝向 `origin` 或原仓库路径推送。以上仅为 Fork 本地 Git 配置，不随版本库分发。
- 本轮验证：`git clone --no-local` 对象库独立、无 alternates，`git fsck --full` 通过；`git ls-remote` 与 `git fetch --dry-run origin` 成功；默认与显式原仓库 URL 的推送预演均被拒绝；原仓库 HEAD、tree 与干净状态未变；正式安装与用户配置抽查的 13 个文件哈希、大小、修改时间均未变。
- 范围和边界：初轮无功能代码改动；原仓库及正式安装、用户配置和存档禁止修改。
- 后续流程：所有开发在 Fork 的 `dsh/development` 分支进行；完成后等待 Codex 审查及合并，不得自行合并到正式仓库。本轮按用户最新要求未执行 git commit/push。
