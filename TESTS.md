# 2026-12-20 · aac92f2 收尾检查

基线 f38720f。离线证据在 LocalSessions/2026-12-20/final1433。baseline-build.log、audit-build.log 和 audit-ctest.log 记录完整构建、TestUI、CTest 15/15 以及其中的隔离保护回归 178/178，零跳过。实机包清单见 audit-package.txt。只在本地构建，未更新正式安装或发布包。

- 中文模组名的旧宽字符流在写入名称时失败，样本只写了 27 字节。改成显式 UTF-8 后完整写入 40 字节，见 unicode-red.log 和 unicode-green.log。补测中文、非 BMP 字符和非法代理项。中文来源快照读回后仍只允许重命名。
- 备用编辑器在其他入口写入配置后能重新刷新，有本地修改时先保留并提示。启动与编辑端都拒绝校验和正确但多出空记录的配置。见 refresh-red.log、blank-red.log 和 tests/UI.cs。
- tests/input-focus.lua 调用实际 Lua 代码，模拟慢保存、带暂存项的刷新、别名框失焦和短按 Esc。别名按保存端的 48 个 UTF-16 码元校验。24 个双码元表情通过，25 个、内部控制字符和无效 UTF-8 被拒绝，首尾全角空格会去除。见 escape-red.log、refresh-escape-red.log、blur-verified-red.log、alias-red.log 和 input-final.log。
- Get-Keys.ps1 修复五个鼠标键名和组合键筛选。cross/cross.log 对照 95 个基础键和 8 种修饰键组合，共 760 组。C++ 解析及输出、C# 规范化与显示前键名、查询脚本一致，Lua 的虚拟键和引擎键名映射与 C++ 一致。

实机证据在 LocalSessions/2026-12-16/work/evidence 下。隔离环境启用独立 UserDir 和 -NoSteam。Palbox 使用游戏内控件回调保存 K → Ctrl+Alt+Shift+鼠标侧键 1 → 禁用 → K，L 保持原绑定。分发器模拟输入下四轮通知次数为 2、2、1、2。中文搜索框、全角空格别名、取消和撤销均核对控件读数。

audit1433 的严格复验未通过。focus1445 复测仍在主动转移控件焦点前就出现 capture armed=false cancelled=true。focus-retry.log 显示复测进程 32644 于 14:45:30 离开前台，14:45:59 采样时仍在后台，符合取消保护。首轮没有前台记录。两次均缺录键就绪后主动移焦的证据，不视为通过 -RequireFocus。待手动验收时让隔离游戏保持前台，等录键就绪，切出再切回，核对取消和原绑定。实体键鼠、中文输入法候选、画面及真实蓝图委托未验证。按前序范围暂跳过 AutoPick2，历史退出异常未定因。

两组各 4 次启动，Verify-PalboxIsolation.ps1 -MouseChord 显式传入各自 -Proof 均通过。8 次均核对了启动桥接、快照摘要、退出码 0、唯一的 Event loop end 和无新增或变化的转储。每组 10 个包文件与本次构建一致。隔离目录已还原，546 项保护记录无差异，正式 PKM 目录 15 个文件的 SHA-256 均未变化。见 primary-verify.log、retry-verify.log、primary-strict.log、retry-strict.log 和 check.log。

# 2026-12-20 · 1e7c1de 通用注册

证据 LocalSessions/2026-12-20/modules0908。red.log 和 scan.txt 对照 SuperJetpack 从无方案到 modules。build.log 和 LastTest.log 记录完整构建、TestUI、CTest 15/15、178 项隔离回归和 lab_driver。新增合成测试覆盖嵌套脚本、异步、pcall、同键不同动作、外部回调、依赖漂移、重复回执以及注释与字符串。

active.cpp 和 active.log 在独立 Lua VM 重放本机 SuperJetpack 注册片段及 UE4SS 包装逻辑。Alt+G → Alt+侧键 1 → 禁用 → 恢复，Ctrl+Alt+G 始终保留。catalog.log 用 5348 会话四行快照、模拟会话和回放回执验证两项可编辑、独立保存、禁用与恢复回读。legacy.log 对留存的八个样本做四轮回放共 32 轮。均为离线验证。正式 PKM 目录已更新，备份 LocalSessions/2026-12-20/production-091143/original，尚待新版本启动日志和实体输入。

旧会话 PlayerNativeWarp 报告预期 1.0.x、实际 1.1.0，跳过玩法模块。PalEZAdminTools 缺 Scripts/main.lua。Palium 的 F5–F10 为独立 DLL 监听，INI 无按键映射，仍保留只读冲突提示。

# 2026-12-20 · 3fda2c1 修复辅助模块行号

正式环境 9375df6 已隐藏原版列表并保留冲突，但 31012 会话缺少 GodHand、HomeRecall、WhiteCreativeMenu 的 11 条回执。上轮离线回放直接加载模块，漏掉 UE4SS custom_module_searcher 增加的首行。LocalSessions/2026-12-20/helpers0854/red.log 按真实包装复现 GodHand 0 回执。修复后 active.log 八组各四轮、catalog.log 29 项保存禁用恢复通过，包含上述 11 项。CTest 15/15，隔离回归 178/178。完整包已更新到正式目录并校验，旧版在 LocalSessions/2026-12-20/production-085523/original。下次先核对新启动日志里的 site 和实际改键，以上结果为离线回放。

# 2026-12-20 · 正式目录只读诊断与 27a73ba 离线验证

08:37 Steam 正式进程 26176 的 PKM 10 文件与 proof/native052 全部匹配。58 条快照含 BPModLoaderMod 1 条、八个模组 57 条。PalSchema 已启动，快照里无其按键。上轮开发版只给 DepositAllToBox 生成方案。27a73ba 新增七个模组的版本限定适配。

LocalSessions\2026-12-20\active0841 下 red.txt、scan.txt 保存前后扫描，build.log 和 LastTest.log 记录完整构建、TestUI、CTest 14/14、178 项隔离回归、lab_driver，package.csv 记录 10 文件。active.cpp 只在本地 Lua VM 载入已核对脚本的注册片段，模拟游戏依赖、部分配置与注册入口。active.log 八组各四轮，按原键、Alt+侧键 1、禁用、恢复验证回执、入口与回调存在。覆盖 DepositAllToBox 1、PalEZAdminTools 2、PalInsight 3、PalInsightQuickStack 1、PalOK32GodHand 8、PalSSFree34HomeRecall 2、SCWDSpeedHUD 11、WhiteCreativeMenu 1。PalInsight 的 28 条导航、扩展键及鼠标监听继续只读。

check.cs 用真实旧快照、回放生成的回执和模拟会话调用 Catalog、NativeData.CommitRequest，在独立目录保存。catalog.log 验证仅改 QuickStack 的 F5，AdminTools 的 F5 保留。重复向已改的目录提交相同值返回 6，见 catalog-full.log。用新目录执行 check-all.log，29 项逐项保存组合侧键、禁用、恢复并回读通过。此轮没有启动新游戏。仍需核对实际启动的 runtime、observe、site、快照以及重启后实体输入和动作。正式和隔离常驻包均另行核对。

# 2026-12-20 · 69c598d 录键焦点、中文编辑、蓝图嵌套

运行代码 69c598d，复验及附加测试 387f8c2。LocalSessions\2026-12-20\focus0758 下 blue-red.log、input-red.log、capture-red.log 分别复现不同类嵌套被跳过、输入框 Esc 导致页面返回、录键失焦仍在采样。build.log、final.log 和 final-ctest.log 记录完整构建、TestUI、lab_driver、CTest 14/14 及隔离回归 178/178。

- 蓝图按类路径保护重入。模拟反射覆盖 A → B → A 的临时替换与逐层恢复。隔离副本未发现第三方 LogicMods 包。四次 UE4SS 启动都注册 Actor:EnableInput，快照 BPKey_ 共 0 项。没有真实蓝图改键命中证据。
- Palbox 标签 focus0758，原始证据在 LocalSessions\2026-12-16\work\evidence\focus0758。stage0 的 UE4SS.log 确认脚本写入“终端”后焦点保留、录键已就绪、焦点转移到设置入口后出现取消提示。中文别名、取消、撤销通过。控件读数不能验证画面或输入法。离线 input_focus 覆盖直接及子控件焦点下的 Esc、Shift 快捷键暂停与恢复、手柄返回、录键时模拟前台丢失。
- live.log 和 focus.log 记录 K → Ctrl+Alt+Shift+鼠标侧键 1 → 禁用 → K 的保存、重启加载和驱动回调。10 项包指纹匹配，四次退出码 0，各一条结束标记，无转储，已还原，476 项保护记录无变化。独立复验使用 ./tests/Verify-PalboxIsolation.ps1 -Proof ./LocalSessions/2026-12-16/work/evidence/focus0758 -MouseChord -RequireFocus。带此参数时旧 compat0752 因缺焦点证据被拒绝，见 old-rejection.log。
- 人工待测：在合规副本搜索框和别名框用拼音组词，用 Esc 取消候选、Shift 切换输入法，检查页面与语言是否保持，再提交中文并检查搜索和别名。录键就绪后切出窗口再切回，确认取消且原键不变。使用预装独立第三方蓝图样本时，核对 BPKey_ 回执、重进世界、原键与新键及恢复。按用户要求跳过 AutoPick2。

# 2026-12-20 · 6bd819a 动作表冲突和退出检查

证据在 LocalSessions\2026-12-20\compat0752。red.log 复现原查询能找到未列出的侧键动作却被覆盖，以及现场检查接受重复结束行。现在新目标须由同一实例原查询确认空闲，否则整表沿用原行为。现场和留存复验共用退出日志检查，要求唯一完整结束行且无 Lab2 错误。原留存复验已有此限制。build.log、LastTest.log 记录完整构建、TestUI、CTest 13/13、隔离回归 178/178 和 lab_driver。

