[CmdletBinding()]
param([string]$Proof, [switch]$LegacyR4)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Proof) { $LegacyR4 = $true; $Proof = Join-Path $root 'proof\dsh-ring052-r4' }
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
$restoreArtifacts = Assert-RestoreArtifacts -ProofDir $Proof -Label 'Ring'
$summary = $restoreArtifacts.Summary
$protectedBefore = $restoreArtifacts.ProtectedBefore

Assert-PackageEvidence -Proof $Proof -Summary $summary -Suite Ring -LegacyR4:$LegacyR4

$ringHash = 'C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2'
$expected = @(
    @{
        OverridesBody = "PKM2`nRingOfMercyToggle $ringHash ToggleRing FIVE F19 -`n"
        Counts = @(1, 0, 0)
        Present = @('53:0'); Absent = @('130:0', '131:0')
        Request = $null; Adapter = $false
        Caption = 'F19'; LogKey = 1
    },
    @{
        OverridesBody = "PKM2`nRingOfMercyToggle $ringHash ToggleRing FIVE OFF -`n"
        Counts = @(0, 1, 0)
        Present = @('130:0'); Absent = @('53:0', '131:0')
        Request = '[PalKeyManager] ToggleRing FIVE -> F19 requested'; Adapter = $true
        Caption = '已禁用'; LogKey = 2
    },
    @{
        OverridesBody = "PKM2`n"
        Counts = @(0, 0, 0)
        Present = @(); Absent = @('53:0', '130:0', '131:0')
        Request = '[PalKeyManager] ToggleRing FIVE -> OFF requested'; Adapter = $true
        Caption = '更改按键'; LogKey = $null
    },
    @{
        OverridesBody = "PKM2`n"
        Counts = @(1, 0, 0)
        Present = @('53:0'); Absent = @('130:0', '131:0')
        Request = $null; Adapter = $false
        Caption = $null; LogKey = 1
    }
)

$expectedConfig = 'inherit'
for ($stage = 0; $stage -le 3; $stage++) {
    $dir = Join-Path $Proof "stage$stage"
    $case = $expected[$stage]
    foreach ($name in @('UE4SS.log', 'session.log', 'snapshot.tsv', 'driver.txt', 'overrides.pkm', 'ring-result.txt', 'ring-done.txt', 'package.sha256')) {
        Assert-File (Join-Path $dir $name)
    }
    if ([IO.File]::ReadAllText((Join-Path $dir 'ring-done.txt')).Trim() -cne "$stage") { throw "Stage $stage done" }
    $result = @{}
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $dir 'ring-result.txt'))) {
        $m = [regex]::Match($line, '^([a-z_]+)=(.*)$')
        if ($m.Success) { $result[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    if (!$result.ContainsKey('stage') -or $result['stage'] -cne "$stage") { throw "Stage $stage result" }


    $driver = Read-Driver -Path (Join-Path $dir 'driver.txt') -Stage $stage -Keys @(53, 130, 131) -Counts $case.Counts

    $overridePath = Join-Path $dir 'overrides.pkm'
    $configHash = Assert-OverridesExact -Path $overridePath -ExpectedBody $case.OverridesBody -Label "RingOfMercyToggle stage $stage"
    $sessionPath = Join-Path $dir 'session.log'
    Assert-SessionStartupConfig -SessionPath $sessionPath -Expected $expectedConfig -Stage $stage
    $session = [IO.File]::ReadAllText($sessionPath)
    $snapshotPath = Join-Path $dir 'snapshot.tsv'
    Assert-SnapshotPublication -Session $session -Path $snapshotPath -Rows ([IO.File]::ReadAllLines($snapshotPath).Count - 1) -LegacyR4:$LegacyR4
    if (!$session.Contains('start RingOfMercyToggle')) { throw "Stage $stage session baseline" }
    if ($session.Contains('adapter RingOfMercyToggle') -ne $case.Adapter) { throw "Stage $stage adapter" }
    $expectedConfig = $configHash

    $ue = [IO.File]::ReadAllText((Join-Path $dir 'UE4SS.log'))
    if ($ue -match '\[Lab2\] error' -or $ue.Contains('unmatched registration, inherited')) { throw "Stage $stage error log" }

    $completePattern = '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] ring stage ' + $stage + ' complete\r?$'
    if ($stage -le 2) {
        Assert-UiSaveLogs -SnapshotPath (Join-Path $dir 'snapshot.tsv') -UeText $ue -Prefix 'ring' -Stage $stage -Caption $case.Caption -CompletePattern $completePattern
    } else {
        Assert-UiNoSaveLogs -UeText $ue -Prefix 'ring' -Stage $stage -CompletePattern $completePattern
    }

    $events = @([regex]::Matches($ue, '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[RingOfMercyToggle\] (no Ring of Mercy found|Ring of Mercy: (?:ON|OFF))\r?$'))
    if ($stage -eq 2) {
        if ($events.Count -ne 0) { throw 'Stage 2 Ring log count' }
    } else {
        if ($events.Count -ne 1) { throw "Stage $stage Ring log count=$($events.Count)" }
        if (!$events[0].Groups[2].Value.StartsWith('no Ring of Mercy', [StringComparison]::Ordinal)) { throw "Stage $stage unexpected Ring result" }
        $eventTime = Parse-Time $events[0].Groups[1].Value
        Assert-KeyWindow -Time $eventTime -Press $driver.Press -KeyIndex ($case.LogKey - 1) -Label 'Ring event' -Stage $stage
    }

    $snap = @(Import-Csv -LiteralPath (Join-Path $dir 'snapshot.tsv') -Delimiter "`t" | Where-Object { $_.source -eq 'RingOfMercyToggle' } | ForEach-Object { "$($_.vk):$($_.mask)" })
    foreach ($present in $case.Present) { if ($snap -notcontains $present) { throw "Stage $stage snapshot missing $present" } }
    foreach ($absent in $case.Absent) { if ($snap -contains $absent) { throw "Stage $stage snapshot unexpected $absent" } }

    if ($null -ne $case.Request) {
        if (!$ue.Contains($case.Request)) { throw "Stage $stage request" }
    } elseif ($ue -match '\[PalKeyManager\] ToggleRing FIVE -> .* requested') { throw "Stage $stage unexpected request" }

    Write-Output "stage$stage OK counts=$($case.Counts -join ',') snapshot=$($case.Present -join ',')"
}
'Ring four-launch retained evidence OK (4 stages)'
