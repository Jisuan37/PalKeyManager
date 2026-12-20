# Both the live runner and the offline verifier use the same stage checks.
$autoHash = '6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A'
$autoConfigHash = '2927445AD9C5DC39C28EE166F6668A3B006FDC50A6BDFCC58971398BE6AF6C52'
$autoBindingHash = Get-AutoPickBindingHash -MainHash $autoHash -SettingsHash $autoConfigHash
$autoExpected = @{ 'Scripts\main.lua' = $autoHash; 'Scripts\config.lua' = $autoConfigHash }
$sharedFixtureHash = (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'Mods\DirectOther\Scripts\main.lua')).Hash

function Assert-SharedFixture {
    param([string]$ModsDir, [string]$Anchor)
    $file = Assert-PathChainSafe -Path (Join-Path $ModsDir 'DirectOther\Scripts\main.lua') -Anchor $Anchor
    if (![IO.File]::Exists($file) -or (Get-FileHash -LiteralPath $file).Hash -cne $sharedFixtureHash) {
        throw 'Missing or unexpected pre-installed DirectOther fixture'
    }
}

function Assert-SharedKeyControl {
    param([string]$Session, [string]$SnapshotPath, [string]$UeText, [hashtable]$Driver)
    [void](Assert-SessionRecordUnique -Text $Session -Kind start -Owner DirectOther)
    $plan = Assert-SessionRecordUnique -Text $Session -Kind direct -Owner DirectOther
    $pattern = '^' + $sharedFixtureHash + ' Local_Flash=F13 Anon_([A-F0-9]{32})=ALT\+L Anon_([A-F0-9]{32})=SHIFT\+L Anon_([A-F0-9]{32})=L$'
    if ($plan -cnotmatch $pattern -or $Matches[1] -eq $Matches[2] -or $Matches[1] -eq $Matches[3] -or $Matches[2] -eq $Matches[3]) {
        throw 'DirectOther plan or fixture fingerprint mismatch'
    }
    $keys = @(Import-Csv -LiteralPath $SnapshotPath -Delimiter "`t" | Where-Object source -ceq 'DirectOther' |
        ForEach-Object { "$($_.vk):$($_.mask):$($_.kind)" } | Sort-Object)
    if (($keys -join ',') -cne '124:0:1,76:0:1,76:262144:1,76:65536:1') { throw 'Shared-key registrations missing or changed' }

    $counts = @(0,0,0,0)
    $ended = $false
    foreach ($line in ($UeText -split "`r?`n")) {
        if ($line -cmatch '^\[[^\]]+\] Event loop end$') { $ended = $true }
        if ($line -notmatch '\[DirectTest\] Shared') { continue }
        if ($ended -or $line -cnotmatch '^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3})\d*\] \[Lua\] \[DirectTest\] SharedAltL$') {
            throw "Unexpected shared-key callback: $line"
        }
        $time = Parse-IsolationTime $Matches[1]
        $key = Get-KeyWindowIndex -Time $time -PressStamps $Driver.Press
        if ($time -gt $Driver.Release[$key]) { throw 'Shared-key callback after release' }
        $counts[$key]++
    }
    if (($counts -join ',') -cne '1,0,1,0') { throw "SharedAltL callback counts $($counts -join ',')" }
}

function Read-AutoPickResult {
    param([string]$Directory, [int]$Stage, [string]$UeText)
    $result = Read-KeyValues (Join-Path $Directory 'autopick-result.txt')
    foreach ($key in @('stage','dismissed_login_dialogs','cdo_samples','cdo_final')) {
        if ($result[$key] -cnotmatch '^\d+$') { throw "Stage $Stage result missing or invalid $key" }
    }
    if ($result.stage -cne "$Stage" -or [IO.File]::ReadAllText((Join-Path $Directory 'autopick-done.txt')).Trim() -cne "$Stage") {
        throw "Stage $Stage result or completion mismatch"
    }
    $dismissed = 0
    $pattern = '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] dismissed known offline login dialog count=(\d+) total=(\d+)\r?$'
    foreach ($dm in [regex]::Matches($UeText, $pattern)) {
        $dismissed += [int]$dm.Groups[1].Value
        if ($dismissed -ne [int]$dm.Groups[2].Value) { throw "Stage $Stage inconsistent dismissed dialog totals" }
    }
    if ([int]$result.dismissed_login_dialogs -ne $dismissed) { throw "Stage $Stage dismissed_login_dialogs expected $dismissed" }
    return $result
}

