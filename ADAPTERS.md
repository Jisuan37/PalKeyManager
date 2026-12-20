# 通用 Lua 跨文件注册（1e7c1de）

保留已支持的绑定身份和已验证的兼容路径。现有识别器无法生成方案时，modules 路径扫描 Scripts 下 Lua 源码中的同步、异步注册标识符。忽略注释和字符串。仅在当前模组 Lua 环境观察注册，支持 pcall、函数转交和嵌套子目录。入口及依赖清单的 SHA-256 在运行时和设置页重新核验。脚本变更后需重新确认原绑定。

会话中 Dyn_1 和 Dyn_2 分别标记同步、异步。动作身份包含注册文件和行号、回调定义文件和行号，并按可用信息补充动作标识。来源不在清单内的回调沿用原行为。重复回执、未匹配快照和指纹失效均阻止编辑。普通 Lua 入口上限 256 KiB，附属脚本最多 64 个、合计 2 MiB，目录深度最多 5 层。模组文件名需符合支持的字符集。独立 DLL 直接读系统键态、游戏内输入轮询和蓝图委托另有输入路径。

# 蓝图转交的动作表与混合输入（本地 6bd819a，未发布）

遇到 AnyKey 时保留蓝图原有事件。若同名 LogicMods 包不超过 64 MiB，且不超过 1 MiB 的主脚本中含有预加载输入模块和键位模块的特征，PKM 会在该模组自己的 Lua 环境跟随首次匹配的 require。源码和 Lua 二进制块都可候选。实际支持取决于能否验证两个模块共享同一套查询接口，检测不依赖模组名称。

原模组同步键位成功后，检查普通快捷键已启用、没有槽位前缀、动作 ID 和原键唯一、原查询逐项一致。最多 64 个动作。仅在该实例查询动作时转换键名，不更改配置表、蓝图、控制器或全局键态。整表检查目标键冲突，允许一次保存两个动作互换，Esc 留给菜单。配置变化或同步失败时停止转换。原模组提示仍可能显示原键。

同步时，若目标组合键不在原键列表中，PKM 还会调用该实例的原始查询。只有返回 nil 才视为空闲。如果查询发现未列出的动作、返回其他值或抛错，本次同步整表沿用原行为。下次成功同步后可重新应用改键。这项检查只覆盖同一实例在同步时能查到的绑定。

进入世界后刷新按键管理页。只有会话、脚本和包的指纹、已校验的注册快照以及最新完整 keymap 回执都匹配，才允许编辑。更改存入 PKM 的 overrides.pkm，完整重启后复核。只有 AnyKey、没有可验证动作表的模组仍沿用原行为。

同一主脚本中的注册和 FName 轮询可分别识别。轮询实际执行后才显示，已观察的注册仍须与顺序和快照一致。新增单个顶层 ExecuteWithDelay 或 ExecuteInGameThreadWithDelay、数字字面量延时、回调中无条件内联注册的识别。小键盘乘、加、减、小数点、除分别使用 MULTIPLY、ADD、SUBTRACT、DECIMAL、DIVIDE。

# 运行时输入来源（本地 7dac1a4，未发布）

新路径沿用 PKM2，保存后需完整重启。只给本次会话能复核的动作提供编辑。DLL 和蓝图使用 route 日志，脚本使用 runtime 计划、site 回执和本轮快照。输入不明确时保留原行为。

