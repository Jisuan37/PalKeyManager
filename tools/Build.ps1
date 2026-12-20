[CmdletBinding()]
param([string]$SDK, [string]$UE4SS='D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\UE4SS.dll')
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$rev='30afe5fff94a94c2313e220b2002059a080da9a0'
if (!$SDK) {$SDK="$base\vendor\RE-UE4SS"}
if (!(Test-Path -LiteralPath $SDK)) {
    git init -q $SDK
    git -C $SDK fetch --depth 1 https://github.com/UE4SS-RE/RE-UE4SS.git $rev
    if ($LASTEXITCODE) {throw 'SDK fetch failed'}
    git -C $SDK -c core.autocrlf=false checkout --detach FETCH_HEAD
}
$SDK=(Resolve-Path -LiteralPath $SDK).Path
if ((git -C $SDK rev-parse HEAD) -ne $rev) {throw 'Wrong SDK'}
git -C $SDK diff HEAD --quiet -- UE4SS/include deps/first
if ($LASTEXITCODE) {throw 'Dirty SDK'}
if ((Get-FileHash -LiteralPath $UE4SS).Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA') {throw 'Unsupported UE4SS'}
$vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) {throw 'Install VS x64 C++ and CMake'}
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
$build="$base\build"
New-Item -ItemType Directory -Force -Path $build | Out-Null
$exports = & dumpbin.exe /nologo /exports $UE4SS | ForEach-Object {
    if ($_ -match '^\s*\d+\s+[0-9A-F]+\s+[0-9A-F]+\s+(\?\S+)' ) { $sym=$Matches[1]; if ($sym -match 'CppUserModBase@RC@@|^\?(get_name@Mod@|(get_program|get_all_input_events|register_keydown_event)@UE4SSProgram@|(register_function|execute_string|is_string|get_string|set_string|set_integer)@Lua@LuaMadeSimple@)') {$sym} }
}
if (!$exports) {throw 'No exports'}
@('LIBRARY UE4SS.dll','EXPORTS') + $exports | Set-Content -LiteralPath "$build\UE4SS.def" -Encoding ascii
& lib.exe /nologo /machine:x64 "/def:$build\UE4SS.def" "/out:$build\UE4SS.lib"
if ($LASTEXITCODE) {throw 'lib failed'}
& "$PSScriptRoot\Build-UI.ps1" -VS $vs -Root $base
$entry=(Get-FileHash -LiteralPath "$base\package\Scripts\main.lua").Hash
$en=(Get-FileHash -LiteralPath "$base\package\locales\en.json").Hash
$zh=(Get-FileHash -LiteralPath "$base\package\locales\zh-Hans.json").Hash
$editor=(Get-FileHash -LiteralPath "$build\PalKeyManager.exe").Hash
@('#pragma once',('#define PKM_EN_HASH "'+$en+'"'),('#define PKM_ZH_HASH "'+$zh+'"'),('#define PKM_SCRIPT_HASH "'+$entry+'"'),('#define PKM_EXE_HASH "'+$editor+'"'))|Set-Content -LiteralPath "$build\ui_version.hpp" -Encoding ascii
& cmake.exe -S $base -B $build -G Ninja -UPOWERSHELL -DCMAKE_BUILD_TYPE=Release "-DSDK=$SDK"
if ($LASTEXITCODE) {throw 'configure failed'}
& cmake.exe --build $build --parallel 6
if ($LASTEXITCODE) {throw 'build failed'}
$binary=[Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$build\main.dll"))
if (!$binary.Contains($editor) -or !$binary.Contains($entry)) {throw 'Stale UI fingerprint'}
& ctest.exe --test-dir $build --output-on-failure
if ($LASTEXITCODE) {throw 'tests failed'}
$dist="$base\dist\PalKeyManager"
New-Item -ItemType Directory -Force -Path "$dist\dlls" | Out-Null
Copy-Item -LiteralPath "$build\main.dll" -Destination "$dist\dlls"
Copy-Item -LiteralPath "$build\PalKeyManager.exe" -Destination $dist
Copy-Item "$base\package\*" -Destination $dist -Recurse -Force
Set-Content -LiteralPath "$dist\enabled.txt" -Value '' -Encoding ascii
Write-Output $dist