- 使用当前生成的 embedded.hpp 重新编译 2026-12-19\preview2239\dispatch.cpp，核对 PalSquadAllOut 主脚本和资源包哈希。dispatch.log 中原键、Alt+侧键、禁用、互换、恢复五轮各 12 项动作通过，共 70 次模拟事件。隐藏动作冲突由 direct_plans 的模拟模块覆盖。未在游戏内加载该样本。
- Steam 已运行。Palbox 标签 compat0752，原始证据在 LocalSessions\2026-12-16\work\evidence\compat0752。live.log、verify.log 记录 -MouseChord 四轮及显式 -Proof 复验。核对完整包 10 个文件、设置保存、重启快照和驱动回调，K → Ctrl+Alt+Shift+鼠标侧键 1 → 禁用 → K，L 对照持续有效。四轮退出码 0，各一条 Event loop end，转储前后皆空。还原成功，受保护记录 476 项差异 0。中文别名、取消和撤销通过脚本检查，未验实体输入、画面、输入法或失焦。
- AutoPick2 缺预装样本及启用记录，DirectOther 指纹不符。无 PKM 退出异常仍未复现。真实蓝图回滚也待测。人工步骤见下一节。

# 2026-12-20 · 蓝图写入失败回滚

代码 373639b，证据在 LocalSessions\2026-12-20\bp0738。red.log 复现第二项写入抛错后首项仍被替换。green.log 覆盖抛错、静默拒写、失败不发 seen、下次成功和模板还原。模拟反射仅验证钩子逻辑。若恢复写入本身失败，后置钩子会重试，无法保证引擎复制前恢复成功。

build.log 和 LastTest.log 记录完整构建、TestUI、CTest 13/13、隔离回归 176/176 和 lab_driver。package.csv 记录 dist 的 10 个文件，入口脚本与源码一致。before.txt 和 after.txt 按上轮清单比较 471 个哈希和 5 项存档大小及时间，差异 0。

仅找到一个合规路径。Steam 未运行，AutoPick2 样本和启用记录缺失，DirectOther 只有 F13，两项夹具检查均拒绝。旧 proof/dsh-autopick052-nopkm/without-pkm/UE4SS.log 末尾有 Event loop end，缺退出码和转储对照。LocalSessions 查到的三个 dmp 均为 crash_simulated.dmp。本轮没有启动或安装，未验证新包的设置保存、重启加载、游戏回调、实体输入或画面。

人工验收时在合规副本内选择真实蓝图单键动作，改为侧键并保存，完整重启进入世界，对照原键、侧键与同键其他动作，再重进世界并恢复原键复测。另在录键中切走焦点，返回后检查取消和中文输入。

# 2026-12-19 · 新版隔离回归与退出检查

代码检查点为 `48fcd2a`。构建及审计文件在 `LocalSessions\2026-12-19\keys2307`，各标签的原始证据在 `LocalSessions\2026-12-16\work\evidence\<标签>`。正式安装 0.5.2 的 10 个运行文件按 `proof\native052\package.sha256` 核对。保留原 ZIP 和隔离安装，测试按套还原。

- 先在 `b3e2f34`（运行代码 `5d0461a`）完整构建并运行 `box2309`。四轮 K、F19、禁用、恢复均符合预期，退出和还原成功。独立复验在保护计数 385 小于 447 时拒绝。保留这次失败记录。新运行器增加隔离 Mods 下第三方文件、启用清单、正式模组及工坊资源的指纹检查。保留 447 的复验下限，文件更少的环境仍可能被拒绝。
- `blueprint-red.log` 复现两个单键按下委托改到同一个空闲键时先枚举者生效。修复后先统计同一类中的目标，再处理唯一者。两项冲突都保留原键，独立项照常切换并恢复模板。见 `blueprint-green.log`。测试使用模拟反射，尚缺真实蓝图 EnableInput 命中和重进世界的证据。
- `final.log` 记录完整 Build.ps1、TestUI、CTest 13/13 及 lab_driver。隔离回归执行 176 项，跳过 0。游戏文件版本字段为空，用 Palworld-Win64-Shipping.exe 的 SHA-256 `034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2` 标识。UE4SS v4.0.0 30afe5ff，Win32Async。各模组共存，驱动按来源选择回调，每套单独验证一个动作。
- 修复版四组共 16 次启动，全部用显式 `-Proof` 独立复验。每轮核对 10 文件包、保存校验和链、回调及退出。退出码均为 0，Event loop end 各一次，转储无增减或改变。每组还原成功。`extended-before.txt` 与 `extended-after.txt` 均为 476 项，差异 0，初始 385 条记录也全部一致。
- `audit.ps1` 和 `audit.txt` 逐次对照进程号、sites、observe、带会话标识的 site 回执、脚本指纹和快照。含首组在内共 20 次 BPModLoaderMod Insert 匹配，未出现 runtime、route 或 keymap。未触发 Insert 的蓝图重载动作。

| 标签和样本 | 游戏内保存、重启加载和回调 |
|---|---|
| `mouse2315` · PalboxAnywhere 0.4.2-rc1 | 通过设置列表选 Ctrl、Alt、Shift 和 Mouse 4，保存后重启，快照为 5:458752。依次分发 K、组合侧键、L、裸侧键，候选数 0,1,1,1，通知数 0,1,1,0。禁用时只有 L 触发，恢复后 K 和 L 各一次。还验证取消禁用、中文别名暂存和撤销。运行及复验分别给 Invoke-PalboxIsolation.ps1 和 Verify-PalboxIsolation.ps1 加 `-MouseChord` |
| `panel2318` · PalScouter 0.7.0 | F8 → F14 → 禁用 → F8。附近面板开关日志与分发窗口对应，四轮 HUD 绘制计数 439、504、0、414。Shift+F8 保留 |
| `ring2322` · RingOfMercyToggle 1.1.0 | 数字 5 → F19 → 禁用 → 数字 5。Ring 查找回调按预期触发，存档缺少戒指，未验证实际装备切换。四轮 PalScouter 的数字 5 注册都在，未做两模组同时分发 |
| `box2325` · PalboxAnywhere 0.4.2-rc1 | K → F19 → 禁用 → K。按 K、F19、L、F20 顺序分发，核对各时间窗通知和目标按键快照 |

配置锁定、保存失败回滚、损坏检测和同键冲突模型由 TestUI 验证。游戏内使用原生控件回调及进程内模拟键态。中文别名直接写入输入框。实体输入、输入法候选、失焦取消和画面待验。最短人工复核为在隔离版设置里选“打开终端”，试一次录入中切出窗口，用中文输入法编辑别名，再选 L 检查冲突并撤销。改成组合侧键并保存，重启后按 K、裸侧键和组合侧键，确认只有组合触发。再分别禁用和恢复，每次完整重启检查动作。

AutoPick2 缺脚本和启用记录，DirectOther 仅注册 F13。现有隔离副本也缺 SmartPause、PalSquadAllOut。旧无 PKM 日志能看到 Event loop end，项目内仅有测试生成的 crash_simulated.dmp，正式目录两个转储的时间与历史无 PKM 测试不符。未找到匹配的故障事件。两次历史访问冲突根因待查。合规样本就绪后优先运行 `& .\tests\Invoke-AutoPick2WithoutPKM.ps1 -Tag exitnext01`，按新目录复验，确认退出正常且共享夹具符合要求后再启动四轮。

# 2026-12-19 · 隔离预览 7dac1a4 与新版 5d0461a

本机证据目录为 LocalSessions\2026-12-19\preview2239。两次安装均使用完整构建，未修改正式安装和第三方模组。

| 检查 | 结果及证据 |
|---|---|
| 预览 | preview.log 中界面测试、CTest 13/13 和 lab_driver 通过。Steam 运行且无其他游戏，使用独立 profile、-NoSteam、AppID 1623730、1440×900 窗口。messages.log 记录 22:40:11 加载、22:40:16 BPModLoaderMod 的 Insert 回执、22:40:37 设置入口挂载及 22:40:38 中文按键页读取 64 行，含原版 38 行 |
| 页面数据 | session.log 与 snapshot.tsv 记录 63 条注册。preview-catalog.txt 为退出后通过 --native-pipe zh-Hans 回读的数据，共 16 行 bind、2 行 label、46 行 view。可改键项含 PalScouter 5、RingOfMercyToggle 1、PalboxAnywhere 2、BPModLoaderMod 1 和 Direct 系列样本 7。数据回读不验证画面和实体输入 |
| 退出 | 22:42:36 出现一次 Event loop end，进程结束，未见新 dump。没有采集退出码，不能据此关闭历史退出异常。before.txt、running.txt、after.txt 中 390 项受保护记录相同，含文件哈希及存档大小、修改时间 |
| 新版完整构建 | final.log 和 clean.log 分别对应主目录与 git archive 5d0461a。两次 Build.ps1、界面测试、CTest 13/13、隔离回归 175/175（跳过 0）及 lab_driver 均通过。两套产物中 main.dll 的 .text 一致，Get-Keys.ps1 统一换行后相同，见 sections.txt |
| 脚本与界面 | direct_plans 和 TestUI 覆盖定时注册、同脚本同键的注册与轮询分别改绑、动作表保存、交换、重新读取和恢复。包变更、回执截断、重复动作或目标、管理器未启动或停止、Esc 组合键会阻止相应修改 |
| 真实模块离线验证 | sample.cpp、dispatch.cpp 使用本机 PalSquadAllOut 1.6.3，读入前核对主脚本和同名包的 SHA-256。独立 Lua VM 仅加载原模组的 keybinds 和 input，按现有 INI 在内存设置键位，模拟游戏对象。五轮分别验证原键、将重新集结由小键盘加号改到 Alt+鼠标侧键 1、禁用、与召回全部的小键盘小数点互换、恢复。每轮核验 12 项动作查找和 14 个模拟事件。dispatch.log 覆盖原始事件、排队、动作分发至模拟队伍接口，检查菜单、错误角色、松开和修饰键。有意改变配置和前缀时收到 invalid，原逻辑恢复 |
| 其他输入 | inventory.cpp 仅静态扫描脚本，SmartPause 匹配 Esc、M、B，未验证进世界后的实效。Palium 0.2.1 的 dsound.dll 单独查询 F5 至 F10，未找到可分离的改键接口，保留只读 |
| 新版安装 | 预览退出后才安装 5d0461a。final-package.sha256 的 10 个文件与隔离安装一致，update-before.txt、update-after.txt 仍与初始 390 项一致。previous-pkm、preview-pkm 为两次安装前的备份，保留 culture.txt。新版未启动，隔离副本没有 PalSquadAllOut，尚待验证游戏内动作和实体键鼠 |

# 2026-12-19 · 多种输入路径，7dac1a4

