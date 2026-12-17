# PalKeyManager 0.5.2

Windows x64 · Steam · UE4SS

完整构建和测试使用 pwsh -File .\tools\Build.ps1 。关闭游戏和编辑器后用 pwsh -File .\tools\Install.ps1 安装。已有目录不会覆盖。

PalKeyManager 0.5.2 · Steam Windows x64 · 实验版 / Experimental

点击分组箭头展开或收起。标有「更改按键」的项目可重新绑定。「仅可重命名」的项目只能设置别名，留空可恢复编号。保存前请在画面中央的提示框中确认。

Select a group header to expand or collapse it. Choose Change key to rebind an action. For Rename only entries, clear the alias to restore the number. Review your changes in the centered confirmation dialog.

「撤销更改」仅撤销未应用的按键及别名。界面语言默认跟随 Windows 显示语言，中文使用简体中文，其余使用 English。用列表顶部的左右箭头选择设备语言、简体中文或 English，或在主列表单独轻按 Shift 切换中英文。偏好独立保存在 language.txt。

Undo changes reverts staged bindings and labels in place. The default uses Simplified Chinese for a Chinese Windows display language and English otherwise. Use the language arrows to select Device language, 简体中文 or English. Tap Shift alone in the main list to switch languages. This preference is saved separately in language.txt.

在游戏设置中打开「按键管理」。使用原版键鼠和手柄标签，滚动浏览所有分组。点功能行进入详情。建议使用列表选键，尤其是 F5 至 F10。控制器和原版按键仅供查看。用本页按钮暂存、应用或恢复。游戏自己的保存提示和恢复默认快捷键仍属于游戏。改键、禁用或恢复键位需要完整重启。别名应用后保存在本包。捕获不会屏蔽其他模组。PalKeyManager.exe 可手动运行作备用。
关闭游戏和编辑器后移走整个 PalKeyManager 目录即可卸载。也可仅移走 overrides.pkm 清空个人设置。不要热卸载。

Open Settings → Key Manager. Scroll through the device tab and select a row. Use the buttons inside Key Manager to stage, apply or restore edits. The game's own save prompt and default shortcut act on game settings. Fully restart for key changes, disable or restore. Game and controller entries are read-only. Prefer the key list, especially for F5–F10. Capture cannot prevent other mods from firing. Run PalKeyManager.exe manually for the fallback editor.
Close the game and editor, then move the entire PalKeyManager folder out of Mods to uninstall. Move only overrides.pkm to reset local settings. No hot unloading.