- 动态注册支持 main.lua 的同步、异步和 pcall。调用行加索引局部变量或回调捕获的稳定动作标识区分同键项。重复回执会阻止后续编辑。首次改绑后才重复注册的调用保留原键，先前的注册无法追溯撤销。
- 轮询只处理能定位到单行的 FName 键构造，支持字面量和 cfg、config、Config、settings、Settings 的单层字段。允许仅用于查询的局部缓存。支持 IsInputKeyDown、WasInputKeyJustPressed、WasInputKeyJustReleased 和 GetInputKeyTimeDown。替换限定在来源脚本和构造行。只支持单键，禁用传 None。多用途缓存、手柄和系统轮询不参与。
- 原生回调须进入 UE4SS，来源为 Mods 下的模组 dlls/main.dll 或 Pal/Binaries/Win64 下的 DLL。以模块文件指纹、唯一回调类型或函数相对地址及原键核对。首次匹配时在输入锁内移动原登记项，保留卸载元数据。目标键订阅在锁外建立，随后移除临时空回调。禁用项停放在未订阅的保留键 0。相同类型多实例跳过。不能接管绕过注册表直接查询系统键态的 DLL。
- 蓝图为实验路径。仅检查 /Game/Mods 下与同名 LogicMods 包对应的蓝图类，文件不超过 64 MiB。在 EnableInput 期间暂换唯一单键按下委托的键名，返回后恢复类模板。排除 AnyKey、重复键、按下松开配对、修饰键及已有目标键，不提供禁用。route 只表示观察到模板，不能证明游戏已复制委托。原版和增强输入上下文不改。

# 通用 Lua 注册识别（本地 8c88c14，未发布）

优先使用原有专用适配、描述文件或严格的直接注册计划。新路径参考本机 Kupa 0.7.2 的 `discovery.lua` 对同步、异步、`pcall` 和配置引用的区分。PKM 独立实现，运行时不依赖 Kupa，也不写作者配置或工坊文件。

1. UE4SS 报告模组启动后，`inspectDirect` 只读分析该来源的 `Scripts/main.lua`。入口不超过 256 KiB，最多 64 个动作，目录名由 1 至 48 个 ASCII 字母、数字、下划线或连字符组成。扫描忽略字符串、长文本和注释中的伪注册。常规入口支持直接或通过 `pcall` 调用 `RegisterKeyBind`、`RegisterKeyBindAsync`，允许穿插业务代码。具名函数按符号识别，匿名函数使用函数体摘要。类似 `Key[cfg.OpenHotkey]` 的字段仅供显示。
2. 单独支持一个具名局部初始化函数中的同步、字面量按键、独立内联回调。只纳入无条件调用。额外条件分支不能取得改键权限，实际出现额外注册时整组暂停编辑。启动注册和延迟注册混合、回调重复、别名转发不明或无法唯一定位的脚本沿用原行为。
3. `session.log` 记录 `sites` 计划和 `observe` 状态。入口及同层其他 Lua 文件按内容核验，额外文件按 ASCII 文件名排序，最多 64 个、合计 2 MiB。附属文件为空时使用 `-`，否则对每行「文件名、冒号、文件 SHA-256、LF」拼接结果取 SHA-256。PKM2 存储入口与该摘要的组合指纹。扫描不执行被读取的脚本。不覆盖子目录、外部依赖和独立二进制的全部语义。
4. `register.lua` 在模组自己的 Lua 环境里临时包装对应入口，核对调用脚本、调用行、回调首尾行、具名函数身份、键码和修饰位。顶层注册要求主协程，延迟调用须匹配初始化函数和固定组合。原回调仍交给原同步或异步入口，禁用只跳过目标调用。普通注册核对完就恢复入口。延迟动作有已保存的改绑时，包装器会在该 Lua 环境中保留，以便再次进入世界时匹配同一组调用。无关调用原样转交。已交给引擎的早期注册不能撤回，后续调用不匹配时需检查日志并完整重启。
5. 设置页要求同次启动的 `[PalKeyManager] site` 记录与计划一一对应，并按来源及完整组合核对最新带 SHA-256 的快照，包括重复数和 OFF 的缺行。旧日志、同名描述文件、快照遗漏或依赖改变不会授权改键。旧记录保留供恢复。仅看到 `sites` 行表示找到候选。

离线诊断可用 `build\tests\direct_test.exe --inspect <Mods目录> <模组目录名>`。该命令只输出直接计划或候选调用行，不检查启用状态，也不统计 PalScouter、Ring 等独立适配路径。

# AutoPick2 固定适配（本地 main，未发布）

2026-12-19 更新。请通过设置界面编辑。`Set-Keys.ps1` 和通用适配器不接管 `AutoPick2`，包括大小写变体。存在同名 `.pkma` 时暂停专用改键。生成覆盖脚本前再次检查入口、配置和适配器路径，依赖指纹变化时沿用原行为。

