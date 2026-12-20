# 中文复审报告 · PalKeyManager DSH 返修（2026-12-17，Fork 离线）

- 仓库/分支：`D:\Projects\PalKeyManager-DSH` · `dsh/development`
- 返修代码/测试提交：`a4a304c`（“按 Codex 复审修复只读边界、退出验收与 UI 校验”）；当前文档基线：`8a6218f`
- 上一轮整合报告提交：`aa14e0b`；本轮未改动正式安装、`main`、发布包、其他模组或工坊
- 工作区：除保留的未跟踪 `KUPA-接口研究.md` 外干净；当前 lab 未预装 AutoPick2、既有 2 个崩溃转储未删除、未被本轮重写

## 0. 本轮复核方式与实际状态

本轮逐项阅读并复现复核了 Codex 审查 `DSH-Review-aa14e0b.md` 的全部阻塞/低等级问题，落实代码、测试、运行器与文档返修；然后串行执行离线验证：

- 完整 `tools/Build.ps1`（含 `TestUI`）**退出 0**；输出 `Native request validation and atomic save OK`、`Unknown labels OK`、`AutoPick2 catalog and permissions OK`、`AutoPick2 path/reparse guards OK`、`UI tests passed`。日志：`LocalSessions\2026-12-17\work\build-repair-clean.log`。
- **CTest 11/11 通过**（`register_semantics`、4 个既有 fixture guard、`autopick_fixture_guard`、`language_preferences`、`direct_plans`、`settings`、`isolation_review_guards`）。
- `tests/Test-IsolationReview.ps1` 单独复核：**117 项检查、117 通过、skipped=0**。日志：`LocalSessions\2026-12-17\work\test-isolation-review-repair-clean.log`。
- 四套 r4 留存证据离线验证全部 exit 0：`Verify-PalboxIsolation.ps1`、`Verify-PalScouterIsolation.ps1`、`Verify-RingIsolation.ps1`、`Verify-AutoPick2Isolation.ps1`（日志：`LocalSessions\2026-12-17\work\repair-verifiers.log`）。
- 旧的 `proof/dsh-autopick052-nopkm` 被 `Verify-AutoPick2WithoutPKM.ps1` 明确拒绝（exit 1，`Without-PKM missing exit validation summary line`），保留为未关闭的历史证据；没有改写成新实测。
- **实机运行未执行**：任务明确要求当前 lab 未预装 AutoPick2 时先做离线返修，禁止运行会写第三方目录/启用清单的旧脚本，也禁止自行搭建改变加载顺序的对照。因此未运行任何游戏，未产生新实机证据；所有需要合规预置 lab 的验收项继续标为“待合规环境复测”。正式安装只读核对哈希未变。

## 1. 逐项修复结果

### 1.1 【阻塞】运行器改写第三方目录与启用清单 — 已修（离线验证通过，实机待复测）

- `tests/Invoke-AutoPick2Isolation.ps1`、`tests/Invoke-AutoPick2WithoutPKM.ps1` 删除了复制/创建/启用/删除/还原 `AutoPick2` 和 `mods.txt` 的全部路径及备份项；不再生成第三方样本或修改加载顺序。
- `tests/Isolation.Common.ps1` 新增只读 `Assert-AutoPickIsolationSample`：只接受预先存在、目录/文件布局精确、SHA-256 匹配且 `mods.txt` 唯一 `AutoPick2 : 1` 的隔离样本；缺失、禁用、重复、冲突、额外文件、哈希不符均失败。
- 预检在任何 evidence/备份/lab 写入前完成；AutoPick2 四轮运行器每阶段在写入前再次做样本/`mods.txt` 只读校验；无 PKM 运行器每轮 launch 前重新调用 `Assert-RootAndGuard`，覆盖独占锁、Steam/游戏无会话、独立 `-UserDir`、`-NoSteam`、隔离标志、`steam_appid`、实际 `PalModSettings.ini` 的 `WorkshopRootDir`、路径链/重解析、完整 10 文件包与指纹、第三方状态基线；停用 PKM 改名前后再次检查无游戏会话。
- 补正了无 PKM 运行器的预检缺陷：预检只验证当前 `dist` 包完整性和指纹，不再要求尚未部署的 lab PKM 预先等于新构建（部署后每次启动仍校验 lab PKM 与 `dist` 一致，停用后允许 `enabled.txt.disabled`）。
- `Test-IsolationReview.ps1` 使用项目自有模拟目录和 `FileShare.Read` 锁验证成功/失败路径不尝试写保护文件（哈希与 mtime 不变），并静态检查运行器不含第三方写入/还原调用。