function Assert-AutoPickSession {
    param([string]$Session, [string]$UeText, [bool]$Adapter, [string]$Request)
    [void](Assert-SessionRecordUnique -Text $Session -Kind start -Owner AutoPick2)
    [void](Assert-SessionRecordUnique -Text $Session -Kind settings -Owner AutoPick2 -Value $autoConfigHash)
    [void](Assert-SessionRecordUnique -Text $Session -Kind direct -Owner AutoPick2 -Value "$autoHash ToggleAutoPick=ALT+L")
    if ([regex]::Matches($Session, '(?m)^\d+ adapter AutoPick2\r?$').Count -ne [int]$Adapter) { throw 'Unexpected AutoPick2 adapter state' }
    if ($UeText -match '\[Lab2\] error' -or $UeText.Contains('unmatched registration, inherited')) { throw 'AutoPick2 error log' }
    $requests = [regex]::Matches($UeText, '(?m)^\[[^\]]+\] \[Lua\] (\[PalKeyManager\] AutoPick2/.* requested)\r?$')
    if ($requests.Count -ne [int]$Adapter -or ($Adapter -and $requests[0].Groups[1].Value -cne $Request)) {
        throw 'Unexpected AutoPick2 request'
    }
}

function Read-AutoPickDriver {
    param([string]$Path, [int]$Stage, [int[]]$Counts)
    $lines = [IO.File]::ReadAllLines($Path)
    $expectedLines = 18
    if ($lines.Count -ne $expectedLines) { throw "Stage $Stage driver shape lines=$($lines.Count) expected=$expectedLines" }
    $timestamps = @()
    $contents = @()
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) (.+)$')
        if (!$m.Success) { throw "Stage $Stage driver timestamp missing or malformed: $line" }
        $stamp = Parse-IsolationTime $m.Groups[1].Value
        if ($timestamps.Count -gt 0 -and $stamp -lt $timestamps[$timestamps.Count - 1]) {
            throw "Stage $Stage driver timestamps not monotonic"
        }
        $timestamps += $stamp
        $contents += $m.Groups[2].Value
    }
    if ($contents[0] -cne 'HUD ready') { throw "Stage $Stage driver first line is not HUD ready" }
    if ($contents[$contents.Count - 1] -cne 'complete') { throw "Stage $Stage driver last line is not complete" }
    $expectedKeys = @(76, 76, -1, -1, 131, 131, -1, -1, 76, 76, -1, -1, 131, 131, -1, -1)
    $expectedMods = @(2, 2, 0, 0, 0, 0, 0, 0, 2, 2, 0, 0, 0, 0, 0, 0)
    $expectedCounts = @()
    for ($k = 0; $k -lt 4; $k++) { $expectedCounts += @($Counts[$k], $Counts[$k], 0, 0) }
    for ($j = 0; $j -lt 16; $j++) {
        $pos = 1 + $j
        $step = [regex]::Match($contents[$pos], '^(\d+) (-?\d+) (\d+) (\d+)$')
        if (!$step.Success) { throw "Stage $Stage driver step shape at line $($pos + 1)" }
        $index = [int]$step.Groups[1].Value
        $vk = [int]$step.Groups[2].Value
        $mods = [int]$step.Groups[3].Value
        $count = [int]$step.Groups[4].Value
        if ($index -ne ($j + 1)) { throw "Stage $Stage driver index not continuous at line $($pos + 1): $index expected $($j + 1)" }
        if ($vk -ne $expectedKeys[$j]) { throw "Stage $Stage driver key mismatch at line $($pos + 1): $vk expected $($expectedKeys[$j])" }
        if ($mods -ne $expectedMods[$j]) { throw "Stage $Stage driver modifier mismatch at line $($pos + 1): $mods expected $($expectedMods[$j])" }
        if ($count -ne $expectedCounts[$j]) { throw "Stage $Stage driver candidate count mismatch at line $($pos + 1): $count expected $($expectedCounts[$j])" }
    }
    return @{
        Press    = @($timestamps[1], $timestamps[5], $timestamps[9], $timestamps[13])
        Release  = @($timestamps[3], $timestamps[7], $timestamps[11], $timestamps[15])
        Complete = $timestamps[$timestamps.Count - 1]
        Lines    = $lines
    }
}
function Get-CdoExpected([int]$Stage) {
    switch ($Stage) {
        0 { return @(160, 160, 5000, 5000) }
        1 { return @(5000, 160, 160, 5000) }
        2 { return @(5000, 5000, 5000, 5000) }
        3 { return @(160, 160, 5000, 5000) }
        default { throw "Invalid stage $Stage" }
    }
}
function Assert-AutoPickCdo {
    param([string]$UeText, [int]$Stage, [datetime[]]$Press, [datetime]$Complete, [hashtable]$Result, [int[]]$Expected)
    $pattern = '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[Lab2\] autopick cdo n=(\d+) range=(-?\d+) method=(property|GetPropertyValue) phase=(initial|key|final)\r?$'
    $cdoMatches = @([regex]::Matches($UeText, $pattern))
    if ($cdoMatches.Count -lt 10) { throw "Stage $Stage cdo probe sample count=$($cdoMatches.Count)" }
    $samples = @()
    $expectedNumber = 1
    foreach ($m in $cdoMatches) {
        $number = [int]$m.Groups[2].Value
        if ($number -ne $expectedNumber) { throw "Stage $Stage cdo sample sequence $number expected $expectedNumber" }
        $expectedNumber++
        $samples += @{
            Time  = Parse-IsolationTime $m.Groups[1].Value
            Range = [int]$m.Groups[3].Value
            Phase = $m.Groups[5].Value
        }
    }
    if (!$Expected) { $Expected = @(Get-CdoExpected $Stage) }
    $initial = @($samples | Where-Object { $_.Phase -eq 'initial' })
    $preInitial = @($initial | Where-Object { $_.Time -lt $Press[0] })
    if ($initial.Count -lt 1 -or $preInitial.Count -lt 1) { throw "Stage $Stage missing pre-key initial cdo sample" }
    if ($preInitial[$preInitial.Count - 1].Range -ne 5000) {
        throw "Stage $Stage initial cdo range=$($preInitial[$preInitial.Count - 1].Range) expected 5000"
    }
    foreach ($s in @($samples | Where-Object { $_.Time -lt $Press[0] -and $_.Phase -ne 'initial' })) {
        if ($s.Range -ne 5000) { throw "Stage $Stage cdo range=$($s.Range) before first key expected 5000" }
    }
    for ($i = 0; $i -lt 4; $i++) {
        $start = $Press[$i]
        $end = if ($i -lt 3) { $Press[$i + 1] } else { $Press[$i].AddMilliseconds(3000) }
        $settled = @($samples | Where-Object { $_.Time -ge $start.AddMilliseconds(1500) -and $_.Time -lt $end })
        if ($settled.Count -lt 2) { throw "Stage $Stage key $($i + 1) settled cdo sample count=$($settled.Count)" }
        foreach ($s in $settled) {
            if ($s.Range -ne $expected[$i]) {
                throw "Stage $Stage key $($i + 1) settled cdo range=$($s.Range) expected=$($expected[$i]) at $($s.Time.ToString('HH:mm:ss.fff'))"
            }
        }
        $previous = if ($i -eq 0) { 5000 } else { $expected[$i - 1] }
        if ($expected[$i] -ne $previous) {
            $transition = @($samples | Where-Object {
                $_.Time -ge $start -and $_.Time -lt $end -and $_.Range -eq $expected[$i]
            })
            if ($transition.Count -lt 1) { throw "Stage $Stage key $($i + 1) missing cdo transition to $($expected[$i])" }
        }
    }
    $final = @($samples | Where-Object { $_.Phase -eq 'final' })
    if ($final.Count -ne 1) { throw "Stage $Stage final cdo sample count=$($final.Count)" }
    if ($final[0].Time -lt $Complete) { throw "Stage $Stage final cdo sample before driver completion" }
    if ($final[0].Range -ne $expected[3]) {
        throw "Stage $Stage final cdo range=$($final[0].Range) expected=$($expected[3])"
    }
    if ($Result.ContainsKey('cdo_samples') -and [int]$Result['cdo_samples'] -ne $samples.Count) {
        throw "Stage $Stage result cdo_samples=$($Result['cdo_samples']) parsed=$($samples.Count)"
    }
    if ($Result.ContainsKey('cdo_final') -and $Result['cdo_final'] -cne "$($expected[3])") {
        throw "Stage $Stage result cdo_final=$($Result['cdo_final']) expected=$($expected[3])"
    }
    return @{ Samples = $samples.Count; Expected = $expected }
}
function Assert-AutoPickSnapshot {
    param([string]$Path, [string[]]$Expected, [int]$Stage)
    $text = [IO.File]::ReadAllText($Path)
    if ([string]::IsNullOrEmpty($text) -or !$text.EndsWith("`n")) { throw "Stage $Stage snapshot missing header or trailing LF" }
    $lines = $text.Substring(0, $text.Length - 1) -split "`n"
    if ($lines.Count -lt 1 -or $lines[0].TrimEnd("`r") -cne "vk`tmask`tkind`tsource") {
        throw "Stage $Stage snapshot header invalid"
    }
    $rows = @()
    for ($i = 1; $i -lt $lines.Count; $i++) {
        $line = $lines[$i].TrimEnd("`r")
        $fields = $line.Split([char]9)
        if ($fields.Length -ne 4) { throw "Stage $Stage snapshot row $($i + 1) field count" }
        $vk = 0; $mask = 0; $kind = 0
        if (![int]::TryParse($fields[0], [Globalization.NumberStyles]::None, [Globalization.CultureInfo]::InvariantCulture, [ref]$vk) -or $vk -lt 1 -or $vk -gt 254) {
            throw "Stage $Stage snapshot row $($i + 1) vk invalid"
        }
        if (![int]::TryParse($fields[1], [Globalization.NumberStyles]::None, [Globalization.CultureInfo]::InvariantCulture, [ref]$mask) -or
            $mask -lt 0 -or (($mask -bor 0x70000) -ne 0x70000)) {
            throw "Stage $Stage snapshot row $($i + 1) mask invalid"
        }
        if (![int]::TryParse($fields[2], [Globalization.NumberStyles]::None, [Globalization.CultureInfo]::InvariantCulture, [ref]$kind) -or $kind -lt 0) {
            throw "Stage $Stage snapshot row $($i + 1) kind invalid"
        }
        if ($fields[3].Length -gt 0 -and ($fields[3] -cne $fields[3].Trim() -or $fields[3] -match '[\x00-\x1f]')) {
            throw "Stage $Stage snapshot row $($i + 1) source invalid"
        }
        if ($fields[3] -ceq 'AutoPick2') {
            if ($kind -ne 1) { throw "Stage $Stage AutoPick2 snapshot kind=$kind expected=1" }
            $rows += ($vk.ToString() + ':' + $mask.ToString())
        }
    }
    $rows = @($rows | Sort-Object)
    $wanted = @($Expected | Sort-Object)
    if (($rows -join ',') -cne ($wanted -join ',')) {
        throw "Stage $Stage AutoPick2 snapshot rows=$($rows -join ',') expected=$($wanted -join ',')"
    }
    return ($lines.Count - 1)
}
function Get-AutoPickCases {
    param([switch]$LegacyR4)
    $hash = if ($LegacyR4) { $autoHash } else { $autoBindingHash }
    return @(
        @{
            Counts = @(1, 0, 1, 0); Snapshot = @('76:262144'); Adapter = $false; Caption = 'F20'
            Body = "PKM2`nAutoPick2 $hash ToggleAutoPick ALT+L F20 -`n"
            Request = $null
        },
        @{
            Counts = @(0, 1, 0, 1); Snapshot = @('131:0'); Adapter = $true; Caption = '已禁用'
            Body = "PKM2`nAutoPick2 $hash ToggleAutoPick ALT+L OFF -`n"
            Request = '[PalKeyManager] AutoPick2/ToggleAutoPick ALT+L -> F20 requested'
        },
        @{
            Counts = @(0, 0, 0, 0); Snapshot = @(); Adapter = $true; Caption = '更改按键'
            Body = "PKM2`n"
            Request = '[PalKeyManager] AutoPick2/ToggleAutoPick ALT+L -> OFF requested'
        },
        @{
            Counts = @(1, 0, 1, 0); Snapshot = @('76:262144'); Adapter = $false; Caption = $null
            Body = "PKM2`n"
            Request = $null
        }
    )
}

