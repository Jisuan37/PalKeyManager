<a id="zh"></a>

# PalKeyManager（帕鲁按键管理器）

**简体中文** · [English](#english)

PalKeyManager 是一款为幻兽帕鲁打造的模组快捷键管理工具。打开 **游戏设置 → 按键管理**，就能在游戏原生界面中集中查看和管理多个模组的快捷键。

- **快捷键管理**　为支持的键鼠动作改键、禁用或恢复默认绑定，也可以给动作起别名。目前手柄绑定仅供查看。
- **冲突检测**　按键筛选或打开「只看冲突」，快速找出可能占用同一按键的动作。
- **自动识别**　自动发现部分新安装模组的快捷键。进入世界后刷新列表，还能查看稍后注册的动作。
- **独立配置**　所有改键和别名都保存在 PalKeyManager 自己的目录中，不修改其他模组的源文件或配置。
- **多语言支持**　正式版提供简体中文、英语、日语、韩语、西班牙语、葡萄牙语和俄语.

> 警告
> 除 README 外，本项目的代码 100% 由 AI 生成，且未经人工代码审核。我在发布前用多个模组做过测试，在已测试的环境中未发现对设备造成不良影响的情况。测试无法覆盖所有设备和模组组合，但也无法保证完全没有风险。

## 参考与鸣谢

| 参考模组 | 参考内容 |
| --- | --- |
| [Undepresso Native Mod Options](https://github.com/tlechien/Palworld-Undepresso-NativeModOptions) | 如何将模组选项接入游戏原生设置菜单。 |
| [Immersive Palworld](https://steamcommunity.com/sharedfiles/filedetails/?id=3766161771) | 如何复用原生控件、创建按键行、沿用布局间距，以及在设置页打开和关闭时管理控件。详见[界面实现](NATIVE-UI.md)。 |
| Kupa 按键中心 | 我让 Codex 分析了 Kupa 0.7.2 的 `discovery.lua`，参考了它自动发现 Lua 快捷键、区分同步与异步注册、识别 `pcall` 包装和配置引用的思路。 |

感谢 GPT6.3Astra 和 DeepSeekv4.1Flash-1214 为本模组提供技术支持。其中绝大多数工作由 Codex 辅助完成。

## 技术栈

- 核心与游戏内界面使用 C++23、UE4SS、Lua 和 Unreal Engine UMG。
- 备用编辑器使用 C#、WPF 和 XAML。
- 构建与测试使用 MSVC、CMake、PowerShell 和 CTest。

**适用平台为 Steam 版 Windows x64。** 下文包含 0.5.2 实验版及开发版说明，实际支持范围见[兼容性说明](COMPATIBILITY.md)和[开发进度](PROGRESS.md)。

## 保留的安全检查

打开页面、刷新和应用前会再次采集实际注册。安装新模组后，完整启动游戏，在「按键管理」里搜索模组名。有些按键进入世界后才注册，请等模组初始化完成再刷新。出现「更改按键」的动作可以改绑或禁用，保存后完整重启生效。修改保存在管理器自己的 `overrides.pkm` 中。

本地开发版可自动识别部分 UE4SS 同步、异步、`pcall` 和延迟注册。改键只影响对应的模组回调。例如改 SmartPause 的 M 键会改变它响应地图关闭的按键，游戏打开地图的按键仍在原版页面设置。来源或回调不明确时只允许重命名。蓝图、独立 DLL 和轮询按键有各自的输入路径，详情见[兼容性说明](COMPATIBILITY.md)。

注册集合变化时可能需要刷新、重新核对并确认，不会自动覆盖新的来源或配置。重复刷新不会重写内容相同的快照。损坏的键名、别名编码或字段会使整份配置失效。

长名称按实际字体宽度适配。主列表为显示长度省略部分文字时，可在详情中核对别名。键鼠和手柄标签由游戏原生页面管理。

## 使用

1. 在键鼠、手柄之间切换。点来源行折叠或展开。搜索功能名、来源、别名或键名。用按键筛选检查原键与计划键，用「只看冲突」查找可能重叠的项。清空会重置筛选条件。
2. 三列分别显示玩家操作、原始按键、自定义按键。选择「更改按键」可设置新键。「仅可重命名」只允许编辑别名。破折号表示无键或该项只读。游戏主键与备用键以斜线分隔，管理器只读。
3. 优先用「列表选键」，可同时选 Ctrl、Alt、Shift。录入时先松开触发按键，再按目标键。Esc、失焦或超时取消，Backspace 清除，点击录入可重试。鼠标键、Esc 和 Backspace 可以从列表选。录入不会屏蔽其他模组。Palium 的 F5–F10 可能忽略修饰键，请避免在游戏中试按。
4. 「恢复原始按键」保留别名，「禁用此动作」停用一项，「恢复」同时清空该项别名。选择「暂存」后，在主页点「应用」并确认。星号标记未应用项。点「撤销更改」可放弃未应用的修改。「全部恢复」只对当前可管理记录暂存恢复，需应用后保存。
5. **改键、禁用和恢复都需要完整退出游戏后再启动。** 已注册回调没有安全的独立热撤销接口，当前进程中继续使用原注册。别名保存后即可显示。原模组的固定提示可能仍显示旧键。不要热卸载 DLL。
6. 未知按键按清单编号。入口与注册集合可核验且组合唯一时保留别名。无法区分的同键回调或无入口指纹时，别名仅对当前快照有效。编号不是永久身份。别名不授予改键权限。

## 构建、安装、移除

- 源码使用 Windows x64、VS 18 的 C++ 工具链、Windows SDK、CMake、Ninja、Git、PowerShell 和 .NET Framework。运行 `pwsh -File .\tools\Build.ps1`。可传 `-SDK` 指定已有 RE-UE4SS 源码，缺少时按固定提交下载。构建从已安装的 UE4SS.dll 获取导出。必须整体编译，单独换 EXE、脚本或语言文件会使指纹校验失败。
- 解压安装包到游戏外，关闭游戏及编辑器，运行 `pwsh -File .\tools\Install.ps1`。已有目录不会被覆盖。安装脚本也支持 `-Mode Disable`、`-Mode Enable`、`-Mode Remove`。移除模式把整包移到工具上级目录，需同盘。
- 手动卸载只需关游戏和编辑器后，将整个 `Mods\NativeMods\UE4SS\Mods\PalKeyManager` 移出 Mods。下一次启动无需管理器参与。重装默认不导入旧设置。
- 按键和别名保存在本包的 overrides.pkm。紧急恢复可在关游戏后单独移走它，同时清除所有历史别名。损坏、来源变化或权限不足时请保留原文件排查。Set-Keys.ps1 仅供旧格式。不要把快照当成本次启动的永久承诺。
- 支持范围和实测见 COMPATIBILITY.md、TESTS.md，适配规范见 ADAPTERS.md。打包不含游戏、SDK、存档或实验夹具。

<details>
<summary>历史版本更新（0.5.0–0.5.2）</summary>

## 0.5.2 更新

- [主列表](proof/native052/manager.png)的搜索框、刷新按钮和按键行共用左边界。点分组标题展开或收起，箭头向右表示已收起，向下表示已展开。
- [可改键详情](proof/native052/edit.png)和[只可重命名的详情](proof/native052/rename.png)使用与主列表对齐的列标题。只能命名的条目会显示「修改权限」。留空别名可恢复编号。
- [确认框](proof/native052/save.png)在整个游戏画面居中。保存时第二行小字提示重启。按键冲突仍会单独提醒。仅改别名时保存后即可在管理器中看到。

## 0.5.1 更新

- **撤销更改** 只把暂存的按键和别名恢复到上次应用的值，保留当前页、搜索、筛选、折叠和滚动位置。若筛选结果变短，滚动位置受新范围限制。没有暂存修改时按钮置灰。详情、选键和确认框的「取消」仍只取消当前步骤。
- **界面语言** 默认使用 Windows 显示语言。中文使用简体中文，其余使用英文。点原版左右箭头选择「设备语言」「简体中文」或「English」。在主列表单独轻按 Shift 可直接切换中英文，底栏图标显示切换目标。搜索框输入、录入按键和子页面期间不响应快捷键。
- 手动选择即时保存到本模组目录的 `language.txt`，无需点「应用」，也不受撤销按键修改影响。切回「设备语言」可恢复自动选择。原版菜单、游戏提供的动作名和模组自定义名称保留各自的语言。
- 主列表首列改为「玩家操作」，搜索框沿用原生按钮的边框。

## 0.5.0 更新

所有来源在同一个列表中连续滚动，搜索、按键筛选和列表选键都无需翻页。按键行保留原版的图标槽，右侧追加一个同类槽显示自定义值。单个键优先显示游戏图标，组合键、备用键和缺少贴图的键显示文字。红色提示框表示可能冲突。点击整行可查看冲突对象、实际状态和编辑权限。

**管理器的修改请用列表顶部的「应用」「撤销更改」「全部恢复」处理。** 底部的原版恢复默认和返回提示仍属于游戏设置。退出整个设置界面会结束本次编辑，游戏的保存提示不会写入管理器配置。按键管理依赖游戏自身的控件类，Immersive Palworld 无需安装。见 [原生控件及实机验证](NATIVE-UI.md)。

</details>

## English

[简体中文](#zh) · **English**

**PalKeyManager** brings shortcuts from multiple Palworld mods together in the game's native **Settings → Key Manager** menu. It targets the Steam version of Palworld on Windows x64.

- **Manage shortcuts.** Rebind, disable or restore supported keyboard and mouse actions, or give them custom names. Base game and controller bindings are read-only.
- **Find conflicts.** Filter by key to see which actions may share a shortcut.
- **Discover shortcuts.** PalKeyManager automatically detects shortcuts from some newly installed mods. Refresh after entering a world to pick up actions registered later.
- **Keep settings separate.** Bindings and aliases stay in PalKeyManager's own folder. Other mods' source files and settings remain untouched.
- **Choose a language.** The development build supports Simplified Chinese, English, Japanese, Korean, Spanish, Portuguese and Russian.

> [!WARNING]
> Apart from the README, 100% of the project code was generated by AI and has not undergone human code review. I tested several mods before release and observed no adverse effects on my device in those tests. These results cannot guarantee safety across all devices and mod combinations. See the [test notes](TESTS.md) for coverage.

### References and acknowledgments

| Mod | What informed PalKeyManager |
| --- | --- |
| [Undepresso Native Mod Options](https://github.com/tlechien/Palworld-Undepresso-NativeModOptions) | Integrating mod options into the game's native settings menu. |
| [Immersive Palworld](https://steamcommunity.com/sharedfiles/filedetails/?id=3766161771) | Reusing native widgets, creating keybinding rows, matching spacing and managing widgets as the settings page opens and closes. See [UI notes](NATIVE-UI.md). |
| Kupa 按键中心 | I asked Codex to analyze Kupa 0.7.2's `discovery.lua` for Lua shortcut discovery, synchronous and asynchronous registrations, `pcall` wrappers and configuration references. See [adapter notes](ADAPTERS.md). |

Thanks to the authors of these mods. None of the three is required to run PalKeyManager.

Thanks to GPT6.3Astra and DeepSeekv4.1flash-1214 for technical support. Codex assisted with most of the work.

### Technology stack

The core and in-game UI use C++23, UE4SS, Lua and Unreal Engine UMG. The standalone editor uses C#, WPF and XAML. Build and test tools include MSVC, CMake, PowerShell and CTest.

### Installation and use

1. Close the game and editor. Extract the package outside the game folder and run `pwsh -File .\tools\Install.ps1`. To build from source, run `pwsh -File .\tools\Build.ps1` first. Keep all components from the same build together.
2. Open **Settings → Key Manager** or launch `PalKeyManager.exe` for the standalone editor. Search by mod, action, alias or key. Select a row to check conflicts and editing permissions.
3. Prefer the key picker for F5–F10 and mouse buttons. Capture can trigger other mods. Release the opening button first. Esc cancels and Backspace clears the selection.
4. Choose **Stage**, then **Apply** and confirm. **Undo changes** discards pending edits. **Restart the entire game to change, disable or restore bindings.** Aliases update after saving. Ambiguous aliases last only for the current snapshot.
5. To uninstall, close the game and editor and move the entire PalKeyManager folder out of Mods. To reset bindings and aliases only, move `overrides.pkm` out of the folder instead.