同次启动可多次发布快照。新版本写入 LF 格式的 `snapshot.tsv`，并记录 `snapshot rows=N us=T sha256=…`。界面核对最后一次快照状态、行数和可用的 SHA-256，保留旧版无摘要日志的读取能力。最新采集失败时暂停编辑，后续成功即使内容相同也重新报告有效状态，不刷新相同文件的时间戳。

AutoPick2 没有版本号，按完整文件哈希识别。当前审核版本：`Scripts/main.lua` 为 2332 字节，SHA-256 `6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A`；`config.lua` 当前默认值 SHA-256 `2927445AD9C5DC39C28EE166F6668A3B006FDC50A6BDFCC58971398BE6AF6C52`（配置可编辑，按当前字节哈希记入 `session.log`，不固定内容哈希）。主脚本只允许这一精确版本；任一字节变化即无计划并继承原行为。

- **唯一动作**：`ToggleAutoPick`，语义为 `main.lua:72-74` 的内联匿名回调 `function() CDO_ENABLED = not CDO_ENABLED end`（`linedefined=72`，无局部符号）。显示名“自动拾取开关”/“Auto-pick toggle”。不改变半径、循环、初始 `CDO_ENABLED=true` 或配置原文；不修改目标模组文件。
- **配置契约**：`Scripts/config.lua` ≤16384 字节，仅允许字面量表（可为 `return { ... }`，或 AutoPick2 专享的 `local _config = { ... }; return _config` 形式，分号可选），恰好 5 个字段：`DELAY_TIME`、`DEFAULT_RADIUS`、`AUTO_PICKUP_RADIUS` 各为一个非负整数/小数数值（数字与小数点必须连续，不接受指数、十六进制、负号或空白分隔）；`TOGGLE_KEY` 必须是非空、≤40 字节、无 `+` 的单个已支持 `Key` 名（保持大小写，例如 `L`、`F20`、`UP_ARROW`、`NUM_ONE`、`LEFT_MOUSE_BUTTON`）；`TOGGLE_MODIFIER` 必须精确为 `CONTROL`、`ALT` 或 `SHIFT`。空修饰键、`CTRL`、小写、数组/表/布尔/数值、缺失/额外/重复字段、变量引用、函数调用、转义字符串、`load`/`require` 等全部拒绝并继承原行为。`boxPlan` 仍只接受其原有 Profile，不接受 wrapper 或 numeric。
- **运行时校验**：`src/adapter.hpp` 生成一项计划 `{id="ToggleAutoPick", base=<MOD>+<KEY>, local="", line=72}` 并记录 `settings AutoPick2 <configHash>`。保存的覆盖 `Hash` 绑定 `mainHash:configHash` 依赖哈希；`script()` 仅在 `config` 显式请求且该依赖哈希、id、原 base 全等于当前计划时才注入 `register.lua` 包装器（依赖变化保留旧记录但不再生成 wrapper）。`register.lua` 保持原入口条件（原始 C `RegisterKeyBind`、主协程、脚本路径），再核对 `request.from`、实际传入 key、修饰键 bitmask，并核对 AutoPick2 已知闭包特征（唯一布尔上值 `CDO_ENABLED`）而不是只信行号；任一不匹配立即恢复 `_G.RegisterKeyBind` 并原样调用原入口。成功命中只改写本次目标注册的键/修饰表；`OFF` 只跳过本次注册，同键其它回调不受影响。首次不匹配后不再“后来补接管”。新增路径逐级拒绝重解析点/越界，读取异常时继承。
- **Catalog/保存**：`ui/Catalog.cs` 仅当 `AutoPick2` 在 `mods.txt` 启用、`session.log` 含唯一整行 `start AutoPick2`、同来源全部 `settings` 行先验唯一且匹配当前 `config.lua` 哈希、`direct AutoPick2 <固定main哈希> ToggleAutoPick=<base>`、当前 main/config 文件哈希匹配、可信 `config.lua` 字面量解析出的 base 与计划/快照一致，且 `snapshot.tsv` 完整有效（表头/每行字段/来源/kind/VK/完整修饰位）并精确等于该唯一动作时才给 `Editable`；否则保持未知只读，旧覆盖/别名保留。`OFF` 区分“完整快照无目标行”与文件空白/损坏/读取失败；读取某来源失败只降级该来源，不使整个 Catalog 失败。原键/依赖哈希变化时旧记录保留并标 `Invalid/Stale`，不静默迁移。保存仍走 `overrides.pkm` PKM2/PKM1 兼容、校验和、原子替换与后台回读，且原生 `script()` 再次校验依赖 hash/id/base。
- **实测范围（2026-12-17 历史 r4，提交 `fc0edb6`，`proof/dsh-autopick052-r4`；原始证据保留但存在边界/退出缺陷）**：四轮功能上为基线 ALT+L → F20 → OFF → 恢复；**但旧运行器在准备/清理阶段违规复制/删除 lab AutoPick2 并改写/还原 lab `mods.txt`**，且旧弹窗规则不满足完整文案/右按钮约束；`proof/dsh-autopick052-nopkm`（`747a6b5`）在停用 PKM 的两轮退出后各产生 UE4SS 崩溃转储（`0xC0000005`，`UE4SS.dll+0xB0B1B2`，绝对地址不同），原键回调有证据但退出验收未关闭、根因未定。返修（`a4a304c`）已删除第三方写入/还原路径、增加只读预置样本校验、共用退出验收、同键不同来源夹具与验证器反例；返修后的离线完整构建/TestUI/CTest **11/11** 与 `Test-IsolationReview` **117 项**已在干净树通过（日志见 [CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md](CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md)），**实机待合规环境复核**。正式安装尚未重装；未验证实体键鼠、实际掉落拾取、多人、正式组合、手柄/Steam Input 或热切换。