function Assert-AutoPickStage {
    param([string]$Directory, [int]$Stage, [hashtable]$Case, [string]$ExpectedConfig, [switch]$LegacyR4)
    $ueText = [IO.File]::ReadAllText((Join-Path $Directory 'UE4SS.log'))
    $result = Read-AutoPickResult -Directory $Directory -Stage $Stage -UeText $ueText
    $driverData = Read-AutoPickDriver -Path (Join-Path $Directory 'driver.txt') -Stage $Stage -Counts $Case.Counts
    $checksum = Assert-OverridesExact -Path (Join-Path $Directory 'overrides.pkm') -ExpectedBody $Case.Body -Label "AutoPick2 stage $Stage"
    $sessionPath = Join-Path $Directory 'session.log'
    Assert-SessionStartupConfig -SessionPath $sessionPath -Expected $ExpectedConfig -Stage $Stage
    $session = [IO.File]::ReadAllText($sessionPath)
    Assert-AutoPickSession -Session $session -UeText $ueText -Adapter $Case.Adapter -Request $Case.Request
    $snapshot = Join-Path $Directory 'snapshot.tsv'
    $count = Assert-AutoPickSnapshot -Path $snapshot -Expected $Case.Snapshot -Stage $Stage
    Assert-SnapshotPublication -Session $session -Path $snapshot -Rows $count -LegacyR4:$LegacyR4
    if (!$LegacyR4) {
        Assert-SharedKeyControl -Session $session -SnapshotPath $snapshot -UeText $ueText -Driver $driverData
    }
    $completePattern = '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] autopick stage ' + $Stage + ' complete'
    if ($Stage -le 2) {
        Assert-UiSaveLogs -UeText $ueText -Prefix autopick -Stage $Stage -Caption $Case.Caption -CompletePattern $completePattern -SnapshotPath $snapshot
    } else {
        Assert-UiNoSaveLogs -UeText $ueText -Prefix autopick -Stage $Stage -CompletePattern $completePattern
    }
    $cdo = Assert-AutoPickCdo -UeText $ueText -Stage $Stage -Press $driverData.Press -Complete $driverData.Complete -Result $result
    return @{ Checksum=$checksum; Cdo=$cdo; Dismissed=$result.dismissed_login_dialogs }
}