证据在 LocalSessions\2026-12-19\input-paths。没有本轮游戏启动证据。

| 检查 | 结果及证据 |
|---|---|
| 构建 | final.log 和 clean.log 分别来自主目录与 git archive 7dac1a4。两次完整 Build.ps1、TestUI、CTest 13/13、隔离回归 175/175（跳过 0）及 lab_driver 编译都通过。SDK 仍有 C4251 警告。两套 10 文件清单有两处哈希差异，Get-Keys.ps1 统一换行后文本一致，main.dll 的 .text 一致，见 sections.txt。保留各自完整包 |
| 动态注册 | keys.cpp 和 keys.log 在独立 Lua VM 中加载经过指纹检查的本机 Keybinds 主脚本，模拟注册和占用查询。7 个异步动作在第 26 行注册，ObjectDumper 依次为 CONTROL+J、ALT+XBUTTON_ONE、OFF、CONTROL+J。其余 6 个绑定不变。未调用工具动作 |
| 轮询 | direct_plans 覆盖动态语义名、索引表、pcall、缓存与内联查询、配置值变化、鼠标侧键、禁用和非查询用途拒绝。TestUI 覆盖会话、指纹、快照、非法组合键和重复回执 |
| DLL | registry_bindings 加载独立 FreshNative.dll，由固定 SDK Handler 分发测试事件。同键四项中一项转 ALT+F14，一项禁用，两项重复类型保留。裸 F14、Ctrl+F14 不触发目标，元数据保留。原键和哈希不符时回退 |
| 蓝图 | blueprint_bindings 执行生产 Lua 钩子，模拟 EnableInput 前后、嵌套调用、原键恢复与排除条件。未验证 UE 反射可写性、委托复制和游戏实际响应 |
| 环境 | before.txt 和 after.txt 共 111 项一致，正式 0.5.2 十个文件匹配 proof\native052。既有日志为 12 月 17 日 UE4SS 30afe5ff。preflight.txt 显示 Steam 未运行，隔离目录缺 AutoPick2 及启用记录，DirectOther 非预期版本。未改样本 |

实机按 NEXT-PROMPT.md 先验退出。对已预置且符合条件的模组，进入世界后刷新，核对日志与清单。每轮完整重启，用实体键鼠核对原键、新键、错误修饰键和同键的其他动作。再验证禁用和恢复，蓝图只测改键及恢复。切换世界后再次核对。未覆盖画面和失焦取消。

# 2026-12-19 · 通用注册识别与改键，8c88c14

本地证据目录为 `LocalSessions\2026-12-19\generic-keys`。全部验证离线完成，没有游戏启动标签。正式安装未变。

| 检查 | 结果及证据 |
|---|---|
| 基线与失败复现 | `baseline.log` 为 `cbbc5da` 完整构建。新增 FreshMod 测试在旧实现上找不到四个动作，见 `red.log`。仅有顶层识别时，Late-Keys 的两项延迟动作测试也曾失败 |
| 构建 | 主目录及 `git archive 8c88c14` 干净副本均通过 `tools/Build.ps1`、TestUI、CTest 11/11、隔离回归 175/175（跳过 0）和单独编译 `lab_driver`。见 `final.log`、`clean.log`、`guards.txt`。保留 SDK 的 C4251 警告 |
| 包与正式环境 | `package.sha256` 与 `clean-package.sha256` 均为 10 项。Get-Keys.ps1 差一个 CR，DLL 差 69 字节，涉及链接元数据和匿名命名空间标识。两份 DLL 的 211968 字节代码段哈希相同，见 `text-section.txt`。核验时使用对应完整包清单，不混用文件。正式环境 `before.txt`、`after.txt` 的 107 项相同，含运行文件、用户设置、mods.txt 与 Lua 脚本。正式 10 项仍匹配 `proof/native052/package.sha256` |
| 发现与拒绝 | `inventory.txt` 是只读扫描，含停用目录。CTest `direct_plans` 覆盖长注释、伪注册、函数重复、循环、配置、混合入口拒绝、错误来源及修饰位。TestUI 覆盖编辑权限、依赖漂移、跨会话记录、同键计数、缺行、多行、无摘要、来源停用和描述文件冲突 |
| 设置保存与重载 | `pipeline.cpp`、`pipeline.ps1`、`pipeline.log` 用自建 Fresh-Mod 和独立 profile 调用构建出的 EXE 内的 Catalog、NativeData.CommitRequest 与设置回读，模拟兼容标志和宿主日志。三个新 Lua 状态分别加载初始、修改及恢复后的 PKM2。F13 改为 Ctrl+鼠标侧键 1，同键异步回调保留 F13，Shift+L 禁用，恢复后原三项回归。直接调用捕获的回调，未走实体输入、游戏控件和完整管道 |

## 四个本机脚本的离线测试

`sample.cpp` 对四个入口先验 SHA-256，再用固定 SDK 的 LuaRaw 和模拟游戏接口分别创建四个全新状态，执行原键、改绑、禁用、恢复。三份来自隔离副本，SmartPause 仅读取本机入口到内存，设置加载器以关闭测试键的模拟配置代替。没有复制、安装、启用或改写这些模组。见 `sample.log`、`lab-before.txt`、`lab-after.txt`。

| 来源 | 核验动作 | 实际验证边界 |
|---|---|---|
| BPModLoaderMod | Insert → Alt+鼠标侧键 1 | 调用原回调，进入模拟游戏线程。无蓝图重载效果证据 |
| SmartPause 1.3.17 | Esc、M、B → Alt+鼠标侧键 1、F20、F21 | 模拟 possession 和延迟调度。初始化前零注册，初始化后三项，调用三个原回调。未验证实际世界中的暂停和恢复 |
| LineTraceMod | F3 → Alt+鼠标侧键 1 | 核对注册，未执行射线检测 |
| SplitScreenMod | Ctrl+Y、Ctrl+U、Ctrl+I → Alt+鼠标侧键 1、F20、F21 | 核对注册，未新增、移除或移动玩家 |

## 尚缺的验证

`preflight.txt` 确认唯一副本有标记、AppID 1623730、独立 profile，游戏和 UE4SS 指纹匹配。Steam 未运行，无其他游戏会话。AutoPick2 未预置且启用记录为 0，DirectOther 指纹不符。未执行新版本游戏启动、实体输入、焦点、画面或退出验收。历史无 PKM 日志有 Event loop end，仍缺完整退出证据，未在 LocalSessions 找到新的真实转储。旧的两次访问冲突原因待查。

合规环境就绪后先执行 `pwsh -NoProfile -File tests/Invoke-AutoPick2WithoutPKM.ps1 -Tag gkexit01`（先确认标签未使用），按新证据目录复验。随后单独验证四轮改键。针对新路径，在允许的独立环境打开设置，进世界后再次刷新，核对 `sites`、`observe`、`[PalKeyManager] site`、最新带摘要的快照及 OFF。改键后完整重启，用实体键鼠对照新旧键、同键来源、禁用和恢复，再进一次世界并核对正常退出。SmartPause 的测试须使用已预置该模组的合规副本。

# 2026-12-19 · 本地 main 的离线验证

从暂存的源码树导出干净副本，复用固定版本的 RE-UE4SS SDK。`tools/Build.ps1` 完成完整构建、TestUI 和 CTest **11/11**。其中 `isolation_review_guards` 执行 `tests/Test-IsolationReview.ps1` 的 **175 项检查，跳过 0 项**。单独编译 `lab_driver` 通过。驱动不随生产包分发。

- 通过 `NativeData.CommitRequest` 在晚到注册后提交改键并回读配置。最新一次快照失败、行数或指纹不符、同名通用描述文件、配置变化等情况不得产生错误覆盖。
- 用临时目录模拟运行器保存证据，随后直接调用复验逻辑。核对每轮的退出码、唯一的事件循环结束记录、转储变化、10 个包文件、配置校验和、快照与来源计数。覆盖两份旧转储都保留的情况。对照来源 `DirectOther` 的注册和回调按每次按下到释放的时间段核验。
- 复验新目录用 `pwsh -NoProfile -File tests/Verify-AutoPick2Isolation.ps1 -Proof <目录>`。无 PKM 对照用 `Verify-AutoPick2WithoutPKM.ps1 -Proof <目录>`。AutoPick2、Palbox、PalScouter 和 Ring 四个四轮验证器无参数时仅回放各自留存的 r4。显式指定旧 r4 目录须加 `-LegacyR4`。旧无 PKM 对照缺少退出验收记录，当前验证器会拒绝。

本次未启动游戏。下一轮须使用预置且已启用 AutoPick2、符合当前夹具指纹的合规独立环境。复测基线、F20、禁用、恢复及有无 PKM 的退出情况。历史两次 `0xC0000005` 位于 `UE4SS.dll+0xB0B1B2`，原因待查。离线检查不能证明新版本在游戏中正常退出、实体按键生效、画面正确或实际拾取成功。

# DSH Fork · 历史验证记录 · 2026-12-17

初轮证据 `proof/dsh-*052`、第一轮修订证据 `proof/dsh-*-r2` 与两轮复核修订证据 `proof/dsh-*-r3` 保留为历史。**历史 r4 主证据**：AutoPick2 r4 对应提交 `fc0edb6`（`proof/dsh-autopick052-r4`），无 PKM 对应提交 `747a6b5`（`proof/dsh-autopick052-nopkm`）；既有三套中 Palbox / PalScouter r4 对应 `de11c1a`（`proof/dsh-palbox052-r4`、`proof/dsh-palpanel052-r4`），Ring r4 对应 `09feadf`（`proof/dsh-ring052-r4`）。旧文档把三套统一写成 `de11c1a` 及把无 PKM 写成“正常退出”均不正确，详见本文件末尾“返修轮更正”。**当前 2026-12-17 后续返修（代码提交 `a4a304c`，文档提交 `8a6218f`）**：已修复两个 AutoPick2 运行器的第三方写入、共用退出验收、UI 对账/降级、适配路径与配置绑定、Lua 回调身份、四套弹窗规则与验证器；返修后的完整 `tools/Build.ps1`、TestUI、**CTest 11/11**、`Test-IsolationReview.ps1` **117 项**已在干净树通过（日志见 [CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md](CODEX-REVIEW-REPORT-2026-12-17-DSH-REPAIR.md)）；**游戏运行/实机复测仍未执行**，须等合规预置样本环境复核，不能把离线结果当实体验收。