# 0.4.1 注册更新

Lua 只排队并轮询。UE4SS 更新线程复制注册元数据、发布完整快照，再启动一次性辅助程序。缺失、写入失败或容量达到 2048 项时不执行本次请求。相同快照保留时间戳，跨进程首轮会重新发布。观测到新增注册不意味着可以接管。适配仍须具备完整语义和基线证明。若提交时清单修订不再匹配，返回 !5，保留配置和草稿。

# 0.4.0 新增的受限写法

以下入口可静态解析。只在已启动模组的主脚本中匹配，不运行被扫描脚本。常量表只允许标识符字段，值引用 Key 枚举或已知常量。转发函数只允许下例的两个参数原序传递。运行时仍验证调用方脚本、主协程、函数、基线和全组签名。

    local primary = Key.F17
    local bindings = { Open = primary, Close = Key.F18 }
    local function bind(key, cb) RegisterKeyBind(key, cb) end
    local function OpenView() print("Open") end
    local function CloseView() print("Close") end
    bind(bindings.Open, OpenView)
    RegisterKeyBind(bindings.Close, CloseView)

有条件分支、二次赋值、重复字段、未知表项、同一行多个匿名回调或封装内部改写键时不生成计划。tests/Mods/DirectLocal 用于验证。新增支持时请同时维护 tests/direct.cpp 与隔离回调验证。原有 FirstNamedBindV1 的限制仍然有效。

游戏内提交通过本包校验后的程序与匿名管道传递。PKMA1 对照 PKMN1 全表修订、请求摘要与一次性标识，只处理明确变化的行。行号仅在这次完整版本内定位，保存仍使用来源、语义 ID、指纹和原键。辅助程序独立重读 Catalog，拒绝重复、损坏、越权和过期修改。开发导出参数 --native-export 生成的 native.tsv 不作为请求读取。

# 0.3.0 通用直接注册

src/direct.hpp 只解析 256 KiB 以内的启动入口，不执行脚本。允许前置局部函数、字面量局部变量、行注释以及末尾最多 64 条直接调用。例如

    local function ShowNotes() print("Notes") end
    RegisterKeyBind(Key.F13, ShowNotes)
    RegisterKeyBind(Key.F13, {ModifierKey.SHIFT}, function() print("More") end)