# Preflight checks only the build. Both actual runs must still match that
# original build, with a single marker rename for the second run.
function Get-ControlPackage {
    param([string]$Dist, [string]$Installed, [string]$Anchor, [string[]]$Baseline,
          [switch]$Preflight, [switch]$Disabled)
    [void](Assert-PathChainSafe -Path $Dist -Anchor $Anchor)
    Assert-TreeHasNoReparse $Dist
    if (@(Get-ChildItem -LiteralPath $Dist -Recurse -File -Force).Count -ne 10) { throw 'Unexpected build inventory' }
    $built = @(Get-PackageHashLines -Base $Dist -Anchor $Anchor)
    if ($Preflight) { return $built }
    if (!$Baseline) { throw 'Missing package preflight' }
    Assert-PackageLines -Lines $built -Expected $Baseline
    $loaded = @(Get-PackageHashLines -Base $Installed -Anchor $Anchor -Disabled:$Disabled)
    Assert-PackageLines -Lines $loaded -Expected $Baseline
    return $loaded
}

function Write-ControlSnapshotState {
    param([string]$RunDir, [string]$Anchor, [string]$Source)
    $label = Split-Path -Leaf $RunDir
    $retained = $label -ceq 'without-pkm'
    $state = if ($retained) { 'retained-unchanged-copy' } else { 'new-run-snapshot' }
    $generated = if ($retained) { 'false' } else { 'true' }
    $file = Assert-PathChainSafe -Path (Join-Path $RunDir 'snapshot-state.txt') -Anchor $Anchor
    $sourceFile = Assert-PathChainSafe -Path $Source -Anchor $Anchor
    Set-Content -LiteralPath $file -Encoding utf8 -Value @(
        "run=$label", "state=$state", "generated_this_run=$generated",
        "source_sha256=$((Get-FileHash -LiteralPath $sourceFile).Hash)"
    )
}