### 1.2 【阻塞】停用 PKM 运行退出异常与错误放行 — 验收器与测试已修；实机退出仍未关闭

- `tests/Isolation.Common.ps1` 新增共用 `Get-DumpManifest` / `Assert-ExitClean`：启动前记录 `UE4SS` 转储基线；进程完全退出后要求退出码 0、启动后无新增/覆盖/丢失转储、`UE4SS.log` 可读取且含 `Event loop end`、错误标记不存在；不可检查目录/日志直接失败，不写成功。
- 五个游戏启动运行器（AutoPick2 四轮、AutoPick2 无 PKM、Palbox、PalScouter、Ring）均接入转储基线与退出验收，逐阶段写 `exit-validation.txt`；失败写 `status=failed` 并保留现场。
- 无 PKM 运行器明确分开“原键功能结果”与“退出稳定性验收”；旧 `proof/dsh-autopick052-nopkm` 不重写，`Verify-AutoPick2WithoutPKM.ps1` 拒绝该旧证据作为完整验收；其 `without-pkm/snapshot.tsv` 过去实际是停用后保留的旧副本，新运行器改标 `snapshot-retained-unchanged.tsv` 与 `snapshot-state.txt`（`state=retained-unchanged-copy; generated_this_run=false`）。
- 回归覆盖：旧转储保持+正常结束通过；退出码 0、含 `Event loop end` 后新增转储拒绝（含稍后生成的转储）；转储覆盖拒绝；旧转储缺失拒绝；缺失结束标记、非零退出码、不可检查目录拒绝；旧/新转储保留不删除；合成无 PKM 证据通过/新增转储拒绝/退出校验失败拒绝；旧无 PKM 证据拒绝。`Test-IsolationReview.ps1` 117 项全过。
- **未关闭**：历史两次 `without-pkm` 运行的 `0xC0000005 @ UE4SS.dll+0xB0B1B2`（绝对地址不同，根因未定）不是本轮静态修复就能关闭的；新运行器能阻止同类退出异常再次“静默通过”，但需合规预置 lab 后重跑才能确认退出稳定。禁止将旧证据写成新实测。

### 1.3 【阻塞】UI 异常输入仍允许 bind 或整目录失败 — 已修（离线测试通过）

- `ui/Catalog.cs`：
  - `snapshot.tsv` 改为严格完整表头/字段/换行验证：每行 4 字段、VK 1–254、mask 仅允许 `0x00000/0x10000/0x20000/0x40000/0x30000/0x50000/0x60000/0x70000`、kind 非负、来源无控制字符；`AutoPick2` 行必须 `kind=1`；拒绝额外坏行、空/截断/损坏快照；要求 `snapshot rows=N` 在 session 唯一且等于数据行数；完整空目标行与空白/损坏/读取失败分别处理。
  - 同来源全部 `settings` 行先唯一校验（`UniqueSettings`，任何含 `settings <owner>` 的畸形/矛盾/带前缀行均失败），再比对当前 `config.lua` 哈希。
  - 新增严格 `AutoPickBase`（5 字段、数字连续、单键值、单修饰、`local _config` wrapper、无函数/转义/额外字段）从可信 `config.lua` 解析；与 `direct` 计划、session 和 snapshot 交叉验证；AutoPick2 覆盖行 `Hash` 绑定 `BindingHash(mainHash,configHash)`（`mainHash:configHash` 的 SHA-256）。
  - 读取/指纹改为容错（IO/权限异常返回空，只降级对应来源，不再使整个 Catalog 构造失败）；旧覆盖与别名保留；路径链逐级拒绝重解析点/越界。
  - `ui/Settings.cs` 新增 `BindingHash`、`PathChainSafe`、`IsReparsePoint`、`TryFingerprint`；`ui/NativeData.cs` 补未授权异常与导出根路径 reparse 拒绝。
- `tests/UI.cs` 新增并实际通过：
  - 正常 baseline 后的矛盾 `settings` 行、`kind=0`、mask `262145`、额外坏行 `oops...`、direct/snapshot 改为 `ALT+K` 而 config 仍 `ALT+L` 等全部拒绝，且断言 `NativeData.Serialize` 不导出 `bind`、`CommitRequest` 返回拒绝码 6；
  - 关闭/独占锁住 `config.lua` 时 Catalog 不抛异常，AutoPick2 只读、旧覆盖与别名保留；
  - 跨重启 `AUTO_PICKUP_RADIUS` 5000→4500（键值不变）时旧覆盖保留、Hash 不迁移、不导出 bind、native 保存拒绝；`Commit` 不丢失旧记录；
  - 新增目录联接（junction）指向树外相同夹具的 C# 测试：`Settings.PathChainSafe`/`TryFingerprint` 拒绝，`Catalog` 正常构造、AutoPick2 仅只读 unknown，不抛异常；同时测试词法越界拒绝。
  - 修复 `using System.Globalization` 后 `TestUI` 构建通过。