具名函数以 Local_ 和局部符号标识。匿名函数以 Anon_ 及函数体 SHA-256 前 128 位标识。配置还保存完整入口指纹、来源、设备、槽位及基线。行号只校验运行时函数声明，序号只供显示。回调同名、同体、同一函数多次注册、入口流程不匹配、外部替换入口、源文件变化时拒绝自动覆盖。只有当前宿主报告实际启动的模组才会尝试扫描。静态子集不支持任意 Lua。额外业务能力仍需审核。对多脚本或有重绑逻辑的来源不要仅为了通过检查而放宽语法。

Palbox Anywhere 0.4.2-rc1 另以入口及依赖指纹、严格字面量配置和运行时局部变量验证。KM 配置是只读来源。相同的主键和修饰键导致选择器在原模组不注册时，整组不接管。

# 0.2 适配补充

PKM2 的读写及校验见 ui/Settings.cs、src/adapter.hpp，入口包裹见 src/register.lua。保留旧格式读取。新增适配时先固定入口及依赖指纹，核实原始参数、语义标识和同步注册路径，补上 tests、显示元数据和匹配失败回退。不要改目标配置或使用匿名回调序号。PalScouter 五项和 Ring 键盘可分别设置，Ring 手柄轮询仍只读。独立 DLL、蓝图、原版上下文需要各自的运行证据。菜单入口见 package/Scripts/main.lua。设计参考 https://github.com/tlechien/Palworld-Undepresso-NativeModOptions 及 https://github.com/UE4SS-RE/RE-UE4SS/tree/30afe5ff 。

以下为 0.1 兼容路径和外部描述文件的约束。

# 适配器与拒绝条件

固定标识由模组目录名、语义动作 ID、Keyboard、UE4SS.RegisterKeyBind、全局启动注册和主槽组成。当前配置 PKM1 仅保存可变来源、入口 SHA-256 和动作差异。第一行是余下 UTF-8、LF 字节的 SHA-256 大写十六进制。键名无法单独识别动作。改键前必须有唯一身份和原始组合。只把原函数交给原入口一次，OFF 不注册。包装器仅限原始主协程，命中后恢复全局入口。异步入口、重复构建和变更的注册函数不接管。

PalScouter 额外限定 config.lua 和原生 DLL。主入口的 action 上值、fn、脚本路径、五项配置表及实际传入的键都参与核验。若不符合则继承。没有第三方配置写操作。

## 可移植的 FirstNamedBindV1

供适配器作者使用。只接受已人工核验的单一、无条件、首个同步注册，main.lua 回调直接捕获名为 action 的唯一 ASCII 语义标识。同一 token 多用、运行时重建、条件或动态加载、模块重定向、存盘时重绑、无法确认是否使用同一协程时不要创建描述文件。框架仅校验指纹与运行时匹配，无法证明任意脚本的唯一性。

在本模组 adapters 目录放入 Source.pkma，单行四个空白分隔字段为 FirstNamedBindV1、Source、已核验 Scripts/main.lua 的 64 位大写十六进制 SHA-256 和 action 标识。文件只含数据，不执行任何表达式。Source 与动作仅限英数和下划线。调用 Set-Keys.ps1 -Adapter Source -Expected NUM_ONE -Target CONTROL+ONE。一次只支持一个生产覆盖，不能把实验夹具的批量模式用于第三方。没有审核描述文件的来源仅作快照。给出适配器不代表已在游戏内验证。

## 隔离测试

只在隔离的无 Palium 环境编译 lab_driver 目标。它只在 game/ 根下存在 pkm-lab-only 且使用 lab/profile 时运行。绝不打进安装包。tests/A 和 B 为 PKMProbeA/B 的 Scripts。lab_driver 使用固定版本的 Handler.cpp、Win32AsyncInputSource.cpp 和 KeyDef 修饰位运算。测试单元内模拟 OS 按键状态，按帧在 UE4SS 更新线程读取本次测试来源的回调，立即释放锁后分发并清空。实际按键硬件、其他输入源、蓝图、Steam Input 不由此验证。主模组只读快照不复制回调。
