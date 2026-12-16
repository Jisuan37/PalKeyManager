[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Game='D:\Program Files\Steam\steamapps\common\Palworld',
    [string]$Package=(Join-Path (Split-Path $PSScriptRoot) 'dist\PalKeyManager'),
    [ValidateSet('Install','Disable','Enable','Remove')][string]$Mode='Install'
)
$ErrorActionPreference='Stop'
$Game=(Resolve-Path -LiteralPath $Game).Path
$u="$Game\Mods\NativeMods\UE4SS"
$dest="$u\Mods\PalKeyManager"
function Assert-Closed {
    if(Get-Process -Name 'Palworld*' -ErrorAction SilentlyContinue){throw 'Please close Palworld first / 请先完全退出游戏'}
}
Assert-Closed
foreach($dir in @($Game,"$Game\Mods","$Game\Mods\NativeMods",$u,"$u\Mods")){
    if((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked path $dir"}
}
if($Mode -ne 'Install'){
    if((Get-Item -LiteralPath $dest -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked destination'}
    if((Get-Content -LiteralPath "$dest\owner.id" -Raw).Trim() -cne 'PalKeyManager-b962812b-7c04-454e-8ecb-414e6627f725'){throw 'Unknown owner'}
    if(!$PSCmdlet.ShouldProcess($dest,$Mode)){return}
    Assert-Closed
    if($Mode -eq 'Remove'){
        $backup=Join-Path (Split-Path $PSScriptRoot) ('removed-'+[guid]::NewGuid())
        if($backup.StartsWith($Game,[StringComparison]::OrdinalIgnoreCase)){throw 'Run installer from outside the game folder'}
        [IO.Directory]::Move($dest,$backup)
        Write-Output "Removed to $backup"
    } elseif ($Mode -eq 'Disable'){
        [IO.File]::Move("$dest\enabled.txt","$dest\disabled.txt")
    } else {
        [IO.File]::Move("$dest\disabled.txt","$dest\enabled.txt")
    }
    return
}
if(Test-Path -LiteralPath $dest){throw 'Existing folder preserved / 已有目录未覆盖'}
if ((Get-FileHash -LiteralPath "$u\UE4SS.dll").Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA' -or
    (Get-FileHash -LiteralPath "$Game\Pal\Binaries\Win64\Palworld-Win64-Shipping.exe").Hash -ne '034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2'){throw 'Unsupported game/UE4SS'}
if (Select-String -LiteralPath "$u\Mods\mods.txt" -Pattern '^\s*PalKeyManager\s*:'){throw 'Existing manager entry, inspect before installation'}
$Package=(Resolve-Path -LiteralPath $Package).Path
if ((Get-Content -LiteralPath "$Package\owner.id" -Raw).Trim() -cne 'PalKeyManager-b962812b-7c04-454e-8ecb-414e6627f725'){throw 'Invalid package'}
$files=@('dlls\main.dll','PalKeyManager.exe','Scripts\main.lua','Set-Keys.ps1','Get-Keys.ps1','README.txt','owner.id','enabled.txt','locales\en.json','locales\zh-Hans.json')
foreach($file in $files){
    $info=Get-Item -LiteralPath "$Package\$file" -Force
    if($info.PSIsContainer -or $info.LinkType){throw 'Invalid package content'}
}
if(!$PSCmdlet.ShouldProcess($dest,'Install without overrides')){return}
$stage="$u\Mods\.PKM-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $stage,"$stage\dlls","$stage\locales","$stage\Scripts"|Out-Null
foreach($file in $files){
    [IO.File]::Copy("$Package\$file","$stage\$file")
    if((Get-FileHash -LiteralPath "$stage\$file").Hash -ne (Get-FileHash -LiteralPath "$Package\$file").Hash){throw 'Copy verification failed'}
}
Assert-Closed
[IO.Directory]::Move($stage,$dest)
Write-Output $dest