function Assert-ControlRun {
    param([string]$Directory)
    $label = Split-Path -Leaf $Directory
    $withPkm = $label -ceq 'with-pkm'
    $text = [IO.File]::ReadAllText((Join-Path $Directory 'UE4SS.log'))
    $result = Read-AutoPickResult -Directory $Directory -Stage 3 -UeText $text
    $body = "PKM2`nAutoPick2 $autoBindingHash ToggleAutoPick ALT+L F20 -`n"
    $checksum = Assert-OverridesExact -Path (Join-Path $Directory 'overrides.pkm') -ExpectedBody $body -Label $label
    $state = Read-KeyValues (Join-Path $Directory 'snapshot-state.txt')
    if ($state.run -cne $label) { throw "$label snapshot run mismatch" }
    if ($withPkm) {
        $snapshot = Join-Path $Directory 'snapshot.tsv'
        if ($state.state -cne 'new-run-snapshot' -or $state.generated_this_run -cne 'true') { throw "$label snapshot state" }
        $sessionPath = Join-Path $Directory 'session.log'
        Assert-SessionStartupConfig -SessionPath $sessionPath -Expected $checksum -Stage 3
        $session = [IO.File]::ReadAllText($sessionPath)
        Assert-AutoPickSession -Session $session -UeText $text -Adapter $true `
            -Request '[PalKeyManager] AutoPick2/ToggleAutoPick ALT+L -> F20 requested'
        Assert-SnapshotPublication -Session $session -Path $snapshot -Rows ([IO.File]::ReadAllLines($snapshot).Count - 1)
        $counts = @(0,1,0,1)
        $ranges = @(5000,160,160,5000)
    } else {
        $snapshot = Join-Path $Directory 'snapshot-retained-unchanged.tsv'
        if ($label -cne 'without-pkm' -or $state.state -cne 'retained-unchanged-copy' -or
            $state.generated_this_run -cne 'false' -or (Test-Path -LiteralPath (Join-Path $Directory 'snapshot.tsv'))) {
            throw "$label snapshot is not a retained copy"
        }
        if ($text.Contains('[PalKeyManager]') -or $text.Contains("Mod 'PalKeyManager' has enabled.txt")) {
            throw 'without-pkm unexpected PKM activity'
        }
        $counts = @(1,0,1,0)
        $ranges = @(160,160,5000,5000)
    }
    [void](Assert-AutoPickSnapshot -Path $snapshot -Expected @('131:0') -Stage 3)
    if ($state.source_sha256 -cne (Get-FileHash -LiteralPath $snapshot).Hash) { throw "$label snapshot fingerprint" }
    $inputData = Read-AutoPickDriver -Path (Join-Path $Directory 'driver.txt') -Stage 3 -Counts $counts
    if ([int]$result.cdo_samples -lt 20) { throw "$label too few CDO samples" }
    [void](Assert-AutoPickCdo -UeText $text -Stage 3 -Press $inputData.Press -Complete $inputData.Complete -Result $result -Expected $ranges)
}