## AutoPick2 受限适配与四轮隔离验证（2026-12-17，当前新增）

- **固定提交与工作区**：功能/测试 `1533ce9`，夹具/校验修正 `fc0edb6`；最终隔离运行 `Harness commit=fc0edb65116a171f4a85e56fd8f5ffd5d58834dc`、`Harness worktree=clean`。驱动由 `LocalSessions\2026-12-17\work\build-driver.ps1` 重新构建，SHA-256 `6ED2D6222F055D00D4258AF107A437A8310E7E4EDFDC7A4151D4681C3296AD35`（`build-driver.log`）。完整包指纹见 [proof/dsh-autopick052-r4/package.sha256](proof/dsh-autopick052-r4/package.sha256)。
- **完整构建（`fc0edb6`）**：`pwsh -NoProfile -Command '& "./tools/Build.ps1" -UE4SS "D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\UE4SS.dll"'` 退出 0；日志 [build.log](proof/dsh-autopick052-r4/build.log)。修正文档后另有 `ee3e270`/`1a77545` 归档的 [build-final.log](proof/dsh-autopick052-r4/build-final.log)（同一历史 11/11 结果，索引不是新返修补丁的构建）。`TestUI` 历史输出 `Native request validation and atomic save OK`、`Unknown labels OK`、`AutoPick2 catalog and permissions OK`、`UI tests passed`。**历史 CTest 11/11**；历史 `isolation_review_guards` 92 项中 AutoPick2 专属变异探针实际为 **21 项拒绝 + 基线正例**（旧字段“14 项”有误）。**返修后**已在干净树重跑完整 `tools/Build.ps1`：`TestUI` 另输出 `AutoPick2 path/reparse guards OK`、CTest **11/11**；`Test-IsolationReview.ps1` 实际 **117 项**全过（见 repair 报告与 `LocalSessions\2026-12-17\work\build-repair-clean.log`、`test-isolation-review-repair-clean.log`）。
- **隔离四轮（Tag `apickr4`，`proof/dsh-autopick052-r4`，每次完整重启）**：
  - 命令：`pwsh -NoProfile -Command '& "./tests/Invoke-AutoPick2Isolation.ps1" -Tag apickr4 -TimeoutSeconds 180'`；成功输出四行 `Stage 0..3 OK` 与 `All four stages passed; protected files before=448 after=448 changes=0`。
  - **Stage 0 基线**：启动无 override；UI 将“自动拾取开关”暂存为 `F20` 后应用保存，驱动按键 `ALT+L, F20, ALT+L, F20`；候选数 `1,0,1,0`；snapshot `76:262144`；overrides 精确 `PKM2\nAutoPick2 6B4D…E76A ToggleAutoPick ALT+L F20 -\n`；CDO 每键窗口稳定值 `160,160,5000,5000`。
  - **Stage 1 改键生效**：启动加载 F20；UI 选择“禁用此动作”；驱动同序列；候选数 `0,1,0,1`；snapshot `131:0`；overrides `… ALT+L OFF -\n`；CDO `5000,160,160,5000`（仅 F20 触发真实回调）。
  - **Stage 2 禁用 + 恢复原键**：启动为 OFF；UI 恢复原始按键并保存；候选数 `0,0,0,0`；snapshot 无 AutoPick2 行；overrides 仅 `PKM2\n`；CDO 全 `5000`（OFF 轮原键/新键都不触发），随后保存恢复。
  - **Stage 3 恢复验证**：启动为空配置；无 UI 保存动作；候选数 `1,0,1,0`；snapshot `76:262144`；CDO `160,160,5000,5000`（原键恢复生效，F20 不触发）。
  - 每轮 `autopick-result.txt` 记录 `cdo_samples=56`、`cdo_final` 与预期末窗口一致；`session.log` 启动 `config` 校验链、`settings AutoPick2 292744…6C52`、`direct AutoPick2 6B4D…E76A ToggleAutoPick=ALT+L`、请求行与 `adapter AutoPick2` 状态逐轮匹配；UI `saved caption` 与 `native rows=65 game=38 zh-Hans` 回读均通过。`dismissed_login_dialogs=4`/轮：Steam 离线登录失败与网络错误提示仅在本隔离夹具内，确认文本匹配已知错误文案、无问号、左按钮明确为 `OK` 时窄允许关闭；未知/询问/非 OK 双按钮仍拒绝（`Test-IsolationReview.ps1` 的 Lua mocks 覆盖）。
  - **还原核对（历史）**：`post-restore.txt` 为 `restore=verified`、`protected_before=448`、`protected_after=448`；正式安装（含正式 `AutoPick2`、正式 `mods.txt`）、工坊、用户配置、存档哈希前后无变化。**但运行器在准备/清理阶段实际复制并删除/还原了 lab AutoPick2 与 lab `mods.txt`**（r4 摘要 `preexisting=False`；lab mods.txt 哈希 `902ACA50…E366A` → `977D34C6…E6CC0`），只改 PKM 的叙述遗漏了这些路径；最终哈希相同不能证明期间未写入。保留原始证据，返修已删除全部相关写入/删除/还原路径。
- **离线复核**：`pwsh -NoProfile -File tests/Verify-AutoPick2Isolation.ps1 -Proof D:\Projects\PalKeyManager-DSH\proof\dsh-autopick052-r4` 四阶段通过；`Test-IsolationReview.ps1` 92 项全部通过（含 AutoPick2 基线正例与错源、坏 config、缺 UI/回读日志、缺末尾 LF、缺驱动阶段、不完整驱动、错键、错候选数、缺 Event loop end、还原失败/缺失/计数不符、摘要追加错误、CDO 末值/缺最终采样、错修饰位、错 snapshot、缺 settings、native rows=64 等拒绝）；验证器旧阈值对旧证据不再默认接受。
- **证据口径与限制**：驱动候选数是 `engine.process_event()` 前同键注册候选数，不是执行次数；真正行为由窗口内 AutoPick2 回调造成的 DropItem CDO `PlayDestroyFXPlayerRange` 160↔5000 变化、UI 保存回读和重启后状态佐证。夹具进入隔离世界后只读调用 `LoadAsset` 加载 DropItem 资源以读取 CDO（生产 PKM 不加载/不写游戏资源）。本证据不等同实体键鼠、真实掉落拾取、多人、正式安装组合或热切换验收；正式安装未重装本轮包，详见 [DSH-PROGRESS.md](DSH-PROGRESS.md)。

### 无 PKM 独立启动（有效覆盖存在，`proof/dsh-autopick052-nopkm`）

- 命令：`pwsh -NoProfile -File tests/Invoke-AutoPick2WithoutPKM.ps1 -Tag nopkma5 -TimeoutSeconds 180`；固定提交 `747a6b5f34a17734356a4e7bee5a46cfa33c120d`、`Harness worktree=clean`。
- **功能结果**：隔离 lab 中放入有效旧格式 `overrides.pkm`，第一次有 PKM 启动 F20 生效（候选 `0,1,0,1`、snapshot `131:0`、CDO `5000,160,160,5000`）；停用 PKM 后第二次启动原键 ALT+L 生效、F20 不触发（候选 `1,0,1,0`、CDO `160,160,5000,5000`），PKM 目录文件字节/mtime 未变化。**但退出验收失败**：两次 `without-pkm` 运行在 `Event loop end` 后均产生 UE4SS 崩溃转储（`0xC0000005`，`UE4SS.dll+0xB0B1B2`，两个进程绝对地址不同）；旧脚本只看退出码与日志，未检查新增转储，错误写入“通过”。同时旧脚本也创建/删除 lab AutoPick2 并改写/还原 lab `mods.txt`。**原键回调有证据，退出稳定性未关闭、根因未定**；旧 `without-pkm/snapshot.tsv` 是停用后保留的旧文件副本，不是本轮新快照。保留原始证据；新脚本已去掉第三方写入并逐轮校验退出转储/结束日志/错误标记及锁/Steam/UserDir/-NoSteam/隔离标志/steam_appid/WorkshopRootDir/路径链/完整包/指纹，待合规环境复测。

### 既有三套代表模组当前版复跑（r4，离线 Steam 环境；Ring `09feadf`，Palbox/PalScouter `de11c1a`）

- 为确认共享 `script()`/UI/Catalog/解析器改动未回归，并适配 Steam 离线已知登录错误（仅四套夹具统一窄允许已知文案+无问号+左按钮明确 OK；未知/询问/其它双按钮仍拒绝），重新完整四轮重启三套既有模组；生产源码/正式安装未变。完整日志见 [proof/dsh-ring052-r4/run.log](proof/dsh-ring052-r4/run.log)、[proof/dsh-palpanel052-r4/run.log](proof/dsh-palpanel052-r4/run.log)、[proof/dsh-palbox052-r4/run.log](proof/dsh-palbox052-r4/run.log)。
- **Ring**（Tag `r4ringa`）：`Stage 0..3 OK`，候选 `1,0,0`/`0,1,0`/`0,0,0`/`1,0,0`；snapshot `53:0`/`130:0`/空/`53:0`；保护 448→448；`Verify-RingIsolation -Proof proof/dsh-ring052-r4` 通过。
- **PalScouter**（Tag `r4panelb`）：候选 `2,0,2,0`/`1,1,1,1`/`1,0,1,0`/`2,0,2,0`；HUD DrawText 合计 `574/608/0/506`；snapshot `119:0`/`125:0`/空/`119:0`；保护 448→448；`Verify-PalScouterIsolation -Proof proof/dsh-palpanel052-r4` 通过。
- **Palbox Anywhere**（Tag `r4boxa`）：候选 `1,0,1,0`/`0,1,1,0`/`0,0,1,0`/`1,0,1,0`；通知 `2/2/1/2`；snapshot `75:0,76:0`/`76:0,130:0`/`76:0`/`75:0,76:0`；保护 448→448；`Verify-PalboxIsolation -Proof proof/dsh-palbox052-r4` 通过。
- `Verify-*` 默认证据已指向 r4（r3 保留历史）；历史 `Test-IsolationReview.ps1` 以 r4 为基线完成 **92 项**（含 AutoPick2 基线正例及 **21 项** AutoPick2 专属拒绝探针；另有通用探针；旧文 32+/14 项口径已按实际脚本更正）。返修后新增回归已在离线实际运行 **117 项**全过；实机待合规环境复核。

