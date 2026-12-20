[CmdletBinding()]
param(
    [string]$Tag = 'palbox1',
    [int]$TimeoutSeconds = 180,
    [string]$Lab = '',
    [switch]$MouseChord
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
$palbox = Join-Path $mods 'PalboxAnywhere\Scripts'
$profile = Join-Path $lab 'profile'
$workshop = Join-Path $lab 'workshop'
$dist = Join-Path $root 'dist\PalKeyManager'
$driver = Join-Path $root 'build\tests\lab_driver.dll'
$fixture = Join-Path $PSScriptRoot 'palbox-launch.lua'
$evidence = Join-Path $work "evidence\$Tag"
$summary = Join-Path $evidence 'summary.txt'
$realSaved = Join-Path $env:LOCALAPPDATA 'Pal\Saved'
$originGame = 'D:\Program Files\Steam\steamapps\common\Palworld'
$originWorkshop = 'D:\Program Files\Steam\steamapps\workshop\content\1623730'

$pkgBackup = Join-Path $work "palbox-package-$Tag"
$insBackup = Join-Path $work "palbox-inspector-$Tag.lua"
$profileBackup = Join-Path $work "palbox-profile-$Tag"
$labDriverBackup = Join-Path $work "palbox-labdriver-$Tag.dll"
$backupPaths = @($pkgBackup, $insBackup, $profileBackup, $labDriverBackup)
$expectedHashes = @{
    "$palbox\main.lua" = 'E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC'
    "$palbox\PalboxAnywhereConfig.lua" = 'B13C81B0682675A913EDD26688F397FF36A69C10455FBCB4ED237822ED224FD6'
    "$palbox\PalboxSelectorUI.lua" = 'E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28'
}

function Get-ProtectedState {
    return Get-IsolationProtectedState -RealSaved $realSaved -OriginGame $originGame -WorkshopDir $originWorkshop -Lab $lab
}
function Note([string]$Text) {
    Write-Output $Text
    Add-Content -LiteralPath $summary -Value $Text -Encoding utf8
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
        (Join-Path $lab 'palbox-stage.txt'), (Join-Path $lab 'palbox-result.txt'),
        (Join-Path $lab 'palbox-done.txt'), (Join-Path $lab 'palbox-error.txt'),
        (Join-Path $game 'box.lab'), (Join-Path $game 'box.ready'),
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
        $palbox, $profile, $workshop, $dist, $driver, $fixture, $evidence, (Join-Path $game 'pkm-lab-only'),
        (Join-Path $bin 'steam_appid.txt'), (Join-Path $ue 'UE4SS.dll'), (Join-Path $ue 'UE4SS.log'),
        (Join-Path $lab 'resume.txt')
    )) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    foreach ($dir in @($pkm, $profile, $workshop, $inspector, $labmod, $palbox, $dist)) {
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
        !(Test-Path -LiteralPath $labdriver)) {
        throw "Isolated lab markers ($Phase)"
    }
    $distFiles = @(Get-ChildItem -LiteralPath $dist -Recurse -File -Force | Sort-Object FullName)
    if ($distFiles.Count -ne 10) { throw 'Fork dist package count' }
    foreach ($file in $expectedHashes.Keys) {
        if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "Palbox source changed: $file" }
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
function Assert-Snapshot([string]$Path, [string]$Expected) {
    if (![IO.File]::Exists($Path)) { throw "Missing snapshot $Path" }
    $rows = @(Import-Csv -LiteralPath $Path -Delimiter "`t" | Where-Object { $_.source -eq 'PalboxAnywhere' } | Sort-Object { [int]$_.vk })
    $actual = ($rows | ForEach-Object { "$($_.vk):$($_.mask)" }) -join ','
    if ($actual -ne $Expected) { throw "Snapshot Palbox rows $actual expected $Expected" }
}

