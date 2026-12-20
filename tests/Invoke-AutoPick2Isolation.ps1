[CmdletBinding()]
param(
    [string]$Tag = 'autopick1',
    [int]$TimeoutSeconds = 240,
    [string]$Lab = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
. (Join-Path $PSScriptRoot 'AutoPick.Common.ps1')
$root = Get-IsolationRepoRoot -TestsDirectory $PSScriptRoot
if ($Tag -cnotmatch '^[a-z][a-z0-9]{2,23}$') { throw 'Tag must be lowercase alphanumeric (3-24 chars)' }
$lab = Resolve-VerifiedLab -Root $root -Lab $Lab
$work = Split-Path -Parent $lab
$game = Join-Path $lab 'game'
$bin = Join-Path $game 'Pal\Binaries\Win64'
$exe = Join-Path $bin 'Palworld-Win64-Shipping.exe'
$ue = Join-Path $game 'Mods\NativeMods\UE4SS'
$mods = Join-Path $ue 'Mods'
$pkm = Join-Path $mods 'PalKeyManager'
$inspector = Join-Path $mods 'PKMInspector'
$ins = Join-Path $inspector 'Scripts\main.lua'
$labmod = Join-Path $mods 'PKMLab'
$labdriver = Join-Path $labmod 'dlls\main.dll'
$autopick = Join-Path $mods 'AutoPick2'
$autopickScripts = Join-Path $autopick 'Scripts'
$autopickMain = Join-Path $autopickScripts 'main.lua'
$autopickConfig = Join-Path $autopickScripts 'config.lua'
$modsTxt = Join-Path $mods 'mods.txt'
$profile = Join-Path $lab 'profile'
$workshop = Join-Path $lab 'workshop'
$dist = Join-Path $root 'dist\PalKeyManager'
$driver = Join-Path $root 'build\tests\lab_driver.dll'
$fixture = Join-Path $PSScriptRoot 'autopick-launch.lua'
$evidence = Join-Path $work "evidence\$Tag"
$summary = Join-Path $evidence 'summary.txt'
$realSaved = Join-Path $env:LOCALAPPDATA 'Pal\Saved'
$originGame = 'D:\Program Files\Steam\steamapps\common\Palworld'
$originWorkshop = 'D:\Program Files\Steam\steamapps\workshop\content\1623730'
$originMods = Join-Path $originGame 'Mods\NativeMods\UE4SS\Mods'
$originAutoPick = Join-Path $originMods 'AutoPick2'
$originAutoPickScripts = Join-Path $originAutoPick 'Scripts'
$originAutoPickMain = Join-Path $originAutoPickScripts 'main.lua'
$originAutoPickConfig = Join-Path $originAutoPickScripts 'config.lua'
$pkgBackup = Join-Path $work "autopick-package-$Tag"
$insBackup = Join-Path $work "autopick-inspector-$Tag.lua"
$profileBackup = Join-Path $work "autopick-profile-$Tag"
$labDriverBackup = Join-Path $work "autopick-labdriver-$Tag.dll"
$backupPaths = @($pkgBackup, $insBackup, $profileBackup, $labDriverBackup)

function Get-ProtectedState {
    return Get-IsolationProtectedState -RealSaved $realSaved -OriginGame $originGame -WorkshopDir $originWorkshop -Lab $lab
}
function Note([string]$Text) {
    Write-Output $Text
    $target = Assert-PathChainSafe -Path $summary -Anchor $root
    if ([IO.Directory]::Exists($target)) { throw "Summary target is a directory: $target" }
    if ([IO.File]::Exists($target)) { Assert-NotReparse $target }
    Add-Content -LiteralPath $target -Value $Text -Encoding utf8
}
function Remove-LabFile([string]$Path) {
    $full = Assert-PathChainSafe -Path $Path -Anchor $root
    if ([IO.Directory]::Exists($full)) { throw "Unexpected directory where file expected: $full" }
    if ([IO.File]::Exists($full)) {
        Assert-NotReparse $full
        Remove-Item -LiteralPath $full -Force -ErrorAction Stop
    }
}
function Assert-AutoPickLayout {
    param([string]$Base, [string]$Label, [hashtable]$Expected)
    if (!$Expected) { $Expected = $autoExpected }
    if (![IO.Directory]::Exists($Base)) { throw "Missing AutoPick2 directory ($Label): $Base" }
    Assert-NotReparse $Base
    $scripts = Join-Path $Base 'Scripts'
    if (![IO.Directory]::Exists($scripts)) { throw "Missing AutoPick2 Scripts ($Label)" }
    Assert-NotReparse $scripts
    $dirs = @(Get-ChildItem -LiteralPath $Base -Recurse -Directory -Force)
    if ($dirs.Count -ne 1 -or $dirs[0].FullName -ine $scripts) { throw "Unexpected AutoPick2 directories ($Label)" }
    $files = @(Get-ChildItem -LiteralPath $Base -Recurse -File -Force | Sort-Object FullName)
    $expectedPaths = @($Expected.Keys | ForEach-Object { Join-Path $Base $_ } | Sort-Object)
    if ($files.Count -ne $expectedPaths.Count) { throw "Unexpected AutoPick2 file count ($Label): $($files.Count)" }
    for ($i = 0; $i -lt $files.Count; $i++) {
        if ($files[$i].FullName -ine $expectedPaths[$i]) { throw "Unexpected AutoPick2 file ($Label): $($files[$i].FullName)" }
        Assert-NotReparse $files[$i].FullName
        $rel = $files[$i].FullName.Substring($Base.Length + 1)
        if ((Get-FileHash -LiteralPath $files[$i].FullName -Algorithm SHA256).Hash -ne $Expected[$rel]) {
            throw "AutoPick2 file hash mismatch ($Label): $rel"
        }
    }
}
function Assert-OriginAutoPick([string]$Phase) {
    $expectedOrigin = 'D:\Program Files\Steam\steamapps\common\Palworld\Mods\NativeMods\UE4SS\Mods\AutoPick2'
    if ([IO.Path]::GetFullPath($originAutoPick) -ine $expectedOrigin) { throw "Origin AutoPick2 path mismatch ($Phase)" }
    foreach ($path in @($originAutoPick, $originAutoPickScripts, $originAutoPickMain, $originAutoPickConfig)) {
        Assert-NotReparse $path
    }
    Assert-AutoPickLayout -Base $originAutoPick -Label "origin $Phase"
}
function Assert-LabAutoPickEnabled([string]$Phase) {
    Assert-SharedFixture -ModsDir $mods -Anchor $root
    if (!$script:modsTxtBaselineHash) { throw "Lab mods.txt baseline hash missing ($Phase)" }
    [void](Assert-AutoPickIsolationSample -Base $autopick -ModsTxt $modsTxt -Anchor $root -Expected $autoExpected -Label "lab $Phase")
    if ((Get-FileHash -LiteralPath $modsTxt -Algorithm SHA256).Hash -ne $script:modsTxtBaselineHash) {
        throw "Lab mods.txt changed during run ($Phase)"
    }
}
function Clear-LabMarkers {
    foreach ($path in @(
        (Join-Path $lab 'autopick-stage.txt'), (Join-Path $lab 'autopick-result.txt'),
        (Join-Path $lab 'autopick-done.txt'), (Join-Path $lab 'autopick-error.txt'),
        (Join-Path $game 'autopick.lab'), (Join-Path $game 'autopick.ready'),
        (Join-Path $game 'driver-name.txt'),
        (Join-Path $pkm 'session.log'), (Join-Path $pkm 'snapshot.tsv'),
        (Join-Path $pkm 'snapshot.tmp'), (Join-Path $labmod 'enabled.txt')
    )) {
        Remove-LabFile $path
    }
    $gameFull = Assert-PathChainSafe -Path $game -Anchor $root
    foreach ($f in @(Get-ChildItem -LiteralPath $gameFull -Filter "driver-$Tag-stage*.txt" -File -ErrorAction Ignore)) {
        Assert-PathChainSafe -Path $f.FullName -Anchor $root | Out-Null
        Assert-NotReparse $f.FullName
        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
    }
}
function Assert-LabBase([string]$Phase) {
    Assert-LabLockHeld -Lock $lock
    Assert-SteamAndSessionIdle -Phase $Phase
    foreach ($path in @(
        $root, $work, $lab, $game, $bin, $exe, $ue, $mods, $pkm, $inspector, $ins, $labmod, $labdriver,
        $autopick, $autopickScripts, $autopickMain, $autopickConfig, $modsTxt,
        $profile, $workshop, $dist, $driver, $fixture, $evidence, (Join-Path $game 'pkm-lab-only'),
        (Join-Path $bin 'steam_appid.txt'), (Join-Path $ue 'UE4SS.dll'), (Join-Path $ue 'UE4SS.log'),
        (Join-Path $lab 'resume.txt'), (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab'),
        (Join-Path $game 'hud.ready'), (Join-Path $game 'box.lab'), (Join-Path $game 'ring.lab'),
        (Join-Path $game 'autopick.lab'), (Join-Path $game 'autopick.ready'),
        (Join-Path $pkm 'overrides.pkm'), (Join-Path $pkm 'language.txt'), (Join-Path $labmod 'enabled.txt'),
        (Join-Path $game 'driver-name.txt'), (Join-Path $lab 'autopick-stage.txt'),
        (Join-Path $lab 'autopick-result.txt'), (Join-Path $lab 'autopick-done.txt'),
        (Join-Path $lab 'autopick-error.txt')
    )) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    foreach ($dir in @($pkm, $profile, $workshop, $inspector, $labmod, $dist)) {
        if (![IO.Directory]::Exists($dir)) { throw "Missing directory $dir" }
        Assert-TreeHasNoReparse $dir
    }
    foreach ($path in $backupPaths) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    if ((Get-Content -LiteralPath (Join-Path $game 'pkm-lab-only') -Raw).Trim() -ne 'isolated' -or
        (Get-Content -LiteralPath (Join-Path $bin 'steam_appid.txt') -Raw).Trim() -ne '1623730' -or
        (Get-FileHash -LiteralPath (Join-Path $ue 'UE4SS.dll')).Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA' -or
        (Get-FileHash -LiteralPath $exe).Hash -ne '034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2' -or
        (Test-Path -LiteralPath (Join-Path $bin 'dsound.dll'))) {
        throw "Isolated lab guard ($Phase)"
    }
    $settings = Get-Content -LiteralPath (Join-Path $game 'Mods\PalModSettings.ini') -Raw
    if (!$settings.Contains("WorkshopRootDir=$lab\workshop") -or
        !(Test-Path -LiteralPath (Join-Path $inspector 'enabled.txt')) -or
        !(Test-Path -LiteralPath $ins) -or
        !(Test-Path -LiteralPath $labdriver) -or
        !(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
        (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab'))) {
        throw "Isolated lab markers ($Phase)"
    }
    if (![IO.File]::Exists($modsTxt) -or [IO.Directory]::Exists($modsTxt)) { throw "Missing lab mods.txt ($Phase)" }
    Assert-NotReparse $modsTxt
    Assert-OriginAutoPick $Phase
    Assert-SharedFixture -ModsDir $mods -Anchor $root
    $distFiles = @(Get-ChildItem -LiteralPath $dist -Recurse -File -Force | Sort-Object FullName)
    if ($distFiles.Count -ne 10) { throw 'Fork dist package count' }
    return $distFiles
}
function Install-Package([object[]]$DistFiles) {
    foreach ($file in $DistFiles) {
        $rel = $file.FullName.Substring($dist.Length + 1)
        $to = Assert-PathChainSafe -Path (Join-Path $pkm $rel) -Anchor $root
        $parent = Split-Path -Parent $to
        $parentFull = Assert-PathChainSafe -Path $parent -Anchor $root
        if (![IO.Directory]::Exists($parentFull)) { [void][IO.Directory]::CreateDirectory($parentFull); Assert-NotReparse $parentFull }
        if ([IO.Directory]::Exists($to)) { throw "Package target is a directory: $to" }
        Copy-Item -LiteralPath $file.FullName -Destination $to -Force
        if ((Get-FileHash -LiteralPath $to).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
            throw "Package copy mismatch $rel"
        }
    }
}
function Write-LabText([string]$Path, [string]$Value, [switch]$NoNewline) {
    $full = Assert-PathChainSafe -Path $Path -Anchor $root
    if ([IO.Directory]::Exists($full)) { throw "Unexpected directory at $full" }
    if ([IO.File]::Exists($full)) { Assert-NotReparse $full }
    if ($NoNewline) { Set-Content -LiteralPath $full -Value $Value -NoNewline -Encoding ascii }
    else { Set-Content -LiteralPath $full -Value $Value -Encoding ascii }
}
function Copy-Evidence([string]$From, [string]$To) {
    for ($i = 0; $i -lt 12; $i++) {
        if (![IO.File]::Exists($From)) { return }
        try {
            $full = Assert-PathChainSafe -Path $To -Anchor $root
            if ([IO.Directory]::Exists($full)) { throw "Evidence target is a directory $full" }
            Copy-Item -LiteralPath $From -Destination $full -Force -ErrorAction Stop
            return
        } catch {
            Start-Sleep -Milliseconds 250
        }
    }
    Write-Warning "Could not copy evidence $From"
}
if (-not ('LabWindow' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class LabWindow {
  public delegate bool Visitor(IntPtr window, IntPtr arg);
  [DllImport("user32.dll")] public static extern bool EnumWindows(Visitor visitor,IntPtr arg);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window,out uint pid);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr window,System.Text.StringBuilder name,int size);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window,uint message,IntPtr w,IntPtr l);
  public static void CloseLab(uint target) {
    EnumWindows((w,unused)=>{
      GetWindowThreadProcessId(w,out var pid);
      if(pid==target) {
         var name=new System.Text.StringBuilder(128);
         GetClassName(w,name,128);
         if(name.ToString()=="UnrealWindow") PostMessage(w,0x10,IntPtr.Zero,IntPtr.Zero);
      }
      return true;
    },IntPtr.Zero);
  }
}
'@
}
function Close-LabGracefully($Process) {
    if ($Process.HasExited) { return }
    $Process.Refresh()
    if ($Process.Path -cne $exe) { throw 'Wrong process path' }
    if (!$Process.CloseMainWindow()) { [LabWindow]::CloseLab($Process.Id) }
    if (!$Process.WaitForExit(30000)) {
        [LabWindow]::CloseLab($Process.Id)
        if (!$Process.WaitForExit(15000)) { throw 'Lab did not close; no forced shutdown' }
    }
}
function Assert-AutoPickLaunchState([int]$Stage, [string]$DriverName) {
    Assert-LabLockHeld -Lock $lock
    Assert-SteamAndSessionIdle -Phase "stage $Stage launch"
    foreach ($path in @(
        (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab'), (Join-Path $game 'hud.ready'),
        (Join-Path $game 'box.lab'), (Join-Path $game 'ring.lab'), (Join-Path $game 'autopick.lab'),
        (Join-Path $game 'autopick.ready'), (Join-Path $game 'driver-name.txt'),
        (Join-Path $lab 'autopick-stage.txt'), (Join-Path $lab 'autopick-result.txt'),
        (Join-Path $lab 'autopick-done.txt'), (Join-Path $lab 'autopick-error.txt'),
        (Join-Path $labmod 'enabled.txt'), $ins, $labdriver, $driver, $fixture,
        $autopick, $autopickScripts, $autopickMain, $autopickConfig, $modsTxt
    )) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
        (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'autopick.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'autopick.ready')) -or
        (Get-Content -LiteralPath (Join-Path $game 'autopick.lab') -Raw).Trim() -ne 'lab' -or
        (Get-Content -LiteralPath (Join-Path $lab 'autopick-stage.txt') -Raw).Trim() -ne "$Stage" -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-result.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-done.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-error.txt')) -or
        (Get-Content -LiteralPath (Join-Path $game 'driver-name.txt') -Raw).Trim() -ne $DriverName -or
        !(Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) {
        throw "Deployed markers invalid before stage $Stage"
    }
    if ((Get-PackageHashLines -Base $pkm -Anchor $root) -join "`n" -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) {
        throw "Loaded package mismatch before stage $Stage"
    }
    if ((Get-FileHash -LiteralPath $ins).Hash -ne (Get-FileHash -LiteralPath $fixture).Hash) { throw "Fixture mismatch before stage $Stage" }
    if ((Get-FileHash -LiteralPath $labdriver).Hash -ne (Get-FileHash -LiteralPath $driver).Hash) { throw 'Lab driver mismatch before launch' }
    if ((Get-Content -LiteralPath (Join-Path $game 'pkm-lab-only') -Raw).Trim() -ne 'isolated' -or
        (Get-Content -LiteralPath (Join-Path $bin 'steam_appid.txt') -Raw).Trim() -ne '1623730' -or
        (Get-FileHash -LiteralPath (Join-Path $ue 'UE4SS.dll')).Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA' -or
        (Get-FileHash -LiteralPath $exe).Hash -ne '034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2' -or
        (Test-Path -LiteralPath (Join-Path $bin 'dsound.dll'))) {
        throw "Isolated lab guard (stage $Stage launch)"
    }
    Assert-OriginAutoPick "stage $Stage launch"
    Assert-LabAutoPickEnabled "stage $Stage launch"
    $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $DriverName) -Anchor $root
    if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $DriverName" }
    foreach ($p in @($pkm, $profile, $workshop, $inspector, $labmod, $dist)) { Assert-TreeHasNoReparse $p }
}

$lock = $null
$suiteOk = $false
$failure = $null
$backedUp = $false
$baseProtected = $null
$afterRestore = $null
$script:modsTxtBaselineHash = $null
$baseMarkerHashes = @{}
$distBaseline = $null
$expectedCases = @(Get-AutoPickCases)
$priorChecksum = 'inherit'
$activeProcess = $null

try {
    if (Test-Path -LiteralPath $evidence) { throw 'Evidence label already exists' }
    if (Test-Path -LiteralPath $summary) { throw 'Summary already exists' }
    $lock = Enter-LabLock -Work $work -Root $root -Tag $Tag
    $baseProtected = Get-ProtectedState
    [void](Assert-LabBase -Phase 'preflight')
    $distBaseline = @(Get-PackageHashLines -Base $dist -Anchor $root)
    if ((Test-Path -LiteralPath (Join-Path $pkm 'overrides.pkm')) -or
        (Test-Path -LiteralPath (Join-Path $pkm 'language.txt'))) {
        throw 'Lab personal configuration is not at the expected empty baseline'
    }
    if ((Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'autopick.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'autopick.ready')) -or
        (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or
        (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-stage.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-result.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-done.txt')) -or
        (Test-Path -LiteralPath (Join-Path $lab 'autopick-error.txt'))) {
        throw 'Lab stage markers are not clean'
    }
    if ([IO.File]::Exists($autopick)) { throw 'Lab AutoPick2 path is an unexpected file' }
    [void](Assert-AutoPickIsolationSample -Base $autopick -ModsTxt $modsTxt -Anchor $root -Expected $autoExpected -Label 'preflight')
    $script:modsTxtBaselineHash = (Get-FileHash -LiteralPath $modsTxt -Algorithm SHA256).Hash

    foreach ($path in @($evidence, $pkgBackup, $profileBackup, $insBackup, $labDriverBackup)) {
        $full = Assert-PathChainSafe -Path $path -Anchor $root
        if (Test-Path -LiteralPath $full) { throw "Path already exists: $full" }
    }
    $evidenceFull = Assert-PathChainSafe -Path $evidence -Anchor $root
    [void][IO.Directory]::CreateDirectory($evidenceFull)
    $parentEvidence = Split-Path -Parent $evidenceFull
    if (![IO.Directory]::Exists($parentEvidence)) { throw 'Evidence parent missing' }
    Assert-TreeHasNoReparse $parentEvidence
    Assert-NotReparse $evidenceFull

    # Backups are made only after all path/environment guards pass.
    Copy-TreeSafe -From $pkm -To $pkgBackup -Anchor $root
    Copy-TreeSafe -From $profile -To $profileBackup -Anchor $root
    Copy-Item -LiteralPath $ins -Destination $insBackup -Force
    Copy-Item -LiteralPath $labdriver -Destination $labDriverBackup -Force
    if ((Get-FileHash -LiteralPath $insBackup).Hash -ne (Get-FileHash -LiteralPath $ins).Hash -or
        (Get-FileHash -LiteralPath $labDriverBackup).Hash -ne (Get-FileHash -LiteralPath $labdriver).Hash) {
        throw 'Backup file hash mismatch'
    }
    $insBackupHash = (Get-FileHash -LiteralPath $insBackup).Hash
    $labDriverBackupHash = (Get-FileHash -LiteralPath $labDriverBackup).Hash
    $pkgBackupManifest = Get-PathManifest -Path $pkgBackup -Anchor $root
    $profileBackupManifest = Get-PathManifest -Path $profileBackup -Anchor $root
    $backedUp = $true

    # Baseline shared lab markers must be restored byte-for-byte at the end.
    foreach ($marker in @('panel.lab', 'world.lab', 'hud.ready')) {
        $markerPath = Assert-PathChainSafe -Path (Join-Path $game $marker) -Anchor $root
        if (![IO.File]::Exists($markerPath)) { throw "Missing shared lab baseline marker $marker" }
        Assert-NotReparse $markerPath
        $baseMarkerHashes[$marker] = (Get-FileHash -LiteralPath $markerPath).Hash
    }

    # The fixture asserts Chinese UI captions; force zh-Hans after backup.
    Write-LabText (Join-Path $pkm 'language.txt') 'zh-Hans' -NoNewline
    [void](Assert-LabAutoPickEnabled 'pre-run')
    Note 'AutoPick2 pre-existing isolated sample validated read-only; no copy, enable or restore performed'
    Note "AutoPick2 origin main.lua sha256=$autoHash config.lua sha256=$autoConfigHash"
    Note "AutoPick2 lab preexisting=True mods.txt baseline_sha256=$($script:modsTxtBaselineHash) (untouched)"
    Note "Shared-key control fixture: DirectOther sha256=$sharedFixtureHash"

    Write-PackageManifest -Directory $evidence -Anchor $root -Lines $distBaseline
    Note 'Fork package SHA-256 baseline:'
    foreach ($line in $distBaseline) { Note "  $line" }
    foreach ($line in (Get-IsolationProvenance -Root $root -InvokePath $PSCommandPath -CommonPath (Join-Path $PSScriptRoot 'Isolation.Common.ps1') -FixturePath $fixture -DriverPath $driver)) { Note $line }

    for ($stage = 0; $stage -le 3; $stage++) {
        $case = $expectedCases[$stage]
        $stageDir = Join-Path $evidence "stage$stage"
        $stageDirFull = Assert-PathChainSafe -Path $stageDir -Anchor $root
        $distFiles = @(Assert-LabBase -Phase "stage $stage deploy")
        Assert-PackageLines -Lines @(Get-PackageHashLines -Base $dist -Anchor $root) -Expected $distBaseline
        [void](Assert-LabAutoPickEnabled "stage $stage before write")
        if (Test-Path -LiteralPath $stageDirFull) { throw "Stage directory exists $stageDirFull" }
        [void][IO.Directory]::CreateDirectory($stageDirFull)
        Assert-NotReparse $stageDirFull

        Clear-LabMarkers
        if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
            !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
            !(Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
            (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'autopick.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'autopick.ready')) -or
            (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or
            (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'autopick-stage.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'autopick-result.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'autopick-done.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'autopick-error.txt'))) {
            throw "Cleanup markers failed before stage $stage"
        }
        $gameFull = Assert-PathChainSafe -Path $game -Anchor $root
        if (@(Get-ChildItem -LiteralPath $gameFull -Filter "driver-$Tag-stage*.txt" -File -ErrorAction Ignore).Count -gt 0) {
            $leftStale = @(Remove-DriverLogsForTag -GameDir $game -Tag $Tag -Anchor $root -TimeoutSeconds 2)
            if ($leftStale.Count -gt 0) {
                Note "Locked stale driver logs remain before stage ${stage}: $($leftStale -join ',')"
            }
        }
        Install-Package $distFiles
        $labDriverTarget = Assert-PathChainSafe -Path $labdriver -Anchor $root
        if ([IO.Directory]::Exists($labDriverTarget)) { throw "Lab driver target is a directory: $labDriverTarget" }
        if ([IO.File]::Exists($labDriverTarget)) { Assert-NotReparse $labDriverTarget }
        Copy-Item -LiteralPath $driver -Destination $labDriverTarget -Force
        if ((Get-FileHash -LiteralPath $labDriverTarget).Hash -ne (Get-FileHash -LiteralPath $driver).Hash) { throw 'Lab driver copy mismatch' }
        Write-LabText (Join-Path $labmod 'enabled.txt') ''
        $insTarget = Assert-PathChainSafe -Path $ins -Anchor $root
        if ([IO.Directory]::Exists($insTarget)) { throw "Fixture target is a directory: $insTarget" }
        if ([IO.File]::Exists($insTarget)) { Assert-NotReparse $insTarget }
        Copy-Item -LiteralPath $fixture -Destination $insTarget -Force
        if ((Get-FileHash -LiteralPath $insTarget).Hash -ne (Get-FileHash -LiteralPath $fixture).Hash) { throw 'Fixture copy mismatch' }
        Write-LabText (Join-Path $lab 'autopick-stage.txt') "$stage"
        Write-LabText (Join-Path $game 'autopick.lab') 'lab'
        $driverName = "driver-$Tag-stage$stage.txt"
        if ($driverName -notmatch '^driver-[a-z0-9]+-stage[0-3]\.txt$') { throw 'Driver name shape' }
        $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $driverName) -Anchor $root
        if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $driverName" }
        Write-LabText (Join-Path $game 'driver-name.txt') $driverName

        Assert-AutoPickLaunchState $stage $driverName
        $before = Get-ProtectedState
        Assert-AutoPickLaunchState $stage $driverName

        $argsGame = @("-UserDir=$profile", '-NoSteam', '-unattended', '-NoSplash', '-NoSound', '-windowed', '-ResX=1440', '-ResY=900', '-NoLoadingScreen', "-abslog=$stageDirFull\game.log")
        $dumpBaseline = Get-DumpManifest -DumpDir $ue
        $proc = Start-Process -FilePath $exe -WorkingDirectory $bin -ArgumentList $argsGame -WindowStyle Hidden -PassThru
        $activeProcess = $proc
        Note "Start stage $stage pid=$($proc.Id)"
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        while ((Get-Date) -lt $deadline -and !$proc.HasExited) {
            if ((Test-Path -LiteralPath (Join-Path $lab 'autopick-done.txt')) -or (Test-Path -LiteralPath (Join-Path $lab 'autopick-error.txt'))) {
                Start-Sleep -Milliseconds 1000
                break
            }
            Start-Sleep -Milliseconds 500
        }
        if (!$proc.HasExited) { Close-LabGracefully $proc }
        try { $proc.WaitForExit(5000) | Out-Null } catch { }
        $activeProcess = $null
        if ($proc.HasExited) { $exitCode = $proc.ExitCode } else { throw "Stage $stage process did not exit" }

        foreach ($pair in @(
            @((Join-Path $ue 'UE4SS.log'), 'UE4SS.log'),
            @((Join-Path $pkm 'session.log'), 'session.log'),
            @((Join-Path $pkm 'snapshot.tsv'), 'snapshot.tsv'),
            @((Join-Path $pkm 'overrides.pkm'), 'overrides.pkm'),
            @((Join-Path $game $driverName), 'driver.txt'),
            @((Join-Path $lab 'autopick-result.txt'), 'autopick-result.txt'),
            @((Join-Path $lab 'autopick-done.txt'), 'autopick-done.txt'),
            @((Join-Path $lab 'autopick-error.txt'), 'autopick-error.txt')
        )) { Copy-Evidence $pair[0] (Join-Path $stageDirFull $pair[1]) }
        foreach ($name in @('UE4SS.log', 'session.log', 'snapshot.tsv', 'overrides.pkm', 'driver.txt', 'autopick-result.txt', 'autopick-done.txt')) {
            $evidencePath = Assert-PathChainSafe -Path (Join-Path $stageDirFull $name) -Anchor $root
            if (![IO.File]::Exists($evidencePath)) { throw "Stage $stage missing evidence $name" }
            Assert-NotReparse $evidencePath
        }
        Write-ExitEvidence -RunDir $stageDirFull -Anchor $root -ExitCode $exitCode -DumpDir $ue `
            -DumpBaseline $dumpBaseline -ForbiddenMarkers @((Join-Path $lab 'autopick-error.txt'))
        $loaded = @(Get-PackageHashLines -Base $pkm -Anchor $root)
        Write-PackageManifest -Directory $stageDirFull -Anchor $root -Lines $loaded -Expected $distBaseline
        $after = Get-ProtectedState
        $delta = @(Compare-Object -ReferenceObject $before -DifferenceObject $after -CaseSensitive)
        if ($delta.Count -gt 0) {
            $deltaPath = Assert-PathChainSafe -Path (Join-Path $stageDirFull 'protected-delta.txt') -Anchor $root
            $delta | ForEach-Object { $_.InputObject } | Set-Content -LiteralPath $deltaPath -Encoding utf8
            throw "Protected state changed in stage $stage"
        }
        if ($exitCode -ne 0) { throw "Stage $stage exit code $exitCode" }
        if (Test-Path -LiteralPath (Join-Path $lab 'autopick-error.txt')) {
            throw "Stage $stage fixture error: $(Get-Content -LiteralPath (Join-Path $lab 'autopick-error.txt') -Raw)"
        }
        if (Test-Path -LiteralPath (Join-Path $stageDirFull 'autopick-error.txt')) {
            throw "Stage $stage fixture error: $(Get-Content -LiteralPath (Join-Path $stageDirFull 'autopick-error.txt') -Raw)"
        }
        $checked = Assert-AutoPickStage -Directory $stageDirFull -Stage $stage -Case $case -ExpectedConfig $priorChecksum
        $priorChecksum = $checked.Checksum
        $cdo = $checked.Cdo
        $dismissed = $checked.Dismissed
        $liveOverrides = Assert-PathChainSafe -Path (Join-Path $pkm 'overrides.pkm') -Anchor $root
        if (![IO.File]::Exists($liveOverrides)) { throw "Missing live overrides.pkm after stage $stage" }
        if ((Get-FileHash -LiteralPath $liveOverrides).Hash -ne (Get-FileHash -LiteralPath (Join-Path $stageDirFull 'overrides.pkm')).Hash) {
            throw "Stage $stage saved override evidence differs from live file"
        }
        Assert-LabAutoPickEnabled "stage $stage after"
        if (($loaded -join "`n") -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) { throw "Stage $stage loaded package differs" }
        Note "Stage $stage OK counts=$($case.Counts -join ',') cdo=$($cdo.Expected -join ',') samples=$($cdo.Samples) snapshot=$($case.Snapshot -join ',') dismissed_login_dialogs=$dismissed"
    }
    $suiteOk = $true
} catch {
    $failure = $_
    if ($lock -and (Test-Path -LiteralPath $evidence)) {
        try { Note "FAILED: $($_.Exception.Message)" } catch { }
    }
} finally {
    $activeProcess = $null
}

$restoreOk = $false
$restoreError = $null
$driverLeftovers = @()
if ($backedUp) {
    try {
        Assert-LabLockHeld -Lock $lock
        Assert-NoGameProcesses -Phase 'restore'
        foreach ($path in @(
            $pkm, $profile, $ins, $labdriver, $autopick, $autopickScripts, $autopickMain, $autopickConfig, $modsTxt,
            $pkgBackup, $profileBackup, $insBackup, $labDriverBackup,
            (Join-Path $lab 'autopick-stage.txt'), (Join-Path $lab 'autopick-result.txt'),
            (Join-Path $lab 'autopick-done.txt'), (Join-Path $lab 'autopick-error.txt'),
            (Join-Path $game 'autopick.lab'), (Join-Path $game 'autopick.ready'),
            (Join-Path $game 'driver-name.txt'), (Join-Path $labmod 'enabled.txt')
        )) {
            Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
        }
        if (!(Test-Path -LiteralPath $pkgBackup) -or !(Test-Path -LiteralPath $profileBackup) -or
            !(Test-Path -LiteralPath $insBackup) -or !(Test-Path -LiteralPath $labDriverBackup)) {
            throw 'Backup incomplete; lab not restored'
        }
        Assert-LabLockHeld -Lock $lock
        Assert-NoGameProcesses -Phase 'restore write'
        Restore-DirectoryExact -Backup $pkgBackup -Target $pkm -Anchor $root
        Restore-DirectoryExact -Backup $profileBackup -Target $profile -Anchor $root
        Restore-FileExact -Backup $insBackup -Target $ins -Anchor $root
        Restore-FileExact -Backup $labDriverBackup -Target $labdriver -Anchor $root
        [void](Assert-LabAutoPickEnabled 'restore')
        Remove-LabFile (Join-Path $lab 'autopick-stage.txt')
        Remove-LabFile (Join-Path $lab 'autopick-result.txt')
        Remove-LabFile (Join-Path $lab 'autopick-done.txt')
        Remove-LabFile (Join-Path $lab 'autopick-error.txt')
        Remove-LabFile (Join-Path $game 'autopick.lab')
        Remove-LabFile (Join-Path $game 'autopick.ready')
        Remove-LabFile (Join-Path $game 'driver-name.txt')
        Remove-LabFile (Join-Path $labmod 'enabled.txt')
        $gameFull = Assert-PathChainSafe -Path $game -Anchor $root
        $driverLeftovers = @(Remove-DriverLogsForTag -GameDir $game -Tag $Tag -Anchor $root -TimeoutSeconds 3)
        Compare-Manifest -Expected $pkgBackupManifest -Actual (Get-PathManifest -Path $pkm -Anchor $root) -Label 'restored package'
        Compare-Manifest -Expected $profileBackupManifest -Actual (Get-PathManifest -Path $profile -Anchor $root) -Label 'restored profile'
        if ((Get-FileHash -LiteralPath $ins).Hash -ne $insBackupHash) { throw 'Restored inspector hash mismatch' }
        if ((Get-FileHash -LiteralPath $labdriver).Hash -ne $labDriverBackupHash) { throw 'Restored lab driver hash mismatch' }
        foreach ($markerPath in @(
            (Join-Path $lab 'autopick-stage.txt'), (Join-Path $lab 'autopick-result.txt'),
            (Join-Path $lab 'autopick-done.txt'), (Join-Path $lab 'autopick-error.txt'),
            (Join-Path $game 'autopick.lab'), (Join-Path $game 'autopick.ready'),
            (Join-Path $game 'driver-name.txt'), (Join-Path $labmod 'enabled.txt'))) {
            if (Test-Path -LiteralPath $markerPath) { throw "Restore left test marker $markerPath" }
        }
        if ((Test-Path -LiteralPath (Join-Path $pkm 'overrides.pkm')) -or
            (Test-Path -LiteralPath (Join-Path $pkm 'language.txt'))) {
            throw 'Restore left personal configuration'
        }
        foreach ($marker in @('panel.lab', 'world.lab', 'hud.ready')) {
            $markerPath = Assert-PathChainSafe -Path (Join-Path $game $marker) -Anchor $root
            if (![IO.File]::Exists($markerPath)) { throw "Restore lost shared marker $marker" }
            if ($baseMarkerHashes.ContainsKey($marker) -and
                (Get-FileHash -LiteralPath $markerPath).Hash -ne $baseMarkerHashes[$marker]) {
                throw "Shared lab marker changed: $marker"
            }
        }
        Assert-OriginAutoPick 'restore'
        if ($null -ne $distBaseline -and ($distBaseline -join "`n") -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) {
            throw 'Distribution source changed during run'
        }
        $restoreOk = $true
    } catch {
        $restoreError = $_
    }
} elseif ($null -eq $lock) {
    $restoreOk = $true
} else {
    # Failure before backup creation: no lab write had happened yet.
    $restoreOk = $true
}

$postProtectedError = $null
if ($restoreOk) {
    try {
        $afterRestore = Get-ProtectedState
        if ($null -ne $baseProtected) {
            $delta = @(Compare-Object -ReferenceObject $baseProtected -DifferenceObject $afterRestore -CaseSensitive)
            if ($delta.Count -gt 0) {
                $deltaFile = Assert-PathChainSafe -Path (Join-Path $evidence 'post-restore-delta.txt') -Anchor $root
                $delta | Select-Object -First 8 | ForEach-Object { $_.InputObject } | Set-Content -LiteralPath $deltaFile -Encoding utf8
                throw 'Protected state changed after restore'
            }
        }
    } catch {
        $postProtectedError = $_
    }
}

if ($lock -and (Test-Path -LiteralPath $evidence)) {
    if (!$restoreOk) {
        $msg = "RESTORE FAILED: $($restoreError.Exception.Message); lab NOT restored; backups kept at $work for tag $Tag"
        try { Note $msg } catch { }
        Exit-LabLock $lock
        throw $msg
    }
    if ($null -ne $postProtectedError) {
        try { Note "FAILED: $($postProtectedError.Exception.Message) (restored lab, backup kept)" } catch { }
        Exit-LabLock $lock
        throw $postProtectedError.Exception.Message
    }
    try {
        $postFile = Assert-PathChainSafe -Path (Join-Path $evidence 'post-restore.txt') -Anchor $root
        Set-Content -LiteralPath $postFile -Value "restore=verified`nprotected_before=$($baseProtected.Count)`nprotected_after=$($afterRestore.Count)`ndriver_logs_left=$($driverLeftovers -join ',')`n" -Encoding ascii
        $leftNote = if ($driverLeftovers.Count -gt 0) { "; driver logs left in ignored lab: $($driverLeftovers -join ',')" } else { '' }
        Note "Restore verified: package, profile, inspector, lab driver and test markers restored; pre-existing AutoPick2 and lab mods.txt left untouched; protected files unchanged$leftNote"
    } catch {
        $postProtectedError = $_
    }
}
if ($null -ne $postProtectedError) {
    if ($lock) { Exit-LabLock $lock }
    throw $postProtectedError.Exception
}
if ($restoreOk -and $backedUp -and $null -eq $failure) {
    foreach ($backup in @($pkgBackup, $profileBackup, $insBackup, $labDriverBackup)) {
        try {
            $full = Assert-PathChainSafe -Path $backup -Anchor $root
            if ([IO.Directory]::Exists($full)) { Remove-TreeSafe -Path $full -Anchor $root }
            elseif ([IO.File]::Exists($full)) { Remove-Item -LiteralPath $full -Force -ErrorAction Stop }
        } catch { Write-Warning "Could not remove verified backup $backup" }
    }
}
if ($restoreOk -and $backedUp -and $null -ne $failure -and $null -eq $postProtectedError) {
    # The suite failed but the lab was safely restored; backups can be removed.
    foreach ($backup in @($pkgBackup, $profileBackup, $insBackup, $labDriverBackup)) {
        try {
            $full = Assert-PathChainSafe -Path $backup -Anchor $root
            if ([IO.Directory]::Exists($full)) { Remove-TreeSafe -Path $full -Anchor $root }
            elseif ([IO.File]::Exists($full)) { Remove-Item -LiteralPath $full -Force -ErrorAction Stop }
        } catch { Write-Warning "Could not remove verified backup $backup" }
    }
}
if ($null -ne $failure) {
    if ($lock) { Exit-LabLock $lock }
    Write-Output "Failure evidence kept at $evidence"
    throw $failure
}
if (!$suiteOk) {
    if ($lock) { Exit-LabLock $lock }
    throw 'Isolation suite did not complete'
}
if ($null -eq $lock) { throw 'Missing lab lock at completion' }
Note "All four stages passed; protected files before=$($baseProtected.Count) after=$($afterRestore.Count) changes=0"
Exit-LabLock $lock