## 二轮复审收尾与 r3 重跑

- **弹窗识别收窄**：`titleKnownPatterns` 只保留已知错误码/完整文案（`ConnectLoginNoEAS`、`empty auth token`、`网络错误发生`、`當前無法使用多人遊玩功能` 等）；拒绝含 `?`/`？` 的询问与左右双按钮选择题。回归新增 `Enable multiplayer features?`、带错误码问句、双按钮已知文本三个反例，确认数均为 0。
- **还原双文件核对**：共享 `Assert-RestoreArtifacts` 同时核对 `summary.txt` 与 `post-restore.txt`，要求各 1 条 `Restore verified:`/完成行、完成行为摘要最后内容且位于还原行后；`post-restore.txt` 必须 `restore=verified`、`protected_before == protected_after >= 447` 并与摘要一致，出现 `RESTORE FAILED`/`FAILED:` 即拒绝；新增 15 项相关变异拒绝检查。
- **运行器边界统一**：Palbox 补齐 `workshop` 存在性与整树 reparse 检查；三套 Tag 大小写敏感且限 3–24 字符（与 driverPath 一致）；显式 `-Lab` 只接受 `2026-12-16`/`2026-12-17` 两个已核验日期。
- **固定提交与指纹**：r3 摘要含 `Harness commit=866432e…`、`worktree=clean` 及 invoke/common/fixture/driver 的 SHA-256（详见 [DSH-PROGRESS.md](DSH-PROGRESS.md)）。
- **r3 结果**：
  - Palbox `c866palbox`：候选数 `1,0,1,0`/`0,1,1,0`/`0,0,1,0`/`1,0,1,0`，通知 2/2/1/2 按 K、F19/L、L、K/L 窗口分配；保护 447→447 变化 0。
  - PalScouter `c866palpanel`：候选数 `2,0,2,0`/`1,1,1,1`/`1,0,1,0`/`2,0,2,0`；HUD DrawText 窗口合计 476/599/0/568（末窗均 0）；`dismissed_login_dialogs=0`；保护 447→447 变化 0。
  - Ring `c866ring`：候选数 `1,0,0`/`0,1,0`/`0,0,0`/`1,0,0`；动作窗口 0/1/无/0；保护 447→447 变化 0；`driver_logs_left=`。
- 三套 r3 证据均 `Restore verified` 且离线复核 4/4 通过。以下 r2 详细记录为第一轮修订历史（其数值口径仍有效；r3 的差异仅在 PalScouter HUD 计数值与登录弹窗计数）。

## 统一修订

- 隔离入口：新增 [tests/Isolation.Common.ps1](tests/Isolation.Common.ps1)；三个 `Invoke-*Isolation.ps1` 共用独占锁、逐级路径链/整树 reparse 拒绝、preflight/每轮 deploy/launch/restore 前复查、安全备份/精确还原；Palbox 不再写回 `PalboxAnywhere.log`，仅采集；成功摘要只在还原复核与受保护状态对比通过后写 `Restore verified:` 与 `All four stages passed; ...`，还原失败写 `RESTORE FAILED: ...; lab NOT restored; backups kept...` 并保留备份。
- 弹窗：三个 Lua 夹具 `titleReady()` 仅登录地图 `/Game/Pal/Maps/Login/PL_Login` 且识别到已知网络提示文本时才 `OnShortcutConfirm()`；未知弹窗、非登录地图、无法识别时确认数 0 并输出节流诊断。
- 计数口径：驱动 `driver.txt` 的数值是同键注册候选数（`engine.process_event()` 前采样，非执行次数）；动作执行由模组日志、通知、HUD `DrawText` 等分别佐证。前文旧记录中的“回调计数”均按此口径理解。
- 配置/日志：所有 `overrides.pkm` 按原始字节校验（精确正文、末尾 LF、无 CR、校验和）；stage0/1 只允许精确单条记录，stage2/3 只许空 `PKM2\n`；`session.log` 启动 `config` 与上一轮保存校验和串联；前 3 轮要求 `manager entered`、`saved caption=`、`options entry attached` 与至少 2 次 `native rows=64 game=38 zh-Hans` 回读；stage3 无保存日志。受保护清单显式覆盖正式完整包与 `overrides.pkm`，计数 447。
- 驱动路径：`tests/host.cpp` 的 `driverPath` 仅接受 `driver-<tag>-stage<0..3>.txt`，非法名称/超长/多行/已存在目标拒绝加载且不截断已有文件（隔离注入 `pkm-lab-only` 验证 `pkm-lab-only` 与 `driver.txt` 字节未变）。
- 合并入口：`NEXT-PROMPT.md`/`PROGRESS.md` 恢复为 `main@2bdc9da` 原交接文件；Fork 进展见 [DSH-PROGRESS.md](DSH-PROGRESS.md)。`Invoke-*` 支持项目 `LocalSessions\2026-12-16|17\work\lab` 自动/`-Lab` 选择并保留路径防护；Lua 守卫同时接受主仓库与 Fork 目录。

## Palbox Anywhere 四轮（r2）

- 夹具：[palbox-launch.lua](tests/palbox-launch.lua)；启动脚本：[Invoke-PalboxIsolation.ps1](tests/Invoke-PalboxIsolation.ps1)；离线复核：[Verify-PalboxIsolation.ps1](tests/Verify-PalboxIsolation.ps1)；证据：[summary.txt](proof/dsh-palbox052-r2/summary.txt)、[package.sha256](proof/dsh-palbox052-r2/package.sha256)。
- 目标：Palbox Anywhere（脚本 0.4.2-rc1）`OpenKey=K`、`SelectorKey=L`，只改「打开终端」为候选 `F19`；驱动注入合成键 `K(75) → F19(130) → L(76) → F20(131)`，仅筛选该模组注册回调；每轮均有完整时间戳驱动帧（18 行）。
- 第 1 轮（基线）：无配置启动（`config inherit`）；候选数 `1,0,1,0`，通知 2 次且按时间窗分别落在 K、L 窗口（`[1,0,1,0]`）；快照 `75:0,76:0`；原生 UI 选 F19/暂存/应用/确认并回读 F19；保存后 exact 单条 `F19 -`，校验和 `3513B59D…`。
- 第 2 轮（改键）：启动校验和衔接上轮；候选数 `0,1,1,0`，通知 2 次落在 F19、L 窗口（`[0,1,1,0]`）；快照 `76:0,130:0`；请求 `Local_handle_open_key K -> F19 requested`；UI 禁用并保存，exact 单条 `K OFF -`，校验和 `AA380AAE…`。
- 第 3 轮（禁用）：启动衔接上轮；候选数 `0,0,1,0`，通知 1 次仅 L 窗口（`[0,0,1,0]`）；快照仅 `76:0`；请求 `K -> OFF requested`；UI 恢复原始按键并保存，空 `PKM2\n`，校验和 `7E35EC9F…`。
- 第 4 轮（恢复）：启动衔接上轮；候选数 `1,0,1,0`，通知 2 次分别 K、L（`[1,0,1,0]`）；快照恢复 `75:0,76:0`；空 `PKM2\n`；未再改写。
- 四轮独立进程正常退出，无 `[Lab2] error`，`Event loop end` 存在；`dismissed_login_dialogs=0`（本次在线）；`Restore verified`，受保护文件 447→447 变化 0。离线复核 4/4 通过。边界同初轮：无基地，仅证明回调、通知及 L 独立，不证明真实终端界面；未测实体输入。

## PalScouter 面板动作四轮（r2）

- 夹具：[palscouter-launch.lua](tests/palscouter-launch.lua)；启动脚本：[Invoke-PalScouterIsolation.ps1](tests/Invoke-PalScouterIsolation.ps1)；离线复核：[Verify-PalScouterIsolation.ps1](tests/Verify-PalScouterIsolation.ps1)；证据：[summary.txt](proof/dsh-palpanel052-r2/summary.txt)、[package.sha256](proof/dsh-palpanel052-r2/package.sha256)。
- 目标：PalScouter 0.7.0「Toggle nearby panel」，原键 F8，候选 F14，驱动键 `F8(119) → F14(125) → F8 → F14`；全程含禁用轮校验 18 行完整驱动帧与候选数；快照 `119:65536`（SHIFT+F8）四轮始终保留。
- 第 1 轮（基线）：启动 `config inherit`；候选数 `2,0,2,0`；快照含 `119:0` 不含 `125:0`；ON 窗口 0（按键 1），OFF 窗口 2（按键 3）；14 个 HUD `DrawText("NEARBY PALS")` 窗口合计 470，末窗 0；UI 选 F14 保存并回读，exact 单条 `F8 F14 -`（`C3D8D0C0…`）；真实遇到并识别关闭 1 条已知离线登录网络弹窗（`dismissed known offline login dialog count=1 total=1`）。
- 第 2 轮（改键）：启动衔接上轮；候选数 `1,1,1,1`；快照含 `125:0` 不含 `119:0`；ON 窗口 1（按键 2）、OFF 窗口 3（按键 4）；HUD 合计 602，末窗 0；请求 `TogglePanel F8 -> F14 requested`；UI 禁用保存，exact `F8 OFF -`（`9E762917…`）。
- 第 3 轮（禁用）：启动衔接上轮；候选数 `1,0,1,0`（F8 的 1 来自 SHIFT+F8 仍注册）；快照 119/125 均无；ON/OFF 均 0 条，14 窗全部 0；请求 `F8 -> OFF requested`；UI 恢复原始按键保存，空 `PKM2\n`（`7E35EC9F…`）。
- 第 4 轮（恢复）：启动衔接上轮；候选数 `2,0,2,0`；快照恢复 `119:0` 不含 `125:0`；ON 窗口 0、OFF 窗口 2；HUD 合计 490，末窗 0；空 `PKM2\n`；未改写。
- 四轮独立进程正常退出、无错误日志；`Restore verified`，受保护文件 447→447 变化 0；离线复核 4/4 通过。边界：HUD 计数为 `DrawText` 调用，不等于像素/帧率/人眼画面；未覆盖实体键鼠/手柄/Steam Input、其他配置全局冲突与其他四个动作。

## Ring of Mercy Toggle 键盘四轮（r2）

