[CmdletBinding()]
param(
    [string]$Tag = 'palpanel1',
    [int]$TimeoutSeconds = 220,
    [string]$Lab = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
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
$palscouter = Join-Path $mods 'PalScouter'
$palscripts = Join-Path $palscouter 'Scripts'
$paldll = Join-Path $palscouter 'dlls\main.dll'
$profile = Join-Path $lab 'profile'
$workshop = Join-Path $lab 'workshop'
$dist = Join-Path $root 'dist\PalKeyManager'
$driver = Join-Path $root 'build\tests\lab_driver.dll'
$fixture = Join-Path $PSScriptRoot 'palscouter-launch.lua'
$evidence = Join-Path $work "evidence\$Tag"
$summary = Join-Path $evidence 'summary.txt'
$realSaved = Join-Path $env:LOCALAPPDATA 'Pal\Saved'
$originGame = 'D:\Program Files\Steam\steamapps\common\Palworld'
$originWorkshop = 'D:\Program Files\Steam\steamapps\workshop\content\1623730'

$pkgBackup = Join-Path $work "palpanel-package-$Tag"
$insBackup = Join-Path $work "palpanel-inspector-$Tag.lua"
$profileBackup = Join-Path $work "palpanel-profile-$Tag"
$labDriverBackup = Join-Path $work "palpanel-labdriver-$Tag.dll"
$hudBackup = Join-Path $work "palpanel-hud-$Tag.txt"
$backupPaths = @($pkgBackup, $insBackup, $profileBackup, $labDriverBackup, $hudBackup)
$expectedHashes = @{
    "$palscripts\main.lua" = '5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2'
    "$palscripts\config.lua" = '77113382564FFBD8399340626AE0D1DD5332E93268015DF9308D5AD1F2DFF36D'
    $paldll = '37BA7E6FAB12D476CA9DE13500483A3C21062470FBC5262EE467EFBB5E8B0517'
}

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
function Clear-LabMarkers {
    foreach ($path in @(
        (Join-Path $lab 'palpanel-stage.txt'), (Join-Path $lab 'palpanel-result.txt'),
        (Join-Path $lab 'palpanel-done.txt'), (Join-Path $lab 'palpanel-error.txt'),
        (Join-Path $lab 'measure-done.txt'),
        (Join-Path $game 'hud.ready'), (Join-Path $game 'driver-name.txt'),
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
        $palscouter, $palscripts, (Join-Path $palscripts 'main.lua'), (Join-Path $palscripts 'config.lua'), $paldll,
        $profile, $workshop, $dist, $driver, $fixture, $evidence, (Join-Path $game 'pkm-lab-only'),
        (Join-Path $bin 'steam_appid.txt'), (Join-Path $ue 'UE4SS.dll'), (Join-Path $ue 'UE4SS.log'),
        (Join-Path $lab 'resume.txt'), (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab'),
        (Join-Path $game 'hud.ready'), (Join-Path $game 'box.lab'), (Join-Path $game 'ring.lab'),
        (Join-Path $pkm 'overrides.pkm'), (Join-Path $pkm 'language.txt'), (Join-Path $labmod 'enabled.txt'),
        (Join-Path $game 'driver-name.txt'), (Join-Path $lab 'palpanel-stage.txt'),
        (Join-Path $lab 'palpanel-result.txt'), (Join-Path $lab 'palpanel-done.txt'),
        (Join-Path $lab 'palpanel-error.txt'), (Join-Path $lab 'measure-done.txt')
    )) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    foreach ($dir in @($pkm, $profile, $workshop, $inspector, $labmod, $palscouter, $dist)) {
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
    $distFiles = @(Get-ChildItem -LiteralPath $dist -Recurse -File -Force | Sort-Object FullName)
    if ($distFiles.Count -ne 10) { throw 'Fork dist package count' }
    foreach ($file in $expectedHashes.Keys) {
        if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "PalScouter source changed: $file" }
    }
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
            if ([IO.File]::Exists($full)) { Assert-NotReparse $full }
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
function Assert-PalScouterSnapshot([string]$Path, [string]$Present, [string]$Absent, [int]$Stage) {
    if (![IO.File]::Exists($Path)) { throw "Missing snapshot $Path" }
    $rows = @(Import-Csv -LiteralPath $Path -Delimiter "`t" | Where-Object { $_.source -eq 'PalScouter' } | ForEach-Object { "$($_.vk):$($_.mask)" })
    if ($Present -and $rows -notcontains $Present) { throw "Stage $Stage snapshot missing $Present" }
    foreach ($item in ($Absent -split ',')) {
        if ($item -and $rows -contains $item) { throw "Stage $Stage snapshot unexpected $item" }
    }
    if ($rows -notcontains '119:65536') { throw "Stage $Stage other PalScouter binding changed" }
}
function Get-PalScouterHudTotal([string]$UeText, [int]$Stage) {
    $framePattern = '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] frameWindow (\d+) titleDraws=(\d+)\r?$'
    $frames = @([regex]::Matches($UeText, $framePattern))
    $markers = [regex]::Matches($UeText, '\[Lab2\] frameWindow').Count
    if ($frames.Count -ne 14 -or $markers -ne 14) { throw "Stage $Stage frameWindow count $($frames.Count) markers=$markers expected 14" }
    $draws = @()
    for ($i = 0; $i -lt 14; $i++) {
        $seq = [int]$frames[$i].Groups[1].Value
        if ($seq -ne ($i + 1)) { throw "Stage $Stage frameWindow sequence $seq expected $($i + 1)" }
        $draws += [int]$frames[$i].Groups[2].Value
    }
    $total = 0
    foreach ($d in $draws) { $total += $d }
    if ($Stage -eq 2) {
        if ($total -ne 0) { throw "Stage $Stage disabled panel still drew $total times" }
    } else {
        if ($total -le 0 -or $draws[13] -ne 0) { throw "Stage $Stage panel draw envelope total=$total last=$($draws[13])" }
    }
    return $total
}
function Assert-PalScouterPanelLog([string]$UeText, [hashtable]$DriverRead, [int]$Stage, [int]$ExpectedOnWindow, [int]$ExpectedOffWindow) {
    $eventPattern = '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[PalScouter\] Nearby panel (ON|OFF)\r?$'
    $events = @([regex]::Matches($UeText, $eventPattern))
    $markers = [regex]::Matches($UeText, '\[PalScouter\] Nearby panel').Count
    if ($markers -ne $events.Count) { throw "Stage $Stage unexpected Nearby panel log lines ($markers markers vs $($events.Count) events)" }
    $on = @($events | Where-Object { $_.Groups[2].Value -eq 'ON' })
    $off = @($events | Where-Object { $_.Groups[2].Value -eq 'OFF' })
    if ($Stage -eq 2) {
        if ($on.Count -ne 0 -or $off.Count -ne 0) { throw "Stage $Stage ON/OFF count $($on.Count)/$($off.Count) expected 0/0" }
    } else {
        if ($on.Count -ne 1 -or $off.Count -ne 1) { throw "Stage $Stage ON/OFF count $($on.Count)/$($off.Count) expected 1/1" }
        $onTime = Parse-IsolationTime $on[0].Groups[1].Value
        $offTime = Parse-IsolationTime $off[0].Groups[1].Value
        $onWindow = -1
        $offWindow = -1
        try { $onWindow = Get-KeyWindowIndex -Time $onTime -PressStamps $DriverRead.PressStamps -LastWindowMs 3000 }
        catch { throw "Stage $Stage ON timing outside key windows: $($_.Exception.Message)" }
        try { $offWindow = Get-KeyWindowIndex -Time $offTime -PressStamps $DriverRead.PressStamps -LastWindowMs 3000 }
        catch { throw "Stage $Stage OFF timing outside key windows: $($_.Exception.Message)" }
        if ($onWindow -ne $ExpectedOnWindow -or $offWindow -ne $ExpectedOffWindow) {
            throw "Stage $Stage ON/OFF windows $onWindow/$offWindow expected $ExpectedOnWindow/$ExpectedOffWindow"
        }
    }
}
function Assert-PalScouterLaunchState([int]$Stage, [string]$DriverName) {
    Assert-LabLockHeld -Lock $lock
    Assert-SteamAndSessionIdle -Phase "stage $Stage launch"
    foreach ($path in @(
        (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab'),
        (Join-Path $game 'box.lab'), (Join-Path $game 'ring.lab'),
        (Join-Path $game 'hud.ready'), (Join-Path $lab 'palpanel-stage.txt'),
        (Join-Path $game 'driver-name.txt'), (Join-Path $labmod 'enabled.txt'),
        $ins, $labdriver, $driver, $fixture
    )) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
        !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
        (Get-Content -LiteralPath (Join-Path $lab 'palpanel-stage.txt') -Raw).Trim() -ne "$Stage" -or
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
        (Test-Path -LiteralPath (Join-Path $bin 'dsound.dll'))) { throw "Isolated lab guard (stage $Stage launch)" }
    foreach ($file in $expectedHashes.Keys) {
        if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "PalScouter source changed before stage ${Stage}: $file" }
    }
    $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $DriverName) -Anchor $root
    if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $DriverName" }
    foreach ($p in @($pkm, $profile, $workshop, $inspector, $labmod, $palscouter, $dist)) { Assert-TreeHasNoReparse $p }
}

$lock = $null
$suiteOk = $false
$failure = $null
$backedUp = $false
$baseProtected = $null
$afterRestore = $null
$expectedCases = @(
    @{ Counts = @(2, 0, 2, 0); SnapshotPresent = '119:0'; SnapshotAbsent = '125:0'; Adapter = $false; Caption = 'F14'; Body = "PKM2`nPalScouter 5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2 TogglePanel F8 F14 -`n"; OnWindow = 0; OffWindow = 2; Request = $null },
    @{ Counts = @(1, 1, 1, 1); SnapshotPresent = '125:0'; SnapshotAbsent = '119:0'; Adapter = $true; Caption = '已禁用'; Body = "PKM2`nPalScouter 5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2 TogglePanel F8 OFF -`n"; OnWindow = 1; OffWindow = 3; Request = '[PalKeyManager] TogglePanel F8 -> F14 requested' },
    @{ Counts = @(1, 0, 1, 0); SnapshotPresent = $null; SnapshotAbsent = '119:0,125:0'; Adapter = $true; Caption = '更改按键'; Body = "PKM2`n"; OnWindow = -1; OffWindow = -1; Request = '[PalKeyManager] TogglePanel F8 -> OFF requested' },
    @{ Counts = @(2, 0, 2, 0); SnapshotPresent = '119:0'; SnapshotAbsent = '125:0'; Adapter = $false; Caption = $null; Body = "PKM2`n"; OnWindow = 0; OffWindow = 2; Request = $null }
)
$priorChecksum = 'inherit'
$activeProcess = $null

try {
    if (Test-Path -LiteralPath $evidence) { throw 'Evidence label already exists' }
    if (Test-Path -LiteralPath $summary) { throw 'Summary already exists' }
    $lock = Enter-LabLock -Work $work -Root $root -Tag $Tag
    $baseProtected = Get-ProtectedState
    [void](Assert-LabBase -Phase 'preflight')
    $distBaseline = @(Get-PackageHashLines -Base $dist -Anchor $root)
    if ((Test-Path -LiteralPath (Join-Path $pkm 'overrides.pkm')) -or (Test-Path -LiteralPath (Join-Path $pkm 'language.txt'))) {
        throw 'Lab personal configuration is not at the expected empty baseline'
    }
    if ((Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
        (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) {
        throw 'Lab stage markers are not clean'
    }
    foreach ($path in @($evidence, $pkgBackup, $profileBackup, $insBackup, $labDriverBackup, $hudBackup)) {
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
    Copy-Item -LiteralPath (Join-Path $game 'hud.ready') -Destination $hudBackup -Force
    if ((Get-FileHash -LiteralPath $insBackup).Hash -ne (Get-FileHash -LiteralPath $ins).Hash -or
        (Get-FileHash -LiteralPath $labDriverBackup).Hash -ne (Get-FileHash -LiteralPath $labdriver).Hash -or
        (Get-FileHash -LiteralPath $hudBackup).Hash -ne (Get-FileHash -LiteralPath (Join-Path $game 'hud.ready')).Hash) {
        throw 'Backup file hash mismatch'
    }
    $backedUp = $true
    $pkgBackupManifest = Get-PathManifest -Path $pkgBackup -Anchor $root
    $profileBackupManifest = Get-PathManifest -Path $profileBackup -Anchor $root
    $insBackupHash = (Get-FileHash -LiteralPath $insBackup).Hash
    $labDriverBackupHash = (Get-FileHash -LiteralPath $labDriverBackup).Hash
    $hudBackupHash = (Get-FileHash -LiteralPath $hudBackup).Hash

    # The fixture asserts Chinese UI captions; force zh-Hans after the empty
    # baseline is backed up. Restore replaces the whole pkm directory, so the
    # initial "no language.txt" baseline comes back with it.
    Write-LabText (Join-Path $pkm 'language.txt') 'zh-Hans' -NoNewline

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
        if (Test-Path -LiteralPath $stageDirFull) { throw "Stage directory exists $stageDirFull" }
        [void][IO.Directory]::CreateDirectory($stageDirFull)
        Assert-NotReparse $stageDirFull

        Clear-LabMarkers
        if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
            !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
            (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or
            (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-stage.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-result.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-done.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-error.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'measure-done.txt'))) {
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
        Write-LabText (Join-Path $lab 'palpanel-stage.txt') "$stage"
        $driverName = "driver-$Tag-stage$stage.txt"
        if ($driverName -notmatch '^driver-[a-z0-9]+-stage[0-3]\.txt$') { throw 'Driver name shape' }
        $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $driverName) -Anchor $root
        if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $driverName" }
        Write-LabText (Join-Path $game 'driver-name.txt') $driverName

        # Re-check environment, deployed state and source hashes before launch.
        Assert-PalScouterLaunchState -Stage $stage -DriverName $driverName
        $before = Get-ProtectedState
        # Final re-check immediately before starting the process, after the protected baseline.
        Assert-LabLockHeld -Lock $lock
        Assert-SteamAndSessionIdle -Phase "stage $stage launch final"
        if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or
            !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'hud.ready')) -or
            (Get-Content -LiteralPath (Join-Path $lab 'palpanel-stage.txt') -Raw).Trim() -ne "$stage" -or
            (Get-Content -LiteralPath (Join-Path $game 'driver-name.txt') -Raw).Trim() -ne $driverName -or
            !(Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) {
            throw "Deployed markers invalid before stage $stage"
        }
        if ((Get-PackageHashLines -Base $pkm -Anchor $root) -join "`n" -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) {
            throw "Loaded package mismatch before stage $stage"
        }
        if ((Get-FileHash -LiteralPath $ins).Hash -ne (Get-FileHash -LiteralPath $fixture).Hash) { throw "Fixture mismatch before stage $stage" }
        if ((Get-FileHash -LiteralPath $labdriver).Hash -ne (Get-FileHash -LiteralPath $driver).Hash) { throw 'Lab driver mismatch before launch' }
        $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $driverName) -Anchor $root
        if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $driverName" }
        foreach ($p in @($pkm, $profile, $workshop, $inspector, $labmod, $palscouter, $dist)) { Assert-TreeHasNoReparse $p }

        $argsGame = @("-UserDir=$profile", '-NoSteam', '-unattended', '-NoSplash', '-NoSound', '-windowed', '-ResX=1440', '-ResY=900', '-NoLoadingScreen', "-abslog=$stageDirFull\game.log")
        $dumpBaseline = Get-DumpManifest -DumpDir $ue
        $proc = Start-Process -FilePath $exe -WorkingDirectory $bin -ArgumentList $argsGame -WindowStyle Hidden -PassThru
        $activeProcess = $proc
        Note "Start stage $stage pid=$($proc.Id)"
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        while ((Get-Date) -lt $deadline -and !$proc.HasExited) {
            if ((Test-Path -LiteralPath (Join-Path $lab 'palpanel-done.txt')) -or (Test-Path -LiteralPath (Join-Path $lab 'palpanel-error.txt'))) {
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
            @((Join-Path $lab 'palpanel-result.txt'), 'palpanel-result.txt'),
            @((Join-Path $lab 'palpanel-done.txt'), 'palpanel-done.txt'),
            @((Join-Path $lab 'palpanel-error.txt'), 'palpanel-error.txt'),
            @((Join-Path $lab 'measure-done.txt'), 'measure-done.txt')
        )) { Copy-Evidence $pair[0] (Join-Path $stageDirFull $pair[1]) }
        foreach ($name in @('UE4SS.log', 'session.log', 'snapshot.tsv', 'overrides.pkm', 'driver.txt', 'palpanel-result.txt', 'palpanel-done.txt', 'measure-done.txt')) {
            $evidencePath = Assert-PathChainSafe -Path (Join-Path $stageDirFull $name) -Anchor $root
            if (![IO.File]::Exists($evidencePath)) { throw "Stage $stage missing evidence $name" }
            Assert-NotReparse $evidencePath
        }
        Write-ExitEvidence -RunDir $stageDirFull -Anchor $root -ExitCode $exitCode -DumpDir $ue `
            -DumpBaseline $dumpBaseline -ForbiddenMarkers @((Join-Path $lab 'palpanel-error.txt'))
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
        if (Test-Path -LiteralPath (Join-Path $lab 'palpanel-error.txt')) {
            throw "Stage $stage fixture error: $(Get-Content -LiteralPath (Join-Path $lab 'palpanel-error.txt') -Raw)"
        }
        if (Test-Path -LiteralPath (Join-Path $stageDirFull 'palpanel-error.txt')) {
            throw "Stage $stage fixture error: $(Get-Content -LiteralPath (Join-Path $stageDirFull 'palpanel-error.txt') -Raw)"
        }
        if (!(Test-Path -LiteralPath (Join-Path $stageDirFull 'palpanel-done.txt')) -or
            (Get-Content -LiteralPath (Join-Path $stageDirFull 'palpanel-done.txt') -Raw).Trim() -ne "$stage") {
            throw "Stage $stage missing completion marker"
        }
        if (!(Test-Path -LiteralPath (Join-Path $stageDirFull 'measure-done.txt')) -or
            (Get-Content -LiteralPath (Join-Path $stageDirFull 'measure-done.txt') -Raw).Trim() -ne '1') {
            throw "Stage $stage missing measure completion marker"
        }
        $result = @{}
        foreach ($line in (Get-Content -LiteralPath (Join-Path $stageDirFull 'palpanel-result.txt'))) {
            if ($line -match '^([a-z_]+)=(.*)$') { $result[$Matches[1]] = $Matches[2] }
        }
        if (!$result.ContainsKey('stage') -or $result.stage -ne "$stage") { throw "Stage $stage result stage" }

        $driverRead = Read-IsolationDriver -Path (Join-Path $stageDirFull 'driver.txt') -Keys @(119, 125, 119, 125) -ExpectedCounts $case.Counts -Label "PalScouter stage $stage"
        Assert-PalScouterSnapshot -Path (Join-Path $stageDirFull 'snapshot.tsv') -Present $case.SnapshotPresent -Absent $case.SnapshotAbsent -Stage $stage
        $checksum = Assert-OverridesExact -Path (Join-Path $stageDirFull 'overrides.pkm') -ExpectedBody $case.Body -Label "PalScouter stage $stage"
        $liveOverrides = Assert-PathChainSafe -Path (Join-Path $pkm 'overrides.pkm') -Anchor $root
        if (![IO.File]::Exists($liveOverrides)) { throw "Missing live overrides.pkm after stage $stage" }
        if ((Get-FileHash -LiteralPath $liveOverrides).Hash -ne (Get-FileHash -LiteralPath (Join-Path $stageDirFull 'overrides.pkm')).Hash) {
            throw "Stage $stage saved override evidence differs from live file"
        }
        Assert-SessionStartupConfig -SessionPath (Join-Path $stageDirFull 'session.log') -Expected $priorChecksum -Stage $stage
        $priorChecksum = $checksum

        $ueText = [IO.File]::ReadAllText((Join-Path $stageDirFull 'UE4SS.log'))
        $sessText = [IO.File]::ReadAllText((Join-Path $stageDirFull 'session.log'))
        $snapshotPath = Join-Path $stageDirFull 'snapshot.tsv'
        Assert-SnapshotPublication -Session $sessText -Path $snapshotPath -Rows ([IO.File]::ReadAllLines($snapshotPath).Count - 1)
        if ($ueText -match '\[Lab2\] error' -or $ueText.Contains('unmatched registration, inherited')) { throw "Stage $stage fixture or matcher error" }
        if (!$sessText.Contains('start PalScouter')) { throw "Stage $stage session baseline" }
        if ($sessText.Contains('adapter PalScouter') -ne $case.Adapter) { throw "Stage $stage adapter state" }
        $completePattern = "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] palpanel stage $stage complete\r?$"
        if ($stage -lt 3) {
            Assert-UiSaveLogs -SnapshotPath (Join-Path $stageDirFull 'snapshot.tsv') -UeText $ueText -Prefix 'palpanel' -Stage $stage -Caption $case.Caption -CompletePattern $completePattern
        } else {
            Assert-UiNoSaveLogs -UeText $ueText -Prefix 'palpanel' -Stage $stage -CompletePattern $completePattern
        }
        $hudTotal = Get-PalScouterHudTotal -UeText $ueText -Stage $stage
        Assert-PalScouterPanelLog -UeText $ueText -DriverRead $driverRead -Stage $stage -ExpectedOnWindow $case.OnWindow -ExpectedOffWindow $case.OffWindow
        if ($null -ne $case.Request) {
            if (!$ueText.Contains($case.Request)) { throw "Stage $stage expected request missing" }
        } elseif ($ueText -match '\[PalKeyManager\] TogglePanel F8 -> .* requested') {
            throw "Stage $stage unexpected request"
        }
        foreach ($file in $expectedHashes.Keys) {
            if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "PalScouter source changed after stage ${stage}: $file" }
        }
        if (($loaded -join "`n") -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) { throw "Stage $stage loaded package differs" }
        $dismissed = if ($result.ContainsKey('dismissed_login_dialogs')) { [int]$result.dismissed_login_dialogs } else { 0 }
        Note "Stage $stage OK present=$($case.SnapshotPresent) absent=$($case.SnapshotAbsent) hud_draws=$hudTotal dismissed_login_dialogs=$dismissed"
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
            $pkm, $profile, $ins, $labdriver, (Join-Path $game 'hud.ready'),
            $pkgBackup, $profileBackup, $insBackup, $labDriverBackup, $hudBackup,
            (Join-Path $lab 'palpanel-stage.txt'), (Join-Path $lab 'palpanel-result.txt'),
            (Join-Path $lab 'palpanel-done.txt'), (Join-Path $lab 'palpanel-error.txt'),
            (Join-Path $lab 'measure-done.txt'), (Join-Path $game 'driver-name.txt'),
            (Join-Path $labmod 'enabled.txt'), (Join-Path $game 'box.lab'), (Join-Path $game 'ring.lab'),
            (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab')
        )) {
            Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
        }
        if (!(Test-Path -LiteralPath $pkgBackup) -or !(Test-Path -LiteralPath $profileBackup) -or
            !(Test-Path -LiteralPath $insBackup) -or !(Test-Path -LiteralPath $labDriverBackup) -or
            !(Test-Path -LiteralPath $hudBackup)) { throw 'Backup incomplete; lab not restored' }
        # Re-verify conditions immediately before any restore write.
        Assert-LabLockHeld -Lock $lock
        Assert-NoGameProcesses -Phase 'restore write'
        Restore-DirectoryExact -Backup $pkgBackup -Target $pkm -Anchor $root
        Restore-DirectoryExact -Backup $profileBackup -Target $profile -Anchor $root
        Restore-FileExact -Backup $insBackup -Target $ins -Anchor $root
        Restore-FileExact -Backup $labDriverBackup -Target $labdriver -Anchor $root
        Restore-FileExact -Backup $hudBackup -Target (Join-Path $game 'hud.ready') -Anchor $root
        Remove-LabFile (Join-Path $lab 'palpanel-stage.txt')
        Remove-LabFile (Join-Path $lab 'palpanel-result.txt')
        Remove-LabFile (Join-Path $lab 'palpanel-done.txt')
        Remove-LabFile (Join-Path $lab 'palpanel-error.txt')
        Remove-LabFile (Join-Path $lab 'measure-done.txt')
        Remove-LabFile (Join-Path $game 'driver-name.txt')
        Remove-LabFile (Join-Path $labmod 'enabled.txt')
        $gameFull = Assert-PathChainSafe -Path $game -Anchor $root
        $driverLeftovers = @(Remove-DriverLogsForTag -GameDir $game -Tag $Tag -Anchor $root -TimeoutSeconds 3)
        Compare-Manifest -Expected $pkgBackupManifest -Actual (Get-PathManifest -Path $pkm -Anchor $root) -Label 'restored package'
        Compare-Manifest -Expected $profileBackupManifest -Actual (Get-PathManifest -Path $profile -Anchor $root) -Label 'restored profile'
        if ((Get-FileHash -LiteralPath $ins).Hash -ne $insBackupHash) { throw 'Restored inspector hash mismatch' }
        if ((Get-FileHash -LiteralPath $labdriver).Hash -ne $labDriverBackupHash) { throw 'Restored lab driver hash mismatch' }
        if ((Get-FileHash -LiteralPath (Join-Path $game 'hud.ready')).Hash -ne $hudBackupHash) { throw 'Restored hud.ready hash mismatch' }
        if ((Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-stage.txt')) -or (Test-Path -LiteralPath (Join-Path $lab 'palpanel-result.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'palpanel-done.txt')) -or (Test-Path -LiteralPath (Join-Path $lab 'palpanel-error.txt')) -or
            (Test-Path -LiteralPath (Join-Path $lab 'measure-done.txt'))) {
            throw 'Restore left test markers'
        }
        if (!(Test-Path -LiteralPath (Join-Path $game 'panel.lab')) -or !(Test-Path -LiteralPath (Join-Path $game 'world.lab')) -or
            !(Test-Path -LiteralPath (Join-Path $game 'hud.ready'))) {
            throw 'Restore left baseline markers missing'
        }
        foreach ($file in $expectedHashes.Keys) {
            if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "PalScouter source changed after restore: $file" }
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
        Note "Restore verified: package, profile, inspector, lab driver, hud.ready and markers restored; protected files unchanged$leftNote"
    } catch {
        $postProtectedError = $_
    }
}
if ($null -ne $postProtectedError) {
    if ($lock) { Exit-LabLock $lock }
    throw $postProtectedError.Exception
}
if ($restoreOk -and $backedUp -and $null -eq $failure) {
    foreach ($backup in @($pkgBackup, $profileBackup, $insBackup, $labDriverBackup, $hudBackup)) {
        try {
            $full = Assert-PathChainSafe -Path $backup -Anchor $root
            if ([IO.Directory]::Exists($full)) { Remove-TreeSafe -Path $full -Anchor $root }
            elseif ([IO.File]::Exists($full)) { Remove-Item -LiteralPath $full -Force -ErrorAction Stop }
        } catch { Write-Warning "Could not remove verified backup $backup" }
    }
}
if ($restoreOk -and $backedUp -and $null -ne $failure -and $null -eq $postProtectedError) {
    # The suite failed but the lab was safely restored; backups can be removed.
    foreach ($backup in @($pkgBackup, $profileBackup, $insBackup, $labDriverBackup, $hudBackup)) {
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