### 1.4 【阻塞】来源路径、跨启动配置漂移与回调身份 — 已修（离线测试通过）

- `src/hash.hpp`：新增 `isReparsePoint`/`safeTreePath`，从 `Mods` 锚点逐级检查重解析点、越界、`.`/`..`。
- `src/adapter.hpp`：`inspectDirect` 与 `script` 对 `main.lua`/`config.lua`/Palbox 依赖/adapter 路径逐级使用安全路径检查并将异常收敛为空计划/空脚本；AutoPick2 依赖哈希 `BindingHash(mainHash,settingsHash)`，仅当 `hash`、`id`、`base` 全部匹配当前计划才生成 wrapper；新增依赖变化后旧 F20 请求不生成的拒绝路径。
- `src/register.lua`：`knownCallback` 对 AutoPick2 额外校验 `ID/linedefined=72`、唯一上值为 boolean `CDO_ENABLED`；空回调体即便同路径、同 72 行、同 `ALT+L` 也不接管并继承原入口。
- `tests/direct.cpp` 新增并实际通过：依赖变化旧请求拒绝/新请求正例、旧无绑定 hash 被拒、AutoPick2 空回调体/同源错行/异源/空修饰表拒绝；同键不同来源与修饰键独立性（ALT/SHIFT/plain L）覆盖改键与 OFF 场景；超长来源/配置、缺失来源、被独占锁定不可读、目录联接（junction）越界反例。
- `tests/Mods/DirectOther/Scripts/main.lua` + `tests/host.cpp`：AutoPick2 模式同时保留共享 `L` 键的 `DirectOther` 回调（ALT+L / SHIFT+L / plain L），候选计数列仍只计 AutoPick2（不改变四阶段阈值）；新增验证条件期望每阶段 `SharedAltL=2`、`SharedShiftL=0`、`SharedPlainL=0`。**此项需合规四轮实机运行确认，当前未执行实机。**

### 1.5 【验证器/资料】四套弹窗、离线验证器、变异测试与文档索引 — 已修/已复核

- 四套 `tests/{autopick,palbox,palscouter,ring}-launch.lua` 全部去除子串模式匹配：改为规范化完整已知错误文案白名单（含 `AutoLogin failed...` 及网络错误完整文案），要求左右按钮均可见可读，左按钮仅 `OK/确定/确认`、右按钮仅 `否/取消/关闭/No/Cancel/Close`；未知文案、额外操作语句、问号、按钮不可读或右按钮 `Yes` 均不确认。`Test-IsolationReview.ps1` 的四套 mock 覆盖正文变化和右按钮变化，均通过。
- `tests/Verify-AutoPick2Isolation.ps1`：结果字段 `stage/dismissed_login_dialogs/cdo_samples/cdo_final` 必填；`dismissed_login_dialogs` 按实际 UI 日志计数核对（允许在线 0 次，不固定为 4）；snapshot 严格表头/VK/完整修饰位/kind=1/行数与会话一致；`start/settings/direct` 记录整行唯一；请求行精确总数；`native rows=65` 与 Invoke 统一；新增 6 项注入变异拒绝（仅 stage、dismissed=999、kind=0、`not settings`、stage1 相反 OFF 请求、stage2 空 snapshot）。旧格式 r4 证据仅以历史兼容路径复核，不作为新代码依赖绑定的实测。
- 新增 `tests/Verify-AutoPick2WithoutPKM.ps1`：离线校验有/无 PKM 两轮功能、退出验收文件、无新增转储、`Event loop end`、保留旧 snapshot 状态标记、绑定哈希 override；拒绝旧“正常退出”误导措辞、新增 dump、退出验收失败。`Test-IsolationReview.ps1` 已验证旧无 PKM 证据被拒、合成合规证据通过、两例失败变异被拒。
- 统一并记录：Ring r4 实际来源 `09feadf`，Palbox/PalScouter r4 `de11c1a`，AutoPick2 r4 `fc0edb6`，无 PKM `747a6b5`；`build.log` 与并行对话归档的 `build-final.log` 均标为历史构建日志，不冒充本轮返修构建；历史 `AutoPick2 21 项拒绝探针` 计数更正；旧 `without-pkm/snapshot.tsv` 标为停用后保留副本；原始 `proof/` 文件均未改写。