- 夹具：[ring-launch.lua](tests/ring-launch.lua)；启动脚本：[Invoke-RingIsolation.ps1](tests/Invoke-RingIsolation.ps1)；离线复核：[Verify-RingIsolation.ps1](tests/Verify-RingIsolation.ps1)；证据：[summary.txt](proof/dsh-ring052-r2/summary.txt)、[package.sha256](proof/dsh-ring052-r2/package.sha256)。
- 目标：Ring of Mercy Toggle v1.1.0 的 `ToggleRing`，原键 `FIVE`（顶行 5，VK 53），候选 F19，对照 F20；驱动键 `5(53) → F19(130) → F20(131)`，进入世界等待 12 秒后发键；每轮校验 14 行完整驱动帧与候选数。
- 第 1 轮（基线）：`config inherit`；候选数 `1,0,0`；快照含 `53:0`，不含 `130:0`/`131:0`；`[RingOfMercyToggle] no Ring of Mercy found` 在按键窗口 0；UI 选 F19 保存回读，exact 单条 `FIVE F19 -`（`53E67E16…`）。
- 第 2 轮（改键）：启动衔接；候选数 `0,1,0`；快照含 `130:0`，不含 `53:0`/`131:0`；动作日志在窗口 1；请求 `ToggleRing FIVE -> F19 requested`；UI 禁用保存，exact `FIVE OFF -`。
- 第 3 轮（禁用）：启动衔接；候选数 `0,0,0`；快照无 53/130/131；无 Ring 动作日志；请求 `FIVE -> OFF requested`；UI 恢复原始按键保存，空 `PKM2\n`。
- 第 4 轮（恢复）：启动衔接；候选数 `1,0,0`；快照恢复 `53:0`；动作日志在窗口 0；空 `PKM2\n`；未改写。
- 四轮独立进程正常退出、无错误日志；`Restore verified`，受保护文件 447→447 变化 0；`post-restore.txt` 与摘要如实记录 `driver-r5ring-stage1..3.txt` 因 NVIDIA `nvngx_update` 短暂占用而留在忽略 lab（包/profile/inspector/lab driver/共享标记已校验还原）。离线复核 4/4 通过。边界：世界无 `Accessory_Nonkilling`，仅证明键盘注册、改键、禁用、恢复及真实回调执行；未验证实际摘戴、HUD 指示、战斗留 1 HP、`LB+L3` 轮询、实体输入或完整模组组合。

# 0.5.2 · 2026-12-17

运行 `tools/Build.ps1` 全量打包，运行 [6 项 CTest](proof/native052/build.log)。使用独立游戏副本、独立用户目录、`-NoSteam` 和项目测试夹具，从设置菜单进入管理器。每次核对 session.log 中的版本和[完整包 10 项 SHA-256](proof/native052/package.sha256)。下列记录来自本版新启动的进程。

- [界面回归](proof/native052/polish.log)按原生按钮回调展开、收起、搜索 BPModLoader、查看仅可重命名的 Insert、编辑 PalScouter、选择 F14、暂存、取消保存、打开恢复提示、撤销并离开。确认弹窗父节点为设置根画布，全锚点、零偏移，层级高于设置面板。复用时只为保存显示小字，退出移除弹窗。
- [像素复核](proof/native052/pixels.log)来自引擎 `Shot showui` 原始 PNG，按界面语言、搜索框、刷新、表头、首个按键行依次读取左侧颜色边界。1440×900 五处均为 x=453，1280×720 五处均为 x=403。按弹窗四角白色短线的外包框计算中心，计入像素宽度。[中文](proof/native052/save.png)为 (720, 450.5)，[英文](proof/native052/save-en.png)为 (640, 480)，分别对应 1440×900 和 1280×960。
- [布局](proof/native052/layout.log)核对原生行和双键槽、字体大小 14、行高 46、底部间距 4、两个滚动祖先。1280×720 聚焦末行后进入详情并返回，焦点恢复到 Toggle HUD，偏移保持在 4029.37 的滚动末端。还验证了手柄标签、筛选和英文键盘选键。
- [编辑](proof/native052/edit.log)保存并重新打开，直接读取预览行右侧的 F14 和别名，再验证恢复与撤销。[异常处理](proof/native052/guards.log)核对 Shift+F14、过长别名、晚到注册、来源变化时拒绝保存并保留草稿。该用例中的 `!5` 是预期拒绝。
- [生命周期](proof/native052/cycle.log)切换原版页面保留草稿，重复进入退出 5 次并回收后，设置行、通用按钮和容器计数从基线 241/22/116 回到 241/22/116。该观察不能排除长时间使用中的内存问题。
- [压力测试](proof/native052/stress.log)增加 400 个空回调。刷新后 422 ms 读到 107 行，2928 ms 读到全部 485 行，可滚动到 24075.04 的末端。折叠和展开各 4 ms，搜索 5 ms。计时覆盖脚本调用与控件可见性采样，未测画面帧率。

- [语言与撤销](proof/native052/preferences.log)核对设备语言、简体中文和 English，撤销后滚动位置、搜索词和行对象保持不变。[再次启动](proof/native052/restart.log)读回 English，恢复设备语言，原版界面语言保持 zh-Hans。

8 次隔离启动均正常退出，每次比对 439 个文件无变化。测试调用游戏控件、焦点与滚动接口。未注入全局按键，未实测实体鼠标、键盘、手柄、失焦自动取消、正式游戏全模组环境或重启后的实战回调。未启动正式游戏。

# 0.5.1 · 2026-12-16

旧版隔离副本 `ui50select51` 复现主列表取消后内层容器子项从 3 个变为 2 个。新版使用同一套隔离路径和保护条件，完整构建后执行 [6 项 CTest](proof/native051/build.log)。新增回归覆盖简体与繁体中文、英文、日文、无效标识、旧语言缓存、无效偏好、写入失败、Shift 单键、连按、组合键与失焦状态机。

- [首次启动](proof/native051/preferences.log) 在无 language.txt 的副本中核对设备语言、简体中文、English、原版图标和底栏位置。两条暂存记录一次撤销后仍是原控件，滚动偏移保持 630。搜索中撤销保留关键词。无修改时点击目标隐藏，禁用回调不会退出。
- [下一次启动](proof/native051/restart.log) 独立进程读取 English，原版语言始终为 zh-Hans。切回设备语言后管理器恢复中文，离开时底栏容器数量复原。
- [布局](proof/native051/layout.log) 对比三种分辨率、两种设备标签及末行焦点和偏移。[保存和撤销](proof/native051/edit.log) 测试跨语言保留搜索与草稿，保存 F14 和别名、重开回读、暂存恢复后再撤销，最后应用全部恢复。
- [页面切换](proof/native051/cycle.log) 核对原版页面、草稿和五次重复进出。[异常处理](proof/native051/guards.log) 核对旧请求拒绝与草稿保留。[压力测试](proof/native051/stress.log) 增加 400 个空回调，检查分批创建和过滤。

早期候选包的压力测试出现一次 UE4SS 注册表回调错误，随后一次复测通过，再一次在 IsValid 调用时退出管理页。原始记录留在本地 work/evidence 下的 ui50r51stress、ui50re51stress 和 ui50again51stress，未安装该包。移除原有每 750 毫秒的独立语言轮询，改用页面事件与主更新流程。新完整包连续两次通过 485 行测试，加载耗时分别为 [2939 毫秒](proof/native051/repeat.log) 和 [2952 毫秒](proof/native051/stress.log)。完整日志未再报同类错误，现有证据不足以确认唯一原因。

游戏内驱动仅调用控件和焦点接口，Shift 状态机用离线键态测试。没有注入按键，未验收实体键盘、鼠标、手柄、输入法冲突、自动失焦取消和完整模组组合。静态画面见 [NATIVE-UI.md](NATIVE-UI.md)。正式游戏不用于实验。

# 0.5.0 · 2026-12-16

按 [原生设置页](NATIVE-UI.md) 查看同一完整包的画面对照和实测数值。先运行 `pwsh -File .\tools\Build.ps1`，Release 构建及 [CTest 5/5](proof/native050/build.log) 通过。另行执行的 `tests/Verify-Native.ps1` 仅复核历史版本留存证据。

本机使用项目下 `LocalSessions/2026-12-16/work` 的隔离副本。运行前核对 Steam 已运行且没有游戏会话，检查专用路径、`pkm-lab-only` 为 `isolated`、`steam_appid.txt` 为 `1623730`，使用独立 `-UserDir`、`-NoSteam`、`-NoSound`。本地 `suite050.ps1` 使用互不重复的标签，逐次调用 `ui050.ps1` 和 `run2.ps1`，每次先核对十项完整包，再启动独立进程，正常退出后核查日志和外部指纹。测试只在标题界面进入设置。五次启动均返回 0，各自对比 431 项无变化，单独复核了实际加载版本、[十项包指纹](proof/native050/package.sha256) 和各场景结束标记。

[测试脚本](tests/native-page.lua) 合并了旧布局、编辑和刷新夹具。仓库内默认禁用，仅在项目自有的隔离 PKMInspector 副本中将 `scenario` 设为下表的值。禁止放入正式游戏。此次结束后已把隔离副本的夹具切回禁用，归档测试产生的空配置。

| 场景 | 本机留存目录名 | 结果 |
|---|---|---|
| layout | ui50rclayout | 三种视口，对照原生控件与槽，焦点跟随、返回恢复、键鼠和手柄切换、列表选键与取消确认 |
| edit | ui50okedit | 复用原行，搜索词和草稿跨刷新及语言切换保留，别名和 F14 保存并重开页面回读，取消和全部恢复生效 |
| cycle | ui50okcycle | 原版页面切换、五次进出、动作表对象和导航还原，回收后抽样计数回到基线 |
| stress | ui50okstress | 额外 400 个空回调，485 行滚到底，折叠、展开和搜索后首行对象仍复用 |
| guards | ui50verifiedguards | 预览 Shift+F14，拒绝 49 字别名，注册变化后拒绝过期应用请求并保留草稿。日志中的 `!5` 符合预期 |

早期手柄组合键含空白，已修正并复测。首次 guards 测试误选了包含「应用」的说明文字，收紧测试的按钮选择条件后重跑通过，正式包指纹未变。未验证真实按键、手柄、失焦自动取消或此包带有效覆盖配置重启后的实战回调。旧版本的独立世界记录不能替代本版本测试。

