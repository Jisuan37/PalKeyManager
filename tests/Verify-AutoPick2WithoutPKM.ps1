[CmdletBinding()]
param([string]$Proof)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
. (Join-Path $PSScriptRoot 'AutoPick.Common.ps1')
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Proof) { $Proof = Join-Path $root 'proof\dsh-autopick052-nopkm' }
$Proof = (Resolve-Path -LiteralPath $Proof).Path

$summary = [IO.File]::ReadAllText((Join-Path $Proof 'summary.txt'))
$post = [IO.File]::ReadAllText((Join-Path $Proof 'post-restore.txt'))
if ($summary -match 'RESTORE FAILED' -or $summary -match '(?m)^FAILED\s*:' -or $post -match 'RESTORE FAILED') {
    throw 'Without-PKM contradictory failure marker'
}
$exits = [regex]::Matches($summary, '(?m)^Exit validation (.*)\r?$')
if ($exits.Count -ne 2) { throw 'Without-PKM missing or duplicate exit validation summary line' }
foreach ($i in 0,1) {
    $run = @('with-pkm','without-pkm')[$i]
    if ($exits[$i].Groups[1].Value.TrimEnd("`r") -cne "$run PASSED (exit_code=0, event_loop_end=1, new_or_changed_dumps=0)") {
        throw "$run exit summary mismatch"
    }
}
if ($summary -match '(?m)^Run without PKM passed:' -or $summary -notmatch 'pre-existing AutoPick2 and mods\.txt left untouched') {
    throw 'Without-PKM summary retains old misleading write/exit wording'
}
$postValues = Read-KeyValues (Join-Path $Proof 'post-restore.txt')
if ($postValues.restore -cne 'verified') { throw 'Without-PKM restore not verified' }
$beforeCount = 0; $afterCount = 0
if (![int]::TryParse($postValues['protected_before'], [ref]$beforeCount) -or
    ![int]::TryParse($postValues['protected_after'], [ref]$afterCount) -or
    $beforeCount -ne $afterCount -or $beforeCount -lt 447) { throw 'Without-PKM protected counts invalid' }
$restore = [regex]::Matches($summary, '(?m)^Restore verified: .*protected files before=(\d+) after=\1 changes=0;')
if ($restore.Count -ne 1 -or [int]$restore[0].Groups[1].Value -ne $beforeCount) { throw 'Without-PKM restore count mismatch' }
Assert-PackageEvidence -Proof $Proof -Summary $summary -Suite WithoutPKM
$withDir = Join-Path $Proof 'with-pkm'
$withoutDir = Join-Path $Proof 'without-pkm'
Assert-ControlRun -Directory $withDir
Assert-ControlRun -Directory $withoutDir
foreach ($name in @('session.log','overrides.pkm','snapshot.tsv')) {
    $copy = if ($name -eq 'snapshot.tsv') { 'snapshot-retained-unchanged.tsv' } else { $name }
    if ((Get-FileHash -LiteralPath (Join-Path $withDir $name)).Hash -cne
        (Get-FileHash -LiteralPath (Join-Path $withoutDir $copy)).Hash) {
        throw "without-pkm retained $name changed"
    }
}
'Without-PKM two-run retained evidence OK (exit stability verified, retained snapshot distinguished)'