### 1.6 本轮额外发现并修正的细节

- `tests/UI.cs` 补 `using System.Globalization`（原返修首轮编译时缺失 `CultureInfo`）。
- `tests/Verify-AutoPick2WithoutPKM.ps1` 的 `Read-KeyValues` 正则由 `^[a-z_]+=` 扩为 `^[a-z0-9_]+=`，以支持 `source_sha256` / 退出字段；原版本在合法转换证据上会误报 malformed。
- `tests/Isolation.Common.ps1::Assert-ExitClean` 增加旧转储缺失检测（`missing`），并不删除任何旧转储；对应新增回归检查。
- `tests/Invoke-AutoPick2WithoutPKM.ps1::Assert-RootAndGuard` 增加 `-Preflight` 语义；无 PKM 运行器在样本/包检查前不会因尚未部署的 lab PKM 旧版本而拒绝合法预置环境，部署后每轮仍强制校验完整包及指纹。
- `tests/Invoke-AutoPick2Isolation.ps1` 每阶段在创建阶段目录/安装包前复验只读样本与 `mods.txt`，避免预检后变化时先写后报错。
- `tests/Test-IsolationReview.ps1` 最终 **117 项通过**（较原历史 92 项增加）。

## 2. 已实际执行的验证与结果

```powershell
# 在干净 WT（代码提交 a4a304c / 文档提交 8a6218f）串行执行
pwsh -NoProfile -Command '& "./tools/Build.ps1" -UE4SS "D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\UE4SS.dll"'
# -> exit 0; TestUI 全部 OK; CTest 11/11 passed
pwsh -NoProfile -File tests/Test-IsolationReview.ps1 -Root D:\Projects\PalKeyManager-DSH -Logic D:\Projects\PalKeyManager-DSH\build\tests\logic.exe
# -> 117 checks, executed=117, skipped=0
```

- 日志：`LocalSessions\2026-12-17\work\build-repair-clean.log`、`LocalSessions\2026-12-17\work\test-isolation-review-repair-clean.log`、`LocalSessions\2026-12-17\work\repair-verifiers.log`。
- 四套历史 r4 离线 Verify 均通过（AutoPick r4 4 stages、Palbox 4 stages、PalScouter 4 stages、Ring 4 stages）；这是对原始证据的离线复核，不是新实机结果。
- 旧 `proof/dsh-autopick052-nopkm` 被 `Verify-AutoPick2WithoutPKM.ps1` 拒绝，exit 1，符合“未关闭/旧证据不冒充新实测”。

## 3. 仍未修/未验证与阻塞条件

1. **合规实机重跑**：当前 lab 没有预置 AutoPick2，且任务禁止本轮运行改动 lab 第三方目录/清单的旧脚本或自行搭建改变顺序的对照；所以 AutoPick2 四轮（新绑定哈希+新只读样本校验）、无 PKM 退出复测、整套共享键 `DirectOther` 实机计数均未运行。需 Codex 在合规隔离副本预置唯一启用的 AutoPick2、匹配指纹的 `DirectOther` 与新 PKM 包后重跑。
2. **无 PKM 退出异常根因**：历史两次 `0xC0000005 @ UE4SS.dll+0xB0B1B2`（绝对地址不同）尚未做合规对照归因；新运行器能检测并拒绝新转储/覆盖/丢失，但关闭该风险必须等合规实机复测。未归因 PKM、AutoPick2 或 UE4SS 任一方。
3. **正式安装/发布**：未重装、未合并 `main`、未推送、未发布；正式 PKM/正式 AutoPick2/正式 `mods.txt` 只读哈希与基线一致。仍验证边界：实体键鼠/手柄/Steam Input、真实掉落拾取、多人/权限、完整模组组合与运行中热切换未验证。
4. **旧证据**：`proof/dsh-autopick052-r4`、`proof/dsh-autopick052-nopkm` 保留原始文件不改写；新报告不再把它们写成合规新实测。需要新证据目录/新标签来区分返修后的实机验证。

**结论：本轮 Codex 指出的代码、测试、验证器、文档问题已在 Fork 内逐项修复并在离线完成完整构建、TestUI、CTest 11/11、117 项回归与四套离线 Verify；未发现新的编译/静态回归。因合规 lab 前提与任务禁止修改 lab 第三方启用的约束，四轮/无 PKM/共享键实机复测保持“待合规环境”，本轮不合并、不发布、不重装正式环境。**
