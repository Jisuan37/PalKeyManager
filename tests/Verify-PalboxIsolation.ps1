[CmdletBinding()]
param([string]$Proof, [switch]$LegacyR4, [switch]$MouseChord, [switch]$RequireFocus)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Proof) { $LegacyR4 = $true; $Proof = Join-Path $root 'proof\dsh-palbox052-r4' }
$Proof = (Resolve-Path -LiteralPath $Proof).Path
if ($RequireFocus -and (!$MouseChord -or $LegacyR4)) { throw 'Focus checks require current -Proof and -MouseChord' }

function Assert-File([string]$Path) {
    if (![IO.File]::Exists($Path)) { throw "Missing $Path" }
}
function Parse-Stamp([string]$Text, [string]$Label) {
    try {
        return [datetime]::ParseExact($Text, 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
    } catch {
        throw "$Label invalid timestamp '$Text'"
    }
}

# Summary and post-restore record must agree, have no failure marker, and the
# completion line must be the final non-empty content after restore verification.
$restoreArtifacts = Assert-RestoreArtifacts -ProofDir $Proof -Label 'Palbox'
$summary = $restoreArtifacts.Summary

# Top-level package manifest: 10 relative paths with uppercase SHA-256.
Assert-PackageEvidence -Proof $Proof -Summary $summary -Suite Palbox -LegacyR4:$LegacyR4

$overrideKey = 'PalboxAnywhere E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC Local_handle_open_key K'
# Captions are built from code points so this script stays ASCII-safe for Windows PowerShell 5.1.
$captionDisabled = [string]([char]0x5DF2) + [char]0x7981 + [char]0x7528
$captionRebind = [string]([char]0x66F4) + [char]0x6539 + [char]0x6309 + [char]0x952E
$expected = @(
    @{ Counts = @(1, 0, 1, 0); Notices = 2; Snapshot = '75:0,76:0'; Request = $null; Adapter = $false; Caption = 'F19'; Body = "PKM2`n$overrideKey F19 -`n" },
    @{ Counts = @(0, 1, 1, 0); Notices = 2; Snapshot = '76:0,130:0'; Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> F19 requested'; Adapter = $true; Caption = $captionDisabled; Body = "PKM2`n$overrideKey OFF -`n" },
    @{ Counts = @(0, 0, 1, 0); Notices = 1; Snapshot = '76:0'; Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> OFF requested'; Adapter = $true; Caption = $captionRebind; Body = "PKM2`n" },
    @{ Counts = @(1, 0, 1, 0); Notices = 2; Snapshot = '75:0,76:0'; Request = $null; Adapter = $false; Caption = $null; Body = "PKM2`n" }
)
$keys = @(75, 130, 76, 131)
if ($MouseChord) {
    if ($LegacyR4) { throw 'Mouse chord verification requires current evidence' }
    $keys = @(75, 5, 76, 5)
    $expected[0].Caption = 'Ctrl+Alt+Shift+Mouse 4'
    $expected[0].Body = "PKM2`n$overrideKey CONTROL+ALT+SHIFT+XBUTTON_ONE -`n"
    $expected[1].Snapshot = '5:458752,76:0'
    $expected[1].Request = '[PalKeyManager] PalboxAnywhere/Local_handle_open_key K -> CONTROL+ALT+SHIFT+XBUTTON_ONE requested'
}
$noticePattern = '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[Lab2\] local notice (\d+)\r?$'
$checksums = @()

for ($stage = 0; $stage -le 3; $stage++) {
    $dir = Join-Path $Proof "stage$stage"
    $case = $expected[$stage]
    $candidates = $case.Counts.Clone()
    if ($MouseChord -and $stage -eq 1) { $candidates[3] = 1 }
    foreach ($name in @('UE4SS.log', 'session.log', 'snapshot.tsv', 'driver.txt', 'overrides.pkm', 'palbox-result.txt', 'palbox-done.txt', 'package.sha256')) {
        Assert-File (Join-Path $dir $name)
    }

    if ([IO.File]::ReadAllText((Join-Path $dir 'palbox-done.txt')).Trim() -cne "$stage") {
        throw "Stage $stage done marker"
    }

    $result = @{}
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $dir 'palbox-result.txt'))) {
        if ($line -match '^([a-z_]+)=(.*)$') { $result[$Matches[1]] = $Matches[2] }
    }
    $resultNotices = 0
    $resultExpected = 0
    if (!$result.ContainsKey('stage') -or $result['stage'] -cne "$stage") { throw "Stage $stage result stage" }
    if (!$result.ContainsKey('notices') -or !$result.ContainsKey('expected_notices') -or
        ![int]::TryParse($result['notices'], [ref]$resultNotices) -or
        ![int]::TryParse($result['expected_notices'], [ref]$resultExpected)) {
        throw "Stage $stage result notice fields"
    }
    if ($resultNotices -ne $case.Notices -or $resultExpected -ne $case.Notices) {
        throw "Stage $stage result notices=$resultNotices expected=$resultExpected"
    }



    # Raw-byte override validation: exact body, LF framing, checksum and trailing newline.
    $checksum = Assert-OverridesExact -Path (Join-Path $dir 'overrides.pkm') -ExpectedBody $case.Body -Label "palbox stage $stage"
    $checksums += $checksum

    # Startup config must chain from the previous stage's saved override checksum.
    $startup = if ($stage -eq 0) { 'inherit' } else { $checksums[$stage - 1] }
    $sessionPath = Join-Path $dir 'session.log'
    Assert-SessionStartupConfig -SessionPath $sessionPath -Expected $startup -Stage $stage
    $session = [IO.File]::ReadAllText($sessionPath)
    $snapshotPath = Join-Path $dir 'snapshot.tsv'
    Assert-SnapshotPublication -Session $session -Path $snapshotPath -Rows ([IO.File]::ReadAllLines($snapshotPath).Count - 1) -LegacyR4:$LegacyR4
    if (!$session.Contains('direct PalboxAnywhere E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC Local_handle_open_key=K Local_handle_selector_key=L')) {
        throw "Stage $stage session direct plan"
    }
    if ($session.Contains('adapter PalboxAnywhere') -ne $case.Adapter) {
        throw "Stage $stage adapter state"
    }

    # Driver: 18 timestamped lines, 4 x 4 steps plus HUD ready and complete.
    $driverPath = Join-Path $dir 'driver.txt'
    $driverLines = [IO.File]::ReadAllLines($driverPath)
    if ($driverLines.Count -ne 18) { throw "Stage $stage driver line count $($driverLines.Count)" }
    $driverStamps = New-Object 'System.Collections.Generic.List[datetime]'
    $driverBodies = New-Object 'System.Collections.Generic.List[string]'
    $lastStamp = $null
    foreach ($line in $driverLines) {
        if ($line -notmatch '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) (.*)$') {
            throw "Stage $stage driver line without timestamp: '$line'"
        }
        $stamp = Parse-Stamp $Matches[1] "Stage $stage driver"
        if ($null -ne $lastStamp -and $stamp -lt $lastStamp) {
            throw "Stage $stage driver timestamps not monotonic"
        }
        $lastStamp = $stamp
        $driverStamps.Add($stamp)
        $driverBodies.Add($Matches[2])
    }
    if ($driverBodies[0] -cne 'HUD ready') { throw "Stage $stage driver first line" }
    if ($driverBodies[17] -cne 'complete') { throw "Stage $stage driver completion line" }
    $pressTimes = @()
    for ($i = 0; $i -lt 4; $i++) {
        for ($j = 0; $j -lt 4; $j++) {
            $lineIndex = 1 + 4 * $i + $j
            $body = $driverBodies[$lineIndex]
            if ($body -notmatch '^(\d+) (-?\d+) (-?\d+) (\d+)$') {
                throw "Stage $stage driver step format line $($lineIndex + 1)"
            }
            $stepIndex = [int]$Matches[1]
            $vk = [int]$Matches[2]
            $modifiers = [int]$Matches[3]
            $count = [int]$Matches[4]
            if ($stepIndex -ne $lineIndex) { throw "Stage $stage driver step index $stepIndex expected $lineIndex" }
            $expectedVk = if ($j -lt 2) { $keys[$i] } else { -1 }
            if ($vk -ne $expectedVk) { throw "Stage $stage driver step $lineIndex key $vk expected $expectedVk" }
            $expectedMask = if ($MouseChord -and $i -eq 1 -and $j -lt 2) { 7 } else { 0 }
            if ($modifiers -ne $expectedMask) { throw "Stage $stage driver step $lineIndex modifiers $modifiers" }
            $expectedCount = if ($j -lt 2) { $candidates[$i] } else { 0 }
            if ($count -ne $expectedCount) { throw "Stage $stage driver step $lineIndex count $count expected $expectedCount" }
            if ($j -eq 0) { $pressTimes += $driverStamps[$lineIndex] }
        }
    }

    $snapshotRows = @(Import-Csv -LiteralPath (Join-Path $dir 'snapshot.tsv') -Delimiter "`t" | Where-Object { $_.source -eq 'PalboxAnywhere' } | Sort-Object { [int]$_.vk })
    $actualSnapshot = ($snapshotRows | ForEach-Object { "$($_.vk):$($_.mask)" }) -join ','
    if ($actualSnapshot -cne $case.Snapshot) { throw "Stage $stage snapshot $actualSnapshot expected $($case.Snapshot)" }

    $uePath = Join-Path $dir 'UE4SS.log'
    $ue = [IO.File]::ReadAllText($uePath)
    if ($RequireFocus -and $stage -eq 0) {
        $events = @([regex]::Matches($ue, '(?m)\[Lab2\] (Chinese search focus=|focus moved to entry=|capture armed=)[^\r\n]*') |
            ForEach-Object { $_.Value })
        $expectedFocus = @(
            '[Lab2] Chinese search focus=true text=终端'
            '[Lab2] focus moved to entry=true'
            '[Lab2] capture armed=true cancelled=true'
        )
        if (($events -join "`n") -cne ($expectedFocus -join "`n")) {
            throw 'Missing, ambiguous or failed Chinese search and capture focus checks'
        }
        Write-Output 'UMG search text, focus transfer and capture cancellation OK'
    }
    if ($MouseChord -and $stage -eq 0 -and !$ue.Contains('[Lab2] palbox cancel, Chinese alias and undo OK')) {
        throw 'Missing cancel and undo checks'
    }
    if ($ue -match '\[Lab2\] error' -or $ue.Contains('unmatched registration, inherited')) {
        throw "Stage $stage error log"
    }
    $completePattern = "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] palbox stage $stage complete notices=$($case.Notices)\r?$"
    if ($stage -lt 3) {
        Assert-UiSaveLogs -SnapshotPath (Join-Path $dir 'snapshot.tsv') -UeText $ue -Prefix 'palbox' -Stage $stage -Caption $case.Caption -CompletePattern $completePattern
    } else {
        Assert-UiNoSaveLogs -UeText $ue -Prefix 'palbox' -Stage $stage -CompletePattern $completePattern
    }
    if ($null -ne $case.Request) {
        if (!$ue.Contains($case.Request)) { throw "Stage $stage request log" }
    } elseif ($ue -match '\[PalKeyManager\] PalboxAnywhere/Local_handle_open_key .* requested') {
        throw "Stage $stage unexpected request"
    }

    # Each notice must fall inside exactly one key window driven by real press times:
    # [press[i], press[i+1]) for i=0..2 and [press[3], press[3]+3000ms] for the last key.
    $noticeMatches = @([regex]::Matches($ue, $noticePattern))
    if ($noticeMatches.Count -ne $case.Notices) {
        throw "Stage $stage notice log count $($noticeMatches.Count) expected $($case.Notices)"
    }
    $lastNoticeTime = $null
    $windowCounts = @(0, 0, 0, 0)
    for ($n = 0; $n -lt $noticeMatches.Count; $n++) {
        $match = $noticeMatches[$n]
        $seq = 0
        if (![int]::TryParse($match.Groups[2].Value, [ref]$seq) -or $seq -ne ($n + 1)) {
            throw "Stage $stage notice sequence $($match.Groups[2].Value) expected $($n + 1)"
        }
        $noticeTime = Parse-Stamp $match.Groups[1].Value "Stage $stage notice $seq"
        if ($null -ne $lastNoticeTime -and $noticeTime -lt $lastNoticeTime) {
            throw "Stage $stage notice timestamps not ordered"
        }
        $lastNoticeTime = $noticeTime
        if ($noticeTime -lt $pressTimes[0]) { throw "Stage $stage notice $seq before first key" }
        if ($noticeTime -gt $pressTimes[3].AddMilliseconds(3000)) { throw "Stage $stage notice $seq after last key window" }
        $window = 3
        if ($noticeTime -lt $pressTimes[1]) { $window = 0 }
        elseif ($noticeTime -lt $pressTimes[2]) { $window = 1 }
        elseif ($noticeTime -lt $pressTimes[3]) { $window = 2 }
        $windowCounts[$window] += 1
    }
    for ($i = 0; $i -lt 4; $i++) {
        if ($windowCounts[$i] -ne $case.Counts[$i]) {
            throw "Stage $stage key window $i notices=$($windowCounts[$i]) expected=$($case.Counts[$i])"
        }
    }

    Write-Output "stage$stage OK notices=$($case.Notices) driver=$($candidates -join ',') snapshot=$($case.Snapshot) override=$checksum"
}
'Palbox four-launch retained evidence OK (4 stages)'