$lock = $null
$suiteOk = $false
$failure = $null
$backedUp = $false
$baseProtected = $null
$afterRestore = $null
$boxMode = 'lab'
$keys = @(75, 130, 76, 131)
$modifiers = @(0, 0, 0, 0)
$expectedCases = @(
    @{ Counts = @(1, 0, 1, 0); Notices = 2; Snapshot = '75:0,76:0'; Adapter = $false; Caption = 'F19'; Body = "PKM2`nPalboxAnywhere E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC Local_handle_open_key K F19 -`n"; NoticeWindows = @(1, 0, 1, 0); Request = $null },
    @{ Counts = @(0, 1, 1, 0); Notices = 2; Snapshot = '76:0,130:0'; Adapter = $true; Caption = '已禁用'; Body = "PKM2`nPalboxAnywhere E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC Local_handle_open_key K OFF -`n"; NoticeWindows = @(0, 1, 1, 0); Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> F19 requested' },
    @{ Counts = @(0, 0, 1, 0); Notices = 1; Snapshot = '76:0'; Adapter = $true; Caption = '更改按键'; Body = "PKM2`n"; NoticeWindows = @(0, 0, 1, 0); Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> OFF requested' },
    @{ Counts = @(1, 0, 1, 0); Notices = 2; Snapshot = '75:0,76:0'; Adapter = $false; Caption = $null; Body = "PKM2`n"; NoticeWindows = @(1, 0, 1, 0); Request = $null }
)
if ($MouseChord) {
    $boxMode = 'mouse'
    $keys = @(75, 5, 76, 5)
    $modifiers = @(0, 7, 0, 0)
    $expectedCases[0].Caption = 'Ctrl+Alt+Shift+Mouse 4'
    $expectedCases[0].Body = $expectedCases[0].Body.Replace(' F19 ', ' CONTROL+ALT+SHIFT+XBUTTON_ONE ')
    $expectedCases[1].Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> CONTROL+ALT+SHIFT+XBUTTON_ONE requested'
    $expectedCases[1].Snapshot = '5:458752,76:0'
    # Bare Mouse 4 has the same candidate, but must not fire the callback.
    $expectedCases[1].Counts = @(0, 1, 1, 1)
}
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
    $backedUp = $true
    $pkgBackupManifest = Get-PathManifest -Path $pkgBackup -Anchor $root
    $profileBackupManifest = Get-PathManifest -Path $profileBackup -Anchor $root
    $insBackupHash = (Get-FileHash -LiteralPath $insBackup).Hash
    $labDriverBackupHash = (Get-FileHash -LiteralPath $labDriverBackup).Hash
    # Force the documented Chinese UI labels in the isolated package only.
    # This file is created after the backup and removed again by the restore.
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

        Clear-LabMarkers
        if ((Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or (Test-Path -LiteralPath (Join-Path $game 'box.ready')) -or
            (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
            (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) {
            throw "Cleanup markers failed before stage $stage"
        }
        Install-Package $distFiles
        $labDriverTarget = Assert-PathChainSafe -Path $labdriver -Anchor $root
        Copy-Item -LiteralPath $driver -Destination $labDriverTarget -Force
        if ((Get-FileHash -LiteralPath $labDriverTarget).Hash -ne (Get-FileHash -LiteralPath $driver).Hash) { throw 'Lab driver copy mismatch' }
        Write-LabText (Join-Path $labmod 'enabled.txt') ''
        Copy-Item -LiteralPath $fixture -Destination $ins -Force
        if ((Get-FileHash -LiteralPath $ins).Hash -ne (Get-FileHash -LiteralPath $fixture).Hash) { throw 'Fixture copy mismatch' }
        Write-LabText (Join-Path $lab 'palbox-stage.txt') "$stage"
        Write-LabText (Join-Path $game 'box.lab') $boxMode
        $driverName = "driver-$Tag-stage$stage.txt"
        if ($driverName -notmatch '^driver-[a-z0-9]+-stage[0-3]\.txt$') { throw 'Driver name shape' }
        Write-LabText (Join-Path $game 'driver-name.txt') $driverName

        # Re-check both environment and deployed state immediately before launch.
        Assert-LabLockHeld -Lock $lock
        Assert-SteamAndSessionIdle -Phase "stage $stage launch"
        if ((Get-Content -LiteralPath (Join-Path $game 'box.lab') -Raw).Trim() -cne $boxMode -or
            (Get-Content -LiteralPath (Join-Path $lab 'palbox-stage.txt') -Raw).Trim() -ne "$stage" -or
            (Get-Content -LiteralPath (Join-Path $game 'driver-name.txt') -Raw).Trim() -ne $driverName -or
            !(Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) { throw "Deployed markers invalid before stage $stage" }
        if ((Get-PackageHashLines -Base $pkm -Anchor $root) -join "`n" -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) {
            throw "Loaded package mismatch before stage $stage"
        }
        if ((Get-FileHash -LiteralPath (Join-Path $labmod 'dlls\main.dll')).Hash -ne (Get-FileHash -LiteralPath $driver).Hash) {
            throw 'Lab driver mismatch before launch'
        }
        if ((Get-Content -LiteralPath (Join-Path $game 'pkm-lab-only') -Raw).Trim() -ne 'isolated' -or
            (Get-Content -LiteralPath (Join-Path $bin 'steam_appid.txt') -Raw).Trim() -ne '1623730' -or
            (Get-FileHash -LiteralPath (Join-Path $ue 'UE4SS.dll')).Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA' -or
            (Get-FileHash -LiteralPath $exe).Hash -ne '034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2' -or
            (Test-Path -LiteralPath (Join-Path $bin 'dsound.dll'))) { throw "Isolated lab guard (stage $stage launch)" }
        foreach ($file in $expectedHashes.Keys) {
            if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "Palbox source changed before stage $stage" }
        }
        $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $driverName) -Anchor $root
        if (Test-Path -LiteralPath $driverTarget) { throw "Driver log target exists: $driverName" }
        if (Test-Path -LiteralPath (Join-Path $game 'box.ready')) { throw 'Stale box.ready marker' }
        foreach ($p in @($pkm, $profile, $workshop, $inspector, $labmod, $palbox, $dist)) { Assert-TreeHasNoReparse $p }

        $before = Get-ProtectedState
        $argsGame = @("-UserDir=$profile", '-NoSteam', '-unattended', '-NoSplash', '-NoSound', '-windowed', '-ResX=1440', '-ResY=900', '-NoLoadingScreen', "-abslog=$stageDirFull\game.log")
        $dumpBaseline = Get-DumpManifest -DumpDir $ue
        $proc = Start-Process -FilePath $exe -WorkingDirectory $bin -ArgumentList $argsGame -WindowStyle Hidden -PassThru
        $activeProcess = $proc
        Note "Start stage $stage pid=$($proc.Id)"
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        while ((Get-Date) -lt $deadline -and !$proc.HasExited) {
            if ((Test-Path -LiteralPath (Join-Path $lab 'palbox-done.txt')) -or (Test-Path -LiteralPath (Join-Path $lab 'palbox-error.txt'))) {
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
            @((Join-Path $lab 'palbox-result.txt'), 'palbox-result.txt'),
            @((Join-Path $lab 'palbox-done.txt'), 'palbox-done.txt'),
            @((Join-Path $lab 'palbox-error.txt'), 'palbox-error.txt'),
            @((Join-Path $mods 'PalboxAnywhere\PalboxAnywhere.log'), 'PalboxAnywhere.log')
        )) { Copy-Evidence $pair[0] (Join-Path $stageDirFull $pair[1]) }
        Write-ExitEvidence -RunDir $stageDirFull -Anchor $root -ExitCode $exitCode -DumpDir $ue `
            -DumpBaseline $dumpBaseline -ForbiddenMarkers @((Join-Path $lab 'palbox-error.txt'))
        $loaded = @(Get-PackageHashLines -Base $pkm -Anchor $root)
        Write-PackageManifest -Directory $stageDirFull -Anchor $root -Lines $loaded -Expected $distBaseline
        $after = Get-ProtectedState
        $delta = @(Compare-Object -ReferenceObject $before -DifferenceObject $after -CaseSensitive)
        if ($delta.Count -gt 0) {
            $delta | ForEach-Object { $_.InputObject } | Set-Content -LiteralPath (Join-Path $stageDirFull 'protected-delta.txt') -Encoding utf8
            throw "Protected state changed in stage $stage"
        }
        if ($exitCode -ne 0) { throw "Stage $stage exit code $exitCode" }
        if (Test-Path -LiteralPath (Join-Path $stageDirFull 'palbox-error.txt')) {
            throw "Stage $stage fixture error: $(Get-Content -LiteralPath (Join-Path $stageDirFull 'palbox-error.txt') -Raw)"
        }
        if (!(Test-Path -LiteralPath (Join-Path $stageDirFull 'palbox-done.txt')) -or (Get-Content -LiteralPath (Join-Path $stageDirFull 'palbox-done.txt') -Raw).Trim() -ne "$stage") {
            throw "Stage $stage missing completion marker"
        }
        $result = @{}
        foreach ($line in (Get-Content -LiteralPath (Join-Path $stageDirFull 'palbox-result.txt'))) {
            if ($line -match '^([a-z_]+)=(.*)$') { $result[$Matches[1]] = $Matches[2] }
        }
        if ($result.stage -ne "$stage" -or [int]$result.notices -ne $case.Notices -or [int]$result.expected_notices -ne $case.Notices) {
            throw "Stage $stage notification result mismatch"
        }
        $driverRead = Read-IsolationDriver -Path (Join-Path $stageDirFull 'driver.txt') -Keys $keys -Modifiers $modifiers -ExpectedCounts $case.Counts -Label "Palbox stage $stage"
        Assert-Snapshot (Join-Path $stageDirFull 'snapshot.tsv') $case.Snapshot
        $checksum = Assert-OverridesExact -Path (Join-Path $stageDirFull 'overrides.pkm') -ExpectedBody $case.Body -Label "Palbox stage $stage"
        if ((Get-FileHash -LiteralPath (Join-Path $pkm 'overrides.pkm')).Hash -ne (Get-FileHash -LiteralPath (Join-Path $stageDirFull 'overrides.pkm')).Hash) {
            throw "Stage $stage saved override evidence differs from live file"
        }
        Assert-SessionStartupConfig -SessionPath (Join-Path $stageDirFull 'session.log') -Expected $priorChecksum -Stage $stage
        $priorChecksum = $checksum

        $ueText = [IO.File]::ReadAllText((Join-Path $stageDirFull 'UE4SS.log'))
        $sessText = [IO.File]::ReadAllText((Join-Path $stageDirFull 'session.log'))
        $snapshotPath = Join-Path $stageDirFull 'snapshot.tsv'
        Assert-SnapshotPublication -Session $sessText -Path $snapshotPath -Rows ([IO.File]::ReadAllLines($snapshotPath).Count - 1)
        if ($ueText -match '\[Lab2\] error' -or $ueText.Contains('unmatched registration, inherited')) { throw "Stage $stage fixture or matcher error" }
        if (!$sessText.Contains('direct PalboxAnywhere E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC Local_handle_open_key=K Local_handle_selector_key=L')) { throw "Stage $stage direct plan" }
        if ($sessText.Contains('adapter PalboxAnywhere') -ne $case.Adapter) { throw "Stage $stage adapter state" }
        $completePattern = "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] palbox stage $stage complete notices=$($case.Notices)\r?$"
        if ($stage -lt 3) {
            Assert-UiSaveLogs -SnapshotPath (Join-Path $stageDirFull 'snapshot.tsv') -UeText $ueText -Prefix 'palbox' -Stage $stage -Caption $case.Caption -CompletePattern $completePattern
        } else {
            Assert-UiNoSaveLogs -UeText $ueText -Prefix 'palbox' -Stage $stage -CompletePattern $completePattern
        }
        $noticeMatches = @([regex]::Matches($ueText, '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[Lab2\] local notice (\d+)\r?$'))
        if ($noticeMatches.Count -ne $case.Notices) { throw "Stage $stage UE4SS notice count $($noticeMatches.Count) expected $($case.Notices)" }
        $windowCounts = @(0, 0, 0, 0)
        for ($i = 0; $i -lt $noticeMatches.Count; $i++) {
            $seq = [int]$noticeMatches[$i].Groups[2].Value
            if ($seq -ne ($i + 1)) { throw "Stage $stage notice sequence mismatch at $seq" }
            $stamp = Parse-IsolationTime $noticeMatches[$i].Groups[1].Value
            $window = Get-KeyWindowIndex -Time $stamp -PressStamps $driverRead.PressStamps -LastWindowMs 3000
            $windowCounts[$window] += 1
        }
        for ($k = 0; $k -lt 4; $k++) {
            if ($windowCounts[$k] -ne $case.NoticeWindows[$k]) {
                throw "Stage $stage notice window counts $($windowCounts -join ',') expected $($case.NoticeWindows -join ',')"
            }
        }
        if ($null -ne $case.Request) {
            if (!$ueText.Contains($case.Request)) { throw "Stage $stage expected request missing" }
        } elseif ($ueText -match '\[PalKeyManager\] PalboxAnywhere/Local_handle_open_key .* requested') {
            throw "Stage $stage unexpected request"
        }
        foreach ($file in $expectedHashes.Keys) {
            if ((Get-FileHash -LiteralPath $file).Hash -ne $expectedHashes[$file]) { throw "Palbox source changed after stage $stage" }
        }
        if (($loaded -join "`n") -ne ((Get-PackageHashLines -Base $dist -Anchor $root) -join "`n")) { throw "Stage $stage loaded package differs" }
        $dismissed = if ($result.ContainsKey('dismissed_login_dialogs')) { [int]$result.dismissed_login_dialogs } else { 0 }
        Note "Stage $stage OK notices=$($case.Notices) driver=$((@($driverRead.Counts)) -join ',') snapshot=$($case.Snapshot) dismissed_login_dialogs=$dismissed"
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
        foreach ($path in @($pkm, $profile, $ins, $labdriver, $pkgBackup, $profileBackup, $insBackup, $labDriverBackup, (Join-Path $game 'box.lab'), (Join-Path $game 'box.ready'), (Join-Path $game 'driver-name.txt'), (Join-Path $labmod 'enabled.txt'))) {
            Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
        }
        if (!(Test-Path -LiteralPath $pkgBackup) -or !(Test-Path -LiteralPath $profileBackup) -or
            !(Test-Path -LiteralPath $insBackup) -or !(Test-Path -LiteralPath $labDriverBackup)) { throw 'Backup incomplete; lab not restored' }
        # Re-verify conditions immediately before any restore write.
        Assert-LabLockHeld -Lock $lock
        Assert-NoGameProcesses -Phase 'restore write'
        Restore-DirectoryExact -Backup $pkgBackup -Target $pkm -Anchor $root
        Restore-DirectoryExact -Backup $profileBackup -Target $profile -Anchor $root
        Restore-FileExact -Backup $insBackup -Target $ins -Anchor $root
        Restore-FileExact -Backup $labDriverBackup -Target $labdriver -Anchor $root
        Remove-LabFile (Join-Path $lab 'palbox-stage.txt')
        Remove-LabFile (Join-Path $lab 'palbox-result.txt')
        Remove-LabFile (Join-Path $lab 'palbox-done.txt')
        Remove-LabFile (Join-Path $lab 'palbox-error.txt')
        Remove-LabFile (Join-Path $game 'box.lab')
        Remove-LabFile (Join-Path $game 'box.ready')
        Remove-LabFile (Join-Path $game 'driver-name.txt')
        Remove-LabFile (Join-Path $labmod 'enabled.txt')
        $gameFull = Assert-PathChainSafe -Path $game -Anchor $root
        $driverLeftovers = @(Remove-DriverLogsForTag -GameDir $game -Tag $Tag -Anchor $root -TimeoutSeconds 3)
        Compare-Manifest -Expected $pkgBackupManifest -Actual (Get-PathManifest -Path $pkm -Anchor $root) -Label 'restored package'
        Compare-Manifest -Expected $profileBackupManifest -Actual (Get-PathManifest -Path $profile -Anchor $root) -Label 'restored profile'
        if ((Get-FileHash -LiteralPath $ins).Hash -ne $insBackupHash) { throw 'Restored inspector hash mismatch' }
        if ((Get-FileHash -LiteralPath $labdriver).Hash -ne $labDriverBackupHash) { throw 'Restored lab driver hash mismatch' }
        if ((Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or (Test-Path -LiteralPath (Join-Path $game 'box.ready')) -or
            (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) {
            throw 'Restore left test markers'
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
                $delta | Select-Object -First 8 | ForEach-Object { $_.InputObject } | Set-Content -LiteralPath (Join-Path $evidence 'post-restore-delta.txt') -Encoding utf8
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
        Note "Restore verified: package, profile, inspector, lab driver and markers restored; protected files unchanged$leftNote"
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