[安装复核](proof/native050/installed.log) 单独比较了 430 项外部文件，包含正式存档与配置、游戏 EXE、UE4SS、其他模组和工坊相关文件，排除管理器自身目录，差异为零。此清单与隔离运行时的保护范围有别。

## 历史记录

# 0.4.1 · 2026-12-16

本轮在上版独立游戏副本和专用 UserDir 中运行。已迁入工程的 LocalSessions 不打包。测试不使用 Computer Use。所有按键行为验证均来自隔离分发器的合成键态和游戏内回调，不代表物理硬件。运行 tests/Verify-Native.ps1 只复核历史证据。

- lateBefore 复现启动后注册 F23、刷新仍然缺失。lateAfter 修复验证及 refresh041 最终复验。F23 延迟注册后刷新能显示，允许重命名，改键仍只读。第二次刷新记录保持。暂存别名后再注册 F24，应用收到预期的 !5 版本冲突，手动刷新后草稿保留。!5 是本例唯一预期错误。
- measure041 在 1280×720 发现英文键鼠按钮高度超出，在 1707×1067 发现长中文别名超出。layout041 使用相同按键页和游戏提供的尺寸，在 1707×1067、1280×720、1440×900 三种视口、0.889、0.667 和 0.75 三档 UI 缩放下检查了五个场景。检查可见标签预期尺寸与各自槽位、点击区域与标签槽位是否一致、焦点及整体边界。五次均为 20 个点击目标，未测出文字超出。最后一个场景在英文界面输入 46 个汉字，取消后未保存。隐藏窗口缓存几何仍为零，不能判定字体缺字、实际渲染、鼠标命中或实体手柄导航。布局验证后又收紧了 C++ 配置校验，没有改动布局。
- edit041 从游戏内写入 F8 到 F14 和中文别名，中英切换、刷新、取消确认、重开和撤销预览。world041 与 bad041 使用同一个隔离世界，分别加载上述有效配置和追加非法 UTF-8 别名 FF 后重新计算校验和的配置。比较 F8、F14、F8、F14 的分发顺序、面板开关及 14 个 HUD 绘制窗口，损坏文件应全部继承原注册。C++ 回归另含错误键名、修饰键顺序、分隔符、未知记录权限、非法编码和长度边界。
- 本轮没有启动正式游戏，没有修改正式存档、原版按键或其他模组配置。各轮原安装和用户数据保护检查见对应日志。未验证的原版映射写入、手柄和其他机制仍按 COMPATIBILITY.md 所列限制处理。

正式安装文件 10 项一致，外部保护清单 422 项无变化。见 proof/native/installed041.log。

# 0.4.0 本机实测 · 2026-12-16

先运行 tools/Build.ps1，再用 tests/Verify-Native.ps1、Verify-World.ps1 和 Verify-Direct.ps1 复核证据。后面三项只读历史结果。Windows x64、C++23、动态 CRT、MSVC 14.52.37029.0 工具、CMake 4.3.1。离屏 C# 测试和 CTest 三组通过，含错误请求、过期修订、同名冲突、并发变化、原子写入和注册拒绝。历史用例不等于本版全量重新实测。

## proof/native

- base 为无管理器启动。ui2 和 ui3 使用本轮首个原生界面构建。以游戏真实事件进入标题设置，索引 5 为无箭头的按键管理。读回 55 条管理器记录和 38 条游戏记录。测试从 F8 改 F14，设置中文别名、刷新、切换英文、取消确认、应用，重新打开两次并取消单项及全部恢复。最终包 uiFinal 启用额外夹具后为 64+38 条，复跑同一操作通过。未打开独立编辑窗口。
- newWorld、resume 使用 ui3 实际保存的配置和该版本 DLL。创建唯一独立世界、确认角色、返回标题、再次进入。分发器合成 F8、F14、F8、F14，实际面板按无、开、无、关响应。disabled、removed 和 reinstalled 均为开、无、关、无。禁用只移走 enabled.txt，移包测试先恢复标记，再关游戏状态下移出整个管理器。全新重装无覆盖。每轮均检查 14 个 HUD 文本绘制窗口、真实回调、返回标题、退出码和 427 项保护清单。
- scan、move、swap、verify、clean 覆盖局部变量、表、二参数转发、同键多动作、Shift 组合、短按和保持、切换 F13/F15、禁用、只读重命名、刷新和单项及全部恢复。新来源 F17 改为 Shift+F14 后，同一 F14 的无修饰回调仍独立。独立窗口测试代码复用 Catalog 重复提交。失焦实际取消录入。时间序列见 frames 和 log。ownSave 使用映射时从 PalScouter 自己的设置保存，只有 RadiusMeters 200 变 500，原键仍是 F8。见 author.txt。
- 以上后续输入夹具在最终备用编辑器版本文字修正前运行。最终整包重新构建后运行 uiFinal。正式游戏未启动。安装前后抽查外部文件哈希和正常存档长度与时间共 422 项无差异，10 项包内容逐文件匹配。哈希见 installed.log。安装后的第一次打开需要等待启动快照。
- 多次启动约第 20 秒采集的累计 CPU 时间和专用字节见各日志。场景、缓存和测试动作不同，无法据此推算帧率。传入 1280×720 和 1920×1080 时游戏均报告约 1707×1067、UI 缩放 0.889。隐藏窗口下获取键盘焦点成功，布局预计算尺寸 1600×900，管理器和原版设置的缓存几何均为零。中英文、别名按控件文本读回。实际渲染、中文缺字、长文本裁切、不同 DPI、实体手柄导航、物理按键、Steam Input 和全模组共存未验收。
- 恢复和禁用按键需要重新启动。未做运行中热撤销。测试使用自己编译的隔离分发器合成键态，未注入系统键盘事件。原版和第三方保存对象没有作为管理器编辑对象。

以下为此前各版记录。

# 0.3.0 · 2026-12-16

## 实测范围

独立游戏副本、独立 UserDir 和本地新世界，无 Palium，不进入正常档。测试通过 UE4SS 分发器使用合成键态和真实注册回调。操作系统键盘、实体手柄与 Steam Input 不在该测试范围内。

- 执行 tests\Verify-Direct.ps1 复验七轮证据。两份无适配清单来源共三项同键，F13 短按、长按分别计一次。单独迁移 Flash 到 F14，Pin 和另一来源的 Flash 留在 F13。Shift 组合、条件和延迟注册不受影响。匿名 F15 与原 F13 的 Flash 交换并禁用 Pin，再恢复，重复提交及直接移包后无残余。整组不支持的来源保持只读。三组 CTest 通过，含不匹配、重复、动态等拒绝用例。
- Palbox Anywhere 无基地测试世界，合成 K、F19、L、F20。原始回调在 K、L，通知发生在起始后约 0.39、4.80 秒。映射后旧键零回调，F19、F20 各一个，通知约 2.51、6.94 秒。只计本地系统通知次数，不采集消息。三个源脚本和配置的哈希一致。未验证有基地时打开终端。各轮返回标题并正常退出。
- 游戏选项按键页实测 22 个键鼠行、16 个手柄行，含 Immersive Palworld 扩展。方向轴通过 GetAxisConfigKeys 配合方向过滤读取 W、S、A、D，其他行使用 GetActionConfigKeys。没有改动原版输入和保存对象。keypage5 为隔离读数，暂未在生产页展示。
- native1 实测选项列表 children=6，索引 5 为按键管理，无箭头。独立测试脚本创建三列原生控件、读取自定义按键文本、触发按钮回调并移除。尚未验收原生编辑、保存和布局。测试期间两次出现来自隔离副本的设置窗口，启动原因未确定，均正常关闭。生产版仍使用外部编辑窗口。
- 正式安装前后六个外部文件哈希相同。DLL SHA-256 为 A1F7AA58A5A3A2DB46F090CD9AE00B686546C5E842CD1B6D31A6007DC26B74AF。正式游戏未由本轮启动。世界与分离验证使用同版开发构建，最终补充缺件回退、弹框与界面文字后重新编译并运行 CTest 及 native1。各轮证据见 proof/direct，未覆盖全模组共存。

# 0.2.1 实测补充 · 2026-12-15

0.2.0 的可玩世界验证已补齐。新建独立本地世界，在真实角色菜单完成后确认，等待开场动画结束，生成 Level.sav 与 LevelMeta.sav。退出到标题再关游戏。使用该独立档的目录标识重启选择相同世界，核实 new=false、玩家对象和 HUD。没有进入正式存档。使用 UE4SS 分发器合成键态，不代表物理键盘及 Steam Input 测试。

| 轮次 | F8、F14、F8、F14 的面板行为 |
|---|---|
| v3confirm 创建完成后 | 无、开、无、关 |
| v3resume 完整重启读档 | 无、开、无、关 |
| v3removed 整包移出 | 开、无、关、无 |
| v3reinstall 全新安装 | 开、无、关、无 |

四轮都返回标题，退出码 0。运行 tests\Verify-World.ps1 复核 proof/v3 中各轮的分发序列、日志、14 个 HUD 绘制时间窗和 427 项保护检查。该脚本只复核留存的测试结果。tests/world.lua 仅供隔离夹具使用，resume.txt 须由隔离目录唯一测试世界生成。测试时分别使用创建与读档入口，源码将两者合并为按文件选择。未覆盖多人、真实手柄和全部地图。

### 主菜单单轮采样

每组相同副本，无测试模组。以下为启动后约第 20 秒的进程累计 CPU 时间和专用内存。仅扫描指没有覆盖的默认安装，包含选项入口。快照耗时只计复制部分。每组仅一次且按顺序测试，缓存和加载差异会影响结果，不能推断稳定帧损失。

| 状态 | 累计 CPU 秒 | 专用字节 | 52 行快照 |
|---|---:|---:|---:|
| 无管理器 | 13.81 | 1787940864 | 无 |
| 默认安装 | 15.06 | 1792897024 | 32 微秒 |
| 启用面板映射 | 15.19 | 1797570560 | 61 微秒 |

### 0.2.1 新增验证

