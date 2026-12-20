[CmdletBinding()]
param([string]$Proof, [switch]$LegacyR4)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Proof) { $LegacyR4 = $true; $Proof = Join-Path $root 'proof\dsh-palpanel052-r4' }
$Proof = (Resolve-Path -LiteralPath $Proof).Path

function Assert-File([string]$Path) {
    if (!(Test-Path -LiteralPath $Path)) { throw "Missing $Path" }
}
function Parse-Time([string]$Text) {
    try {
        return [datetime]::ParseExact($Text, 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
    } catch {
        throw "Invalid timestamp: $Text"
    }
}
function Read-Driver {
    param([string]$Path, [int]$Stage, [int[]]$Keys, [int[]]$Counts)
    Assert-File $Path
    $lines = [IO.File]::ReadAllLines($Path)
    $expectedLines = 2 + 4 * $Keys.Count
    if ($lines.Count -ne $expectedLines) { throw "Stage $Stage driver shape lines=$($lines.Count) expected=$expectedLines" }
    $timestamps = @()
    $contents = @()
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) (.+)$')
        if (!$m.Success) { throw "Stage $Stage driver timestamp missing or malformed: $line" }
        $stamp = Parse-Time $m.Groups[1].Value
        if ($timestamps.Count -gt 0 -and $stamp -lt $timestamps[$timestamps.Count - 1]) {
            throw "Stage $Stage driver timestamps not monotonic"
        }
        $timestamps += $stamp
        $contents += $m.Groups[2].Value
    }
    if ($contents[0] -cne 'HUD ready') { throw "Stage $Stage driver first line is not HUD ready" }
    if ($contents[$contents.Count - 1] -cne 'complete') { throw "Stage $Stage driver last line is not complete" }
    $press = @()
    for ($i = 0; $i -lt $Keys.Count; $i++) {
        $press += $timestamps[1 + 4 * $i]
        for ($j = 0; $j -lt 4; $j++) {
            $pos = 1 + 4 * $i + $j
            $step = [regex]::Match($contents[$pos], '^(\d+) (-?\d+) (\d+) (\d+)$')
            if (!$step.Success) { throw "Stage $Stage driver step shape at line $($pos + 1)" }
            $index = [int]$step.Groups[1].Value
            $vk = [int]$step.Groups[2].Value
            $shift = [int]$step.Groups[3].Value
            $count = [int]$step.Groups[4].Value
            if ($index -ne $pos) { throw "Stage $Stage driver index not continuous at line $($pos + 1): $index expected $pos" }
            $expectedVk = if ($j -lt 2) { $Keys[$i] } else { -1 }
            if ($vk -ne $expectedVk) { throw "Stage $Stage driver key mismatch at line $($pos + 1): $vk expected $expectedVk" }
            if ($shift -ne 0) { throw "Stage $Stage driver shift mismatch at line $($pos + 1)" }
            $expectedCount = if ($j -lt 2) { $Counts[$i] } else { 0 }
            if ($count -ne $expectedCount) { throw "Stage $Stage driver candidate count mismatch at line $($pos + 1): $count expected $expectedCount" }
        }
    }
    return @{ Press = $press; Timestamps = $timestamps }
}
function Assert-KeyWindow {
    param([datetime]$Time, [datetime[]]$Press, [int]$KeyIndex, [string]$Label, [int]$Stage)
    $last = $Press.Count - 1
    if ($last -lt 0) { throw "Stage $Stage $Label driver press times missing" }
    if ($KeyIndex -lt 0 -or $KeyIndex -gt $last) { throw "Stage $Stage $Label invalid key index" }
    $lastLimit = $Press[$last].AddMilliseconds(3000)
    if ($Time -lt $Press[0]) { throw "Stage $Stage $Label before first key press" }
    if ($Time -ge $lastLimit) { throw "Stage $Stage $Label beyond last key window (+3000ms)" }
    $start = $Press[$KeyIndex]
    $end = if ($KeyIndex -lt $last) { $Press[$KeyIndex + 1] } else { $lastLimit }
    if ($Time -lt $start -or $Time -ge $end) {
        throw "Stage $Stage $Label outside key $($KeyIndex + 1) window"
    }
}

