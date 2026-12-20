[CmdletBinding()]
param(
    [string]$Tag = 'nopkma1',
    [int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
. (Join-Path $PSScriptRoot 'AutoPick.Common.ps1')
$root = Get-IsolationRepoRoot -TestsDirectory $PSScriptRoot
if ($Tag -cnotmatch '^[a-z][a-z0-9]{2,23}$') { throw 'Tag must be lowercase alphanumeric (3-24 chars)' }
$tag2 = "${Tag}b"
if ($tag2.Length -gt 24) { throw 'Second driver tag too long' }
$lab = Resolve-VerifiedLab -Root $root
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
$distBaseline = $null
$overrideBody = "PKM2`nAutoPick2 $autoBindingHash ToggleAutoPick ALT+L F20 -`n"
$overrideExpected = Get-ExpectedOverridesFile $overrideBody
$pkmBackup = Join-Path $work "nopkm-package-$Tag"
$profileBackup = Join-Path $work "nopkm-profile-$Tag"
$insBackup = Join-Path $work "nopkm-inspector-$Tag.lua"
$labDriverBackup = Join-Path $work "nopkm-labdriver-$Tag.dll"
$backupPaths = @($pkmBackup, $profileBackup, $insBackup, $labDriverBackup)
$lock = $null
$baseProtected = $null
$afterRestore = $null
$backedUp = $false
$modsTxtBaselineHash = $null
$thirdPartyBaseline = $null

function Note([string]$Text) {
    Write-Output $Text
    $target = Assert-PathChainSafe -Path $summary -Anchor $root
    Add-Content -LiteralPath $target -Value $Text -Encoding utf8
}
function Remove-TestFile([string]$Path) {
    $full = Assert-PathChainSafe -Path $Path -Anchor $root
    if ([IO.Directory]::Exists($full)) { throw "Unexpected directory: $full" }
    if ([IO.File]::Exists($full)) {
        Assert-NotReparse $full
        Remove-Item -LiteralPath $full -Force -ErrorAction Stop
    }
}
function Write-TestText([string]$Path, [string]$Value, [switch]$NoNewline) {
    $full = Assert-PathChainSafe -Path $Path -Anchor $root
    if ([IO.Directory]::Exists($full)) { throw "Unexpected directory: $full" }
    if ([IO.File]::Exists($full)) { Assert-NotReparse $full }
    if ($NoNewline) { Set-Content -LiteralPath $full -Value $Value -NoNewline -Encoding ascii }
    else { Set-Content -LiteralPath $full -Value $Value -Encoding ascii }
}
function Get-ProtectedState {
    return Get-IsolationProtectedState -RealSaved $realSaved -OriginGame $originGame -WorkshopDir $originWorkshop -Lab $lab
}
function Get-ThirdPartyState {
    $items = New-Object 'System.Collections.Generic.List[string]'
    foreach ($line in (Get-PathManifest -Path $autopick -Anchor $root)) { $items.Add("AutoPick2/$line") }
    $modsFull = Assert-PathChainSafe -Path $modsTxt -Anchor $root
    Assert-NotReparse $modsFull
    $items.Add("mods.txt $((Get-FileHash -LiteralPath $modsFull -Algorithm SHA256).Hash)")
    return @($items | Sort-Object)
}
function Assert-RootAndGuard([string]$Phase,[switch]$Preflight) {
    Assert-LabLockHeld -Lock $lock
    Assert-SteamAndSessionIdle -Phase $Phase
    Assert-NoGameProcesses -Phase $Phase
    foreach ($path in @($root, $work, $lab, $game, $bin, $exe, $ue, $mods, $pkm, $inspector, $ins, $labmod, $labdriver,
        $autopick, $modsTxt, $profile, $workshop, $dist, $driver, $fixture, $evidence,
        (Join-Path $game 'pkm-lab-only'), (Join-Path $bin 'steam_appid.txt'), (Join-Path $ue 'UE4SS.dll'),
        (Join-Path $ue 'UE4SS.log'), (Join-Path $game 'panel.lab'), (Join-Path $game 'world.lab'),
        (Join-Path $game 'hud.ready'))) {
        Assert-PathChainSafe -Path $path -Anchor $root | Out-Null
    }
    if ((Get-Content -LiteralPath (Join-Path $game 'pkm-lab-only') -Raw).Trim() -ne 'isolated' -or
        (Get-Content -LiteralPath (Join-Path $bin 'steam_appid.txt') -Raw).Trim() -ne '1623730' -or
        (Get-FileHash -LiteralPath (Join-Path $ue 'UE4SS.dll')).Hash -ne '3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA' -or
        (Get-FileHash -LiteralPath $exe).Hash -ne '034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2' -or
        (Test-Path -LiteralPath (Join-Path $bin 'dsound.dll'))) {
        throw "Isolated lab guard ($Phase)"
    }
    foreach ($dir in @($pkm, $profile, $workshop, $inspector, $labmod, $dist)) {
        Assert-TreeHasNoReparse $dir
    }
    if (!$modsTxtBaselineHash) { throw "Lab mods.txt baseline hash missing ($Phase)" }
    [void](Assert-AutoPickIsolationSample -Base $autopick -ModsTxt $modsTxt -Anchor $root -Expected $autoExpected -Label $Phase)
    if ((Get-FileHash -LiteralPath $modsTxt -Algorithm SHA256).Hash -ne $modsTxtBaselineHash) {
        throw "Lab mods.txt changed during run ($Phase)"
    }
    $settingsPath = Assert-PathChainSafe -Path (Join-Path $game 'Mods\PalModSettings.ini') -Anchor $root
    if (![IO.File]::Exists($settingsPath)) { throw "Missing PalModSettings.ini ($Phase)" }
    $settings = [IO.File]::ReadAllText($settingsPath)
    $workshopLine = ($lab + '\workshop')
    if ($settings -notmatch ('(?m)^\s*WorkshopRootDir\s*=\s*' + [regex]::Escape($workshopLine) + '\s*\r?$')) {
        throw "Actual WorkshopRootDir mismatch ($Phase)"
    }
    if ($null -eq $thirdPartyBaseline) { throw "Third-party baseline missing ($Phase)" }
    if ((Get-ThirdPartyState) -join "`n" -ne ($thirdPartyBaseline -join "`n")) {
        throw "Third-party state changed before launch ($Phase)"
    }
    if (!$Preflight) {
        if ((Get-FileHash -LiteralPath $ins).Hash -ne (Get-FileHash -LiteralPath $fixture).Hash -or
            (Get-FileHash -LiteralPath $labdriver).Hash -ne (Get-FileHash -LiteralPath $driver).Hash -or
            !(Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt') -PathType Leaf) -or
            [IO.File]::ReadAllText((Join-Path $game 'autopick.lab')).Trim() -cne 'lab' -or
            [IO.File]::ReadAllText((Join-Path $lab 'autopick-stage.txt')).Trim() -cne '3') {
            throw "Control fixture or driver changed ($Phase)"
        }
    }
    Get-ControlPackage -Dist $dist -Installed $pkm -Anchor $root -Baseline $distBaseline `
        -Preflight:$Preflight -Disabled:($Phase -ceq 'without-pkm')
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
function Invoke-LabRun([string]$RunLabel, [string]$DriverName) {
    $loaded = @(Assert-RootAndGuard -Phase $RunLabel)
    Remove-TestFile (Join-Path $game 'autopick.ready')
    foreach ($marker in @('autopick-result.txt', 'autopick-done.txt', 'autopick-error.txt')) {
        Remove-TestFile (Join-Path $lab $marker)
    }
    $driverTarget = Assert-PathChainSafe -Path (Join-Path $game $DriverName) -Anchor $root
    if (Test-Path -LiteralPath $driverTarget) { throw "Driver log exists: $DriverName" }
    Write-TestText (Join-Path $game 'driver-name.txt') $DriverName
    $argsGame = @("-UserDir=$profile", '-NoSteam', '-unattended', '-NoSplash', '-NoSound', '-windowed', '-ResX=1440', '-ResY=900', '-NoLoadingScreen')
    if (($argsGame -contains "-UserDir=$profile") -ne $true -or ($argsGame -contains '-NoSteam') -ne $true) {
        throw "Run arguments missing isolated UserDir or -NoSteam ($RunLabel)"
    }
    $runDir = Join-Path $evidence $RunLabel
    $runDirFull = Assert-PathChainSafe -Path $runDir -Anchor $root
    if (![IO.Directory]::Exists($runDirFull)) { [void][IO.Directory]::CreateDirectory($runDirFull) }
    Assert-TreeHasNoReparse $runDirFull
    Write-PackageManifest -Directory $runDirFull -Anchor $root -Lines $loaded -Expected $distBaseline
    $dumpBaseline = Get-DumpManifest -DumpDir $ue
    $proc = Start-Process -FilePath $exe -WorkingDirectory $bin -ArgumentList $argsGame -WindowStyle Hidden -PassThru
    Note "Start $RunLabel pid=$($proc.Id)" | Out-Null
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
    if (!$proc.HasExited) { throw "$RunLabel process did not exit" }
    $exitCode = $proc.ExitCode
    $snapshotEvidenceName = if ($RunLabel -eq 'without-pkm') { 'snapshot-retained-unchanged.tsv' } else { 'snapshot.tsv' }
    foreach ($pair in @(
        @((Join-Path $ue 'UE4SS.log'), 'UE4SS.log'),
        @((Join-Path $pkm 'session.log'), 'session.log'),
        @((Join-Path $pkm 'snapshot.tsv'), $snapshotEvidenceName),
        @((Join-Path $pkm 'overrides.pkm'), 'overrides.pkm'),
        @((Join-Path $game $DriverName), 'driver.txt'),
        @((Join-Path $lab 'autopick-result.txt'), 'autopick-result.txt'),
        @((Join-Path $lab 'autopick-done.txt'), 'autopick-done.txt'),
        @((Join-Path $lab 'autopick-error.txt'), 'autopick-error.txt')
    )) {
        if ([IO.File]::Exists($pair[0])) {
            $dest = Assert-PathChainSafe -Path (Join-Path $runDirFull $pair[1]) -Anchor $root
            Copy-Item -LiteralPath $pair[0] -Destination $dest -Force
        }
    }
    Write-ExitEvidence -RunDir $runDirFull -Anchor $root -ExitCode $exitCode -DumpDir $ue `
        -DumpBaseline $dumpBaseline -ForbiddenMarkers @((Join-Path $lab 'autopick-error.txt'))
    [void](Get-ControlPackage -Dist $dist -Installed $pkm -Anchor $root -Baseline $distBaseline -Disabled:($RunLabel -ceq 'without-pkm'))
    Write-ControlSnapshotState -RunDir $runDirFull -Anchor $root -Source (Join-Path $pkm 'snapshot.tsv')
    Assert-ControlRun -Directory $runDirFull
    Note "Exit validation $RunLabel PASSED (exit_code=0, event_loop_end=1, new_or_changed_dumps=0)" | Out-Null
    return $runDirFull
}
try {
    if (Test-Path -LiteralPath $evidence) { throw 'Evidence already exists' }
    if ((Test-Path -LiteralPath $pkmBackup) -or (Test-Path -LiteralPath $profileBackup) -or
        (Test-Path -LiteralPath $insBackup) -or (Test-Path -LiteralPath $labDriverBackup)) { throw 'Backup path exists' }
    $lock = Enter-LabLock -Work $work -Root $root -Tag $Tag
    $baseProtected = Get-ProtectedState
    foreach ($path in @((Join-Path $game 'autopick.ready'), (Join-Path $lab 'autopick-stage.txt'),
        (Join-Path $lab 'autopick-result.txt'), (Join-Path $lab 'autopick-error.txt'), (Join-Path $lab 'autopick-done.txt'))) {
        if (Test-Path -LiteralPath $path) { throw "Pre-existing control marker: $path" }
    }
    if ((Test-Path -LiteralPath (Join-Path $pkm 'overrides.pkm')) -or
        (Test-Path -LiteralPath (Join-Path $pkm 'language.txt')) -or
        (Test-Path -LiteralPath (Join-Path $game 'autopick.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'box.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'ring.lab')) -or
        (Test-Path -LiteralPath (Join-Path $game 'driver-name.txt')) -or
        (Test-Path -LiteralPath (Join-Path $labmod 'enabled.txt'))) { throw 'Lab personal/baseline state not empty' }
    [void](Assert-AutoPickIsolationSample -Base $autopick -ModsTxt $modsTxt -Anchor $root -Expected $autoExpected -Label 'preflight')
    $modsTxtBaselineHash = (Get-FileHash -LiteralPath $modsTxt -Algorithm SHA256).Hash
    $thirdPartyBaseline = Get-ThirdPartyState
    $distBaseline = @(Assert-RootAndGuard -Phase 'preflight' -Preflight)
    [void][IO.Directory]::CreateDirectory($evidence)
    Assert-TreeHasNoReparse $evidence
    Write-PackageManifest -Directory $evidence -Anchor $root -Lines $distBaseline
    Note 'Fork package SHA-256 baseline:'
    foreach ($line in $distBaseline) { Note "  $line" }
    Copy-TreeSafe -From $pkm -To $pkmBackup -Anchor $root
    Copy-TreeSafe -From $profile -To $profileBackup -Anchor $root
    Copy-Item -LiteralPath $ins -Destination $insBackup -Force
    Copy-Item -LiteralPath $labdriver -Destination $labDriverBackup -Force
    if ((Get-FileHash -LiteralPath $insBackup).Hash -ne (Get-FileHash -LiteralPath $ins).Hash -or
        (Get-FileHash -LiteralPath $labDriverBackup).Hash -ne (Get-FileHash -LiteralPath $labdriver).Hash) {
        throw 'Backup hash mismatch'
    }
    $insBackupHash = (Get-FileHash -LiteralPath $insBackup).Hash
    $labDriverBackupHash = (Get-FileHash -LiteralPath $labDriverBackup).Hash
    $pkmBackupManifest = Get-PathManifest -Path $pkmBackup -Anchor $root
    $profileBackupManifest = Get-PathManifest -Path $profileBackup -Anchor $root
    $backedUp = $true

    # Prepare isolated lab: only PKM own files and project test fixtures are
    # written. The pre-existing enabled AutoPick2 sample and mods.txt stay read-only.
    Assert-NoGameProcesses -Phase 'control deployment'
    Remove-TreeSafe -Path $pkm -Anchor $root
    Copy-TreeSafe -From $dist -To $pkm -Anchor $root
    $overrideTarget = Assert-PathChainSafe -Path (Join-Path $pkm 'overrides.pkm') -Anchor $root
    if ([IO.Directory]::Exists($overrideTarget)) { throw 'Override target is a directory' }
    if ([IO.File]::Exists($overrideTarget)) { Assert-NotReparse $overrideTarget }
    [IO.File]::WriteAllText($overrideTarget, $overrideExpected, (New-Object System.Text.UTF8Encoding($false)))
    [void](Assert-OverridesExact -Path $overrideTarget -ExpectedBody $overrideBody -Label 'without-pkm setup')
    Copy-Item -LiteralPath $driver -Destination $labdriver -Force
    Write-TestText (Join-Path $labmod 'enabled.txt') ''
    Copy-Item -LiteralPath $fixture -Destination $ins -Force
    Write-TestText (Join-Path $lab 'autopick-stage.txt') '3'
    Write-TestText (Join-Path $game 'autopick.lab') 'lab'

    $modsHash = $modsTxtBaselineHash
    $autoMainHash = (Get-FileHash -LiteralPath (Join-Path $autopick 'Scripts\main.lua')).Hash
    $autoConfigNow = (Get-FileHash -LiteralPath (Join-Path $autopick 'Scripts\config.lua')).Hash
    $overrideHash = (Get-FileHash -LiteralPath (Join-Path $pkm 'overrides.pkm')).Hash
    Note "Without-PKM lab setup: preexisting AutoPick2 read-only autoMain=$autoMainHash autoConfig=$autoConfigNow modsTxt=$modsHash override=$overrideHash"
    Note 'AutoPick2 sample and mods.txt were already present and uniquely enabled; no copy, enable, backup or restore performed'
    foreach ($line in (Get-IsolationProvenance -Root $root -InvokePath $PSCommandPath -CommonPath (Join-Path $PSScriptRoot 'Isolation.Common.ps1') -FixturePath $fixture -DriverPath $driver)) { Note $line }

    [void](Invoke-LabRun 'with-pkm' "driver-$Tag-stage0.txt")
    $pkmFilesBefore = @{}
    foreach ($n in @('overrides.pkm', 'session.log', 'snapshot.tsv')) {
        $p = Join-Path $pkm $n
        $pkmFilesBefore[$n] = @{ Hash = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash; Mtime = [IO.File]::GetLastWriteTimeUtc($p).Ticks }
    }
    Note 'Run with PKM functional result: F20 active, request logged, new snapshot 131:0, CDO 5000/160/160/5000; exit validation recorded separately'

    # Only the PKM directory is changed before the next launch.
    Assert-LabLockHeld -Lock $lock
    Assert-SteamAndSessionIdle -Phase 'before disabling PKM'
    Assert-NoGameProcesses -Phase 'before disabling PKM'
    [void](Assert-RootAndGuard -Phase 'before disabling PKM')
    Rename-Item -LiteralPath (Join-Path $pkm 'enabled.txt') -NewName 'enabled.txt.disabled'
    if ((Get-FileHash -LiteralPath $modsTxt -Algorithm SHA256).Hash -ne $modsHash -or
        (Get-FileHash -LiteralPath (Join-Path $autopick 'Scripts\main.lua')).Hash -ne $autoMainHash -or
        (Get-FileHash -LiteralPath (Join-Path $autopick 'Scripts\config.lua')).Hash -ne $autoConfigNow) { throw 'Lab setup changed before no-PKM run' }
    if (!(Test-Path -LiteralPath (Join-Path $pkm 'overrides.pkm'))) { throw 'Override disappeared' }
    if ((Get-ThirdPartyState) -join "`n" -ne ($thirdPartyBaseline -join "`n")) { throw 'Third-party state changed before no-PKM run' }

    $run2 = Invoke-LabRun 'without-pkm' "driver-$tag2-stage0.txt"
    foreach ($n in @('overrides.pkm', 'session.log', 'snapshot.tsv')) {
        $p = Join-Path $pkm $n
        if (!(Test-Path -LiteralPath $p) -or
            (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $pkmFilesBefore[$n].Hash -or
            [IO.File]::GetLastWriteTimeUtc($p).Ticks -ne $pkmFilesBefore[$n].Mtime) { throw "without-pkm PKM file changed: $n" }
    }
    $retainedSnap = Join-Path $run2 'snapshot-retained-unchanged.tsv'
    if (!(Test-Path -LiteralPath $retainedSnap) -or
        (Get-FileHash -LiteralPath $retainedSnap -Algorithm SHA256).Hash -ne $pkmFilesBefore['snapshot.tsv'].Hash) {
        throw 'without-pkm retained snapshot copy mismatch'
    }
    if ((Get-ThirdPartyState) -join "`n" -ne ($thirdPartyBaseline -join "`n")) { throw 'Third-party state changed during no-PKM run' }
    Note 'Run without PKM functional result: original ALT+L active, F20 ignored, retained old PKM snapshot unchanged (not generated by this run), PKM file bytes/mtime unchanged; exit validation recorded separately'
    Note "Summary: withPKM counts=0,1,0,1 new snapshot=131:0 cdo=5000,160,160,5000; withoutPKM counts=1,0,1,0 retained-snapshot-unchanged cdo=160,160,5000,5000; exit validation with-pkm/without-pkm separately recorded"
    Note "Protected files before=$($baseProtected.Count)"
} catch {
    $failure = $_
    if ($lock -and (Test-Path -LiteralPath $evidence)) { try { Note "FAILED: $($failure.Exception.Message)" } catch { } }
    throw
} finally {
    $restoreOk = $false
    if ($backedUp) {
        try {
            Assert-LabLockHeld -Lock $lock
            Assert-NoGameProcesses -Phase 'restore write'
            Restore-DirectoryExact -Backup $pkmBackup -Target $pkm -Anchor $root
            Restore-DirectoryExact -Backup $profileBackup -Target $profile -Anchor $root
            Restore-FileExact -Backup $insBackup -Target $ins -Anchor $root
            Restore-FileExact -Backup $labDriverBackup -Target $labdriver -Anchor $root
            foreach ($p in @(
                (Join-Path $lab 'autopick-stage.txt'), (Join-Path $lab 'autopick-result.txt'),
                (Join-Path $lab 'autopick-done.txt'), (Join-Path $lab 'autopick-error.txt'),
                (Join-Path $game 'autopick.lab'), (Join-Path $game 'autopick.ready'),
                (Join-Path $game 'driver-name.txt'), (Join-Path $labmod 'enabled.txt'))) { Remove-TestFile $p }
            [void][IO.Directory]::CreateDirectory($evidence)
            $left = @(Remove-DriverLogsForTag -GameDir $game -Tag $Tag -Anchor $root -TimeoutSeconds 3)
            $left += @(Remove-DriverLogsForTag -GameDir $game -Tag $tag2 -Anchor $root -TimeoutSeconds 3)
            Compare-Manifest -Expected $pkmBackupManifest -Actual (Get-PathManifest -Path $pkm -Anchor $root) -Label 'restored package'
            Compare-Manifest -Expected $profileBackupManifest -Actual (Get-PathManifest -Path $profile -Anchor $root) -Label 'restored profile'
            if ((Get-FileHash -LiteralPath $ins).Hash -ne $insBackupHash -or
                (Get-FileHash -LiteralPath $labdriver).Hash -ne $labDriverBackupHash) { throw 'Restored file hash mismatch' }
            if ((Get-ThirdPartyState) -join "`n" -ne ($thirdPartyBaseline -join "`n")) { throw 'Third-party state changed during restore' }
            $afterRestore = Get-ProtectedState
            $delta = @(Compare-Object -ReferenceObject $baseProtected -DifferenceObject $afterRestore -CaseSensitive)
            if ($delta.Count -gt 0) { throw 'Protected state changed' }
            $restoreOk = $true
            if (-not (Test-Path -LiteralPath (Join-Path $evidence 'summary.txt'))) {
                [void][IO.Directory]::CreateDirectory($evidence)
                Add-Content -LiteralPath (Join-Path $evidence 'summary.txt') -Value 'Without-PKM run completed before restore' -Encoding utf8
            }
            Add-Content -LiteralPath (Join-Path $evidence 'summary.txt') -Value "Restore verified: package, profile, inspector, lab driver restored; pre-existing AutoPick2 and mods.txt left untouched; protected files before=$($baseProtected.Count) after=$($afterRestore.Count) changes=0; driver_logs_left=$($left -join ',')" -Encoding utf8
            Set-Content -LiteralPath (Join-Path $evidence 'post-restore.txt') -Value "restore=verified`nprotected_before=$($baseProtected.Count)`nprotected_after=$($afterRestore.Count)`ndriver_logs_left=$($left -join ',')`n" -Encoding ascii
        } catch {
            $restoreError = $_
            try { Add-Content -LiteralPath (Join-Path $evidence 'summary.txt') -Value "RESTORE FAILED: $($restoreError.Exception.Message)" -Encoding utf8 } catch { }
            if ($lock) { Exit-LabLock $lock }
            throw $restoreError.Exception
        }
    }
    if ($backedUp -and $restoreOk) {
        foreach ($backup in $backupPaths) {
            try {
                if ([IO.Directory]::Exists($backup)) { Remove-TreeSafe -Path $backup -Anchor $root }
                elseif ([IO.File]::Exists($backup)) { Remove-Item -LiteralPath $backup -Force -ErrorAction Stop }
            } catch { }
        }
    }
    if ($lock) { Exit-LabLock $lock }
}
