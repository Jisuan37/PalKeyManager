[CmdletBinding()]
param([string]$Proof, [switch]$LegacyR4)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
. (Join-Path $PSScriptRoot 'AutoPick.Common.ps1')
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Proof) { $LegacyR4 = $true; $Proof = Join-Path $root 'proof\dsh-autopick052-r4' }
$Proof = (Resolve-Path -LiteralPath $Proof).Path

$restoreArtifacts = Assert-RestoreArtifacts -ProofDir $Proof -Label 'AutoPick2'
Assert-PackageEvidence -Proof $Proof -Summary $restoreArtifacts.Summary -Suite AutoPick2 -LegacyR4:$LegacyR4
if (!$LegacyR4) {
    $fixture = [regex]::Matches($restoreArtifacts.Summary, '(?m)^Shared-key control fixture: DirectOther sha256=([A-F0-9]{64})\r?$')
    if ($fixture.Count -ne 1 -or $fixture[0].Groups[1].Value -cne $sharedFixtureHash) { throw 'Missing or incorrect shared fixture identity' }
}
$expected = @(Get-AutoPickCases -LegacyR4:$LegacyR4)
$expectedConfig = 'inherit'
for ($stage = 0; $stage -le 3; $stage++) {
    $case = $expected[$stage]
    $checked = Assert-AutoPickStage -Directory (Join-Path $Proof "stage$stage") -Stage $stage -Case $case `
        -ExpectedConfig $expectedConfig -LegacyR4:$LegacyR4
    $expectedConfig = $checked.Checksum
    $cdo = $checked.Cdo
    Write-Output "stage$stage OK counts=$($case.Counts -join ',') cdo=$($cdo.Expected -join ',') samples=$($cdo.Samples) snapshot=$($case.Snapshot -join ',')"
}
'AutoPick2 four-launch retained evidence OK (4 stages)'