$summaryPath = Join-Path $Proof 'summary.txt'
Assert-File $summaryPath
$restoreArtifacts = Assert-RestoreArtifacts -ProofDir $Proof -Label 'PalScouter'
$summary = $restoreArtifacts.Summary
$protectedBefore = $restoreArtifacts.ProtectedBefore

Assert-PackageEvidence -Proof $Proof -Summary $summary -Suite PalScouter -LegacyR4:$LegacyR4

$palHash = '5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2'
$expected = @(
    @{
        OverridesBody = "PKM2`nPalScouter $palHash TogglePanel F8 F14 -`n"
        Counts = @(2, 0, 2, 0)
        Present = '119:0'; Absent = @('125:0')
        Request = $null; Adapter = $false
        Caption = 'F14'; OnKey = 1; OffKey = 3
    },
    @{
        OverridesBody = "PKM2`nPalScouter $palHash TogglePanel F8 OFF -`n"
        Counts = @(1, 1, 1, 1)
        Present = '125:0'; Absent = @('119:0')
        Request = '[PalKeyManager] TogglePanel F8 -> F14 requested'; Adapter = $true
        Caption = '已禁用'; OnKey = 2; OffKey = 4
    },
    @{
        OverridesBody = "PKM2`n"
        Counts = @(1, 0, 1, 0)
        Present = $null; Absent = @('119:0', '125:0')
        Request = '[PalKeyManager] TogglePanel F8 -> OFF requested'; Adapter = $true
        Caption = '更改按键'; OnKey = $null; OffKey = $null
    },
    @{
        OverridesBody = "PKM2`n"
        Counts = @(2, 0, 2, 0)
        Present = '119:0'; Absent = @('125:0')
        Request = $null; Adapter = $false
        Caption = $null; OnKey = 1; OffKey = 3
    }
)