离屏窗口测试使用自建 Example 来源，覆盖未知项编号、同键隔离、语言切换、入口变化、快照换代和原文件不变。独立环境真实 BPModLoaderMod 匿名注册 VK 45 写入测试别名，与面板 F14 覆盖共用配置，重启后原注册保持且英文窗口成功读取别名。此次只验证注册及别名，世界四轮为前述 0.2.0。正式包安装前后抽查六个外部文件哈希相同，正式游戏未由本轮启动。安装后需重新启动游戏获取新快照。新功能仅覆盖已捕获注册，未知项可改名，按键保持只读。

以下旧报告中尚未验证的项目以以上补充为准。

# 0.2.0 验收记录 · 2026-12-15

本轮启动均为独立游戏目录和独立 UserDir，使用测试组件向编译自对应 UE4SS Handler.cpp 的分发器提供合成键态，调用隔离进程的真实注册回调。没有系统键盘注入。未验证实体按键或正式环境全模组组合。proof/v2 留存过滤后的证据。各轮退出码 0，正式目录相关文件哈希及存档元数据 424 项无变化。并非所有存档内容的逐字节校验。

| 轮次 | 结果和范围 |
|---|---|
| hud1 | 单改 TogglePanel，独立新世界 PL_MainWorld5 角色创建阶段。依次 F8、F14、F8、F14。通过引擎 HUD 绘制的 NEARBY PALS 文本计数验证开合。前两窗为 0，随后有连续绘制，再回到 0。旧键没有切换面板。正常回标题。 |
| hud2 | 关游戏后把整包移出，保留 UE4SS，再启动。F8 开合，F14 无效。 |
| multi1 | 与 Immersive Palworld 1.0.5、Ring 1.1.0 同启。面板 F14，排序和设置互换，另两项 Shift+F17、Ctrl+F18，Ring 键盘 Alt+F19。面板复核绘制，其余按注册验收，未测装备效果。 |
| options4 | 真实标题选项中列表共六项，新增入口位于索引 5。测试触发其点击事件，独立窗口启动并响应，正常关闭。窗口测试更改 F14 至 F15，取消、应用、别名及中英文切换。重启后 snapshot.tsv 显示 126，其余五项保持。快照一次 52 行、10 微秒，不代表帧耗时。 |
| life01 | 世界及角色创建页探测，不能据此判为可游玩或二次进档。 |
| v2disabled | 仅禁用本包标记，启动日志无本包活动。未实测游戏管理器内禁用。 |

最终构建补充鼠标列表和折叠操作，CTest 两组通过。正式包离屏中英文各 26 项、6 项可编辑。仅安装及校验，未启动正式游戏。安装前后 UE4SS.dll、mods.txt、PalModSettings.ini、PalScouter 入口及用户配置五项哈希一致。无默认覆盖。DLL SHA-256 为 237CBD9B1173680BE5182CDC2658BD1123E9535462D6691C407B16F7D2D9B329。

未验收完整可玩世界、二次进档、手柄实物、原版安全覆盖、多分辨率缩放、全路径性能对照。最新窗口小改后未再做整套游戏回归。以下旧报告仅适用于上一阶段，范围以本节为准。

# 本机验收记录 · 2026-12-15

Steam 1623730，Build 27199634，UE 5.1。UE4SS 4.0.0 30afe5fff94a94c2313e220b2002059a080da9a0，Game__Shipping__Win64。VS Community 18，工具集 14.52.37025，MSVC 19.52.37029.0，CMake 4.3.1，Ninja，C++23，/MD。直接使用该提交的 CppUserModBase、Input 和 String 头，构建时用只声明回调类型的 GUI 占位头避免依赖整套编辑器。其余接口为手写不透明类声明及本机导出导入库。没有重编 UE4SS。DLL 与游戏 SHA-256 双重限定。

## 现场与隔离

首次试跑被 Steam 转交到正式安装路径，独立 UserDir 生效，标题页正常关闭。未按键、未进档，无管理器。正式环境启动日志更新，mods.txt 条目和顺序与原清单一致，Palium.state 有正常启动写入，未保留其启动前字节指纹。此轮不作隔离验收。

后续使用独立游戏文件、独立 UserDir、干净工坊副本、Steam AppID 开发测试文件和独立部署目录。测试目录无 dsound.dll。仅加载当前已启用的 UE4SS 基础组件、测试夹具，第二阶段增加 PalScouter。每轮均使用专属进程请求正常退出。预后比较 419 项，覆盖原安装 Mods、Palium、工坊、用户配置的指定扩展名 SHA-256 及正常存档长度和时间，未发现差异。未对正常存档进行改写或载入。未检测所有目录的全部字节。

## 结果

| 用例 | 观察 |
|---|---|
| 空载、禁用和无包 | enabled.txt 方式加载。快照识别出 Lua 来源、VK 和修饰位。仅移走启用标记和整包移除分别通过，UE4SS 保持加载 |
| F13 基线 | 短按和长按各触发 A+B 一次，松开不追加，F14 无响应 |
| A 改 F14 | F13 仅 B、F14 仅 A，各 2 次。Shift+F13 一次、F17 双动作各一次、延迟 F16 一次 |
| 交换 | F13 变为 Other+B，F15 仅 A |
| 取消、重复和单项恢复 | WhatIf 未写入，重复应用文件指纹不变，恢复 A 后 F13 恢复 A+B，Other 留在 F18 |
| 退出后移走整包 | 完整重启后 A+B 回到 F13，F14 无响应 |
| PalScouter 0.7.1 / 脚本 0.7.0 | 真实 F8→F14 注册。原提示仍显示 F8。F14 触发 Nearby panel ON、OFF，扫描器 active 由 false 到 true 再回到 false。F8 不再触发普通面板。Shift+F8 仍在 |
| 原设置保存 | 原 F7 设置回调打开，更改半径并关闭。第一次映射测试 200→500，保存后仅 RadiusMeters 与用户配置不同，五项键保持原值 |
| OFF、损坏文件、删除 | OFF 不触发，坏文件和移包时 F8 均恢复，F7 仍能保存 |
| CTest | 注册语义、原始身份、协程、包装冲突、组合键、主键区和小键盘、取消、锁定写失败、入口变化、恢复均通过 |

proof/ 内含筛选后的原始事件、帧样本和计时。frames 每四行为按下、持续、释放、空闲。列为序号、模拟 VK、Shift、同键候选数（尚未筛修饰键）。回调使用真实 UE4SS 注册，按键采样由独立测试 DLL 提供，未使用系统级键盘注入。timing.csv 的 startup_ms 是 UE4SS Console created 到 Event loop start，read_us 是输入快照调用耗时。启动时间是单样本，有波动，不代表独立 CPU 或帧率成本。

## 兼容边界

原安装日志确认 PalSquadAllOut、RingOfMercyToggle、SmartPause、ImmersivePalworld、PalScouter 等启动。Pal Squad 配置 HUD F11、设置 F9、NumPad0–5，蓝图不可改。Ring 记录 5 与 LB+L3，未验证轮询。SmartPause 的侦测诊断开关静态为 false，不认定 F8/F9 已注册。Palium 记录实际运行，F5–F10 作为可能重叠警告。ImmersivePalworld 的 WBP_Key_Settings 涉及 InputActionsMap_KM、GP、SetDefault 和游戏保存；未向其写入或复用。

未验证物理键盘、HUD 实际画面、独立世界、切图、二次进档、完整模组组合共存、游戏内禁用入口、热重载、手柄、不同 DPI 和语言切换。标题页探测 HUD available=false。没有跨 Lua 状态调用。未证明 stop 在正常退出必然派发，卸载不依赖它。

## 返修轮更正（2026-12-17 后续，提交 a4a304c / 8a6218f；离线已构建验证，未实机）

- **运行器只读边界更正**：旧 `Invoke-AutoPick2Isolation.ps1` 与 `Invoke-AutoPick2WithoutPKM.ps1` 在准备/清理阶段复制、创建、删除/还原了隔离 lab 的 `AutoPick2` 目录，并插入/回写还原了 `mods.txt`；旧文“只改 PKM 目录/最终恢复=未写入”不成立。返修已删除所有针对第三方目录和清单的写入/删除/回写路径，仅接受已存在、唯一启用、来源和指纹匹配的预置样本；缺失/冲突/禁用时在任何写入前退出；模拟目录回归验证成功/失败路径均不尝试写保护目标（含锁共享读证明）。相关脚本与回归已离线实际运行 **117 项**全过；实机尚未运行。
- **退出验收更正**：两次无 PKM 运行的 `Event loop end` 之后各新增一个 UE4SS 崩溃转储（异常 `0xC0000005`，`UE4SS.dll+0xB0B1B2`，两个进程绝对地址不同）；旧脚本只看退出码与日志，错误写通过。原键回调有证据、退出验收失败、根因未定，不得归因 PKM/AutoPick2/UE4SS 任一。旧 `proof/dsh-autopick052-nopkm` 保留为未关闭证据；新共用退出验收已检查启动前转储基线/新增、覆盖或缺失转储/缺失 `Event loop end`/错误标记/退出码/不可检查，并新增“退出码 0、含 Event loop end、稍后新增转储必须失败”等回归，离线 **117 项**已通过，实机待合规环境复核。
- **弹窗规则更正**：旧四套 Lua 夹具用子串模式并只检查左按钮，实际未满足“完整已知错误 + 允许按钮组合”；返修改为完整已知错误文案白名单、左右按钮均必须可见可读，左仅 `OK/确定/确认`、右仅 `否/取消/关闭/No/Cancel/Close`，正文变化/额外语句/右按钮 `Yes`/不可读均不确认，mock 四套均覆盖。旧 r4 证据仍按历史保留，不改写为新实测。
- **快照与索引更正**：无 PKM 运行目录中旧 `snapshot.tsv` 是停用后保留的旧文件副本，不是本轮新快照；新脚本改标 `snapshot-retained-unchanged.tsv` + `snapshot-state.txt`。Ring r4 对应 `09feadf`，Palbox / PalScouter r4 对应 `de11c1a`，AutoPick2 r4 对应 `fc0edb6`，无 PKM 对应 `747a6b5`；`build.log` 为 `fc0edb6` 历史日志，`build-final.log` 为文档修正后 `ee3e270`/`1a77545` 归档的历史 11/11 日志，均非返修补丁构建。旧文 AutoPick2 变异“14 项”有误，历史为 21 项拒绝探针；返修后 `Test-IsolationReview.ps1` 实际运行 **117 项**全过。