$expectedConfig = 'inherit'
for ($stage = 0; $stage -le 3; $stage++) {
    $dir = Join-Path $Proof "stage$stage"
    $case = $expected[$stage]
    foreach ($name in @('UE4SS.log', 'session.log', 'snapshot.tsv', 'driver.txt', 'overrides.pkm', 'palpanel-result.txt', 'palpanel-done.txt', 'measure-done.txt', 'package.sha256')) {
        Assert-File (Join-Path $dir $name)
    }
    if ([IO.File]::ReadAllText((Join-Path $dir 'palpanel-done.txt')).Trim() -cne "$stage") { throw "Stage $stage done" }
    if ([IO.File]::ReadAllText((Join-Path $dir 'measure-done.txt')).Trim() -cne '1') { throw "Stage $stage measure done" }
    $result = @{}
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $dir 'palpanel-result.txt'))) {
        $m = [regex]::Match($line, '^([a-z_]+)=(.*)$')
        if ($m.Success) { $result[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    if (!$result.ContainsKey('stage') -or $result['stage'] -cne "$stage") { throw "Stage $stage result" }


    $driver = Read-Driver -Path (Join-Path $dir 'driver.txt') -Stage $stage -Keys @(119, 125, 119, 125) -Counts $case.Counts

    $overridePath = Join-Path $dir 'overrides.pkm'
    $configHash = Assert-OverridesExact -Path $overridePath -ExpectedBody $case.OverridesBody -Label "PalScouter stage $stage"
    $sessionPath = Join-Path $dir 'session.log'
    Assert-SessionStartupConfig -SessionPath $sessionPath -Expected $expectedConfig -Stage $stage
    $session = [IO.File]::ReadAllText($sessionPath)
    $snapshotPath = Join-Path $dir 'snapshot.tsv'
    Assert-SnapshotPublication -Session $session -Path $snapshotPath -Rows ([IO.File]::ReadAllLines($snapshotPath).Count - 1) -LegacyR4:$LegacyR4
    if (!$session.Contains('start PalScouter')) { throw "Stage $stage session baseline" }
    if ($session.Contains('adapter PalScouter') -ne $case.Adapter) { throw "Stage $stage adapter" }
    $expectedConfig = $configHash

    $ue = [IO.File]::ReadAllText((Join-Path $dir 'UE4SS.log'))
    if ($ue -match '\[Lab2\] error' -or $ue.Contains('unmatched registration, inherited')) { throw "Stage $stage error log" }

    $completePattern = '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] palpanel stage ' + $stage + ' complete\r?$'
    if ($stage -le 2) {
        Assert-UiSaveLogs -SnapshotPath (Join-Path $dir 'snapshot.tsv') -UeText $ue -Prefix 'palpanel' -Stage $stage -Caption $case.Caption -CompletePattern $completePattern
    } else {
        Assert-UiNoSaveLogs -UeText $ue -Prefix 'palpanel' -Stage $stage -CompletePattern $completePattern
    }

    $frames = @([regex]::Matches($ue, '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] frameWindow (\d+) titleDraws=(\d+)\r?$'))
    if ($frames.Count -ne 14) { throw "Stage $stage frame windows count=$($frames.Count)" }
    $draws = @()
    for ($i = 0; $i -lt 14; $i++) {
        if ([int]$frames[$i].Groups[1].Value -ne ($i + 1)) { throw "Stage $stage frame window index" }
        $draws += [int]$frames[$i].Groups[2].Value
    }
    $total = ($draws | Measure-Object -Sum).Sum
    $drawMatch = [regex]::Match($summary, "(?m)^Stage $stage OK .*hud_draws=(\d+)")
    if (!$drawMatch.Success -or [int]$drawMatch.Groups[1].Value -ne $total) { throw "Stage $stage draw total" }
    if ($stage -eq 2) {
        if (@($draws | Where-Object { $_ -ne 0 }).Count -ne 0) { throw 'Stage 2 draws' }
    } else {
        if ($total -le 0 -or $draws[13] -ne 0) { throw "Stage $stage draw envelope" }
    }

    $events = @([regex]::Matches($ue, '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[PalScouter\] Nearby panel (ON|OFF)\r?$'))
    $onTimes = @()
    $offTimes = @()
    foreach ($ev in $events) {
        $time = Parse-Time $ev.Groups[1].Value
        if ($ev.Groups[2].Value -ceq 'ON') { $onTimes += $time }
        elseif ($ev.Groups[2].Value -ceq 'OFF') { $offTimes += $time }
        else { throw "Stage $stage unexpected panel event" }
    }
    if ($stage -eq 2) {
        if ($onTimes.Count -ne 0 -or $offTimes.Count -ne 0) { throw 'Stage 2 ON/OFF count' }
    } else {
        if ($onTimes.Count -ne 1 -or $offTimes.Count -ne 1) { throw "Stage $stage ON/OFF count" }
        Assert-KeyWindow -Time $onTimes[0] -Press $driver.Press -KeyIndex ($case.OnKey - 1) -Label 'ON' -Stage $stage
        Assert-KeyWindow -Time $offTimes[0] -Press $driver.Press -KeyIndex ($case.OffKey - 1) -Label 'OFF' -Stage $stage
    }

    $snap = @(Import-Csv -LiteralPath (Join-Path $dir 'snapshot.tsv') -Delimiter "`t" | Where-Object { $_.source -eq 'PalScouter' } | ForEach-Object { "$($_.vk):$($_.mask)" })
    if ($null -ne $case.Present -and $snap -notcontains $case.Present) { throw "Stage $stage snapshot missing $($case.Present)" }
    foreach ($item in $case.Absent) { if ($snap -contains $item) { throw "Stage $stage snapshot unexpected $item" } }
    if ($snap -notcontains '119:65536') { throw "Stage $stage other action control" }

    if ($null -ne $case.Request) {
        if (!$ue.Contains($case.Request)) { throw "Stage $stage request" }
    } elseif ($ue -match '\[PalKeyManager\] TogglePanel F8 -> .* requested') { throw "Stage $stage unexpected request" }

    Write-Output "stage$stage OK hudDraws=$total counts=$($case.Counts -join ',') snapshot=$($case.Present)"
}
'PalScouter four-launch retained evidence OK (4 stages)'
