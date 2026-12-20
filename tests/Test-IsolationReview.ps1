# Regression checks for the isolation harness, fixture dialog guards and
# retained-evidence verifiers. Run by CTest and manually; starts no game.
[CmdletBinding()]
param(
    [string]$Root = '',
    [string]$Logic = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Isolation.Common.ps1')
if (!$Root) { $Root = Get-IsolationRepoRoot -TestsDirectory $PSScriptRoot }
$Root = (Resolve-Path -LiteralPath $Root).Path
if (!$Logic) { $Logic = Join-Path $Root 'build\tests\logic.exe' }
if (!(Test-Path -LiteralPath $Logic)) { throw "Missing logic runner $Logic" }

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("pkm-isolation-review-" + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tempRoot)
$script:checks = 0
function Pass([string]$Name) {
    $script:checks++
    Write-Output "  ok $Name"
}
function Throws([scriptblock]$Action, [string]$Name) {
    $failed = $false
    try { & $Action | Out-Null } catch { $failed = $true }
    if (!$failed) { throw "Expected rejection: $Name" }
    Pass $Name
}
function Edit-Text([string]$Path, [string]$Pattern, [string]$Replacement) {
    $before = [IO.File]::ReadAllText($Path)
    $after = $before -creplace $Pattern, $Replacement
    if ($after -ceq $before) { throw "Probe did not change $Path ($Pattern)" }
    [IO.File]::WriteAllText($Path, $after)
}
function Remove-TrailingLf([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 2 -or $bytes[$bytes.Length - 1] -ne 10) { throw "No trailing LF in $Path" }
    [IO.File]::WriteAllBytes($Path, $bytes[0..($bytes.Length - 2)])
}
function Shift-UeLineTime([string]$Path, [string]$LinePattern, [double]$DeltaSeconds) {
    $text = [IO.File]::ReadAllText($Path)
    $m = [regex]::Match($text, $LinePattern)
    if (!$m.Success) { throw "UE line pattern not found in $Path" }
    $whole = $m.Value
    $t = [datetime]::ParseExact($whole.Substring(1, 23), 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
    $moved = $t.AddSeconds($DeltaSeconds)
    $newWhole = '[' + $moved.ToString('yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture) + $whole.Substring(24)
    $changed = $text.Substring(0, $m.Index) + $newWhole + $text.Substring($m.Index + $m.Length)
    [IO.File]::WriteAllText($Path, $changed)
}

try {
    # --- Shared path / lock / restore helpers -----------------------------
    Write-Output 'common helper guards:'
    $anchor = Join-Path $tempRoot 'anchor'
    [void][IO.Directory]::CreateDirectory((Join-Path $anchor 'work\lab'))
    $external = Join-Path $tempRoot 'external'
    [void][IO.Directory]::CreateDirectory($external)
    Set-Content -LiteralPath (Join-Path $external 'secret.txt') -Value 'keep'
    if ((Assert-PathChainSafe -Path (Join-Path $anchor 'work\lab\file.txt') -Anchor $anchor) -notlike '*file.txt') { throw 'normal safe path' }
    Pass 'normal path accepted'
    $junction = Join-Path $anchor 'profile-junction'
    [void](New-Item -ItemType Junction -Path $junction -Target $external)
    Throws { Assert-PathChainSafe -Path (Join-Path $junction 'secret.txt') -Anchor $anchor } 'junction component rejected'
    $nested = Join-Path $anchor 'work\lab\profile'
    [void][IO.Directory]::CreateDirectory($nested)
    [void](New-Item -ItemType Junction -Path (Join-Path $nested 'link') -Target $external)
    Throws { Assert-TreeHasNoReparse $nested } 'nested junction rejected before recursive operations'
    $lock = Enter-LabLock -Work (Join-Path $anchor 'work') -Root $anchor -Tag 'holder1'
    Throws { Enter-LabLock -Work (Join-Path $anchor 'work') -Root $anchor -Tag 'holder2' } 'exclusive lab lock rejects second holder'
    Exit-LabLock $lock
    $lock = Enter-LabLock -Work (Join-Path $anchor 'work') -Root $anchor -Tag 'holder3'
    if (!$lock.Stream.CanWrite) { throw 'relock failed' }
    Exit-LabLock $lock
    Pass 'lab lock released and reacquirable'
    $fakeExe = Join-Path $tempRoot 'PalworldFake.exe'
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\PING.EXE') -Destination $fakeExe -Force
    $fakeProc = Start-Process -FilePath $fakeExe -ArgumentList @('127.0.0.1', '-n', '30') -WindowStyle Hidden -PassThru
    try {
        Start-Sleep -Milliseconds 300
        Throws { Assert-NoGameProcesses -Phase 'unit test' } 'competing Palworld* process rejects new round before launch'
    } finally {
        if ($fakeProc -and !$fakeProc.HasExited) { Stop-Process -Id $fakeProc.Id -Force -ErrorAction SilentlyContinue }
    }

    $backup = Join-Path $anchor 'backup'
    [void][IO.Directory]::CreateDirectory($backup)
    Set-Content -LiteralPath (Join-Path $backup 'f.txt') -Value 'original'
    $target = Join-Path $anchor 'target'
    [void][IO.Directory]::CreateDirectory($target)
    Set-Content -LiteralPath (Join-Path $target 'f.txt') -Value 'modified'
    Restore-DirectoryExact -Backup $backup -Target $target -Anchor $anchor
    if ((Get-Content -LiteralPath (Join-Path $target 'f.txt') -Raw).Trim() -ne 'original') { throw 'restore dir content' }
    Throws { Restore-DirectoryExact -Backup (Join-Path $anchor 'missing') -Target $target -Anchor $anchor } 'restore rejects missing backup and keeps target'
    if ((Get-Content -LiteralPath (Join-Path $target 'f.txt') -Raw).Trim() -ne 'original') { throw 'restore failure changed target' }
    $fileTarget = Join-Path $target 'file.txt'
    Set-Content -LiteralPath $fileTarget -Value 'changed'
    $fileBackup = Join-Path $anchor 'file-backup.txt'
    Set-Content -LiteralPath $fileBackup -Value 'original'
    Restore-FileExact -Backup $fileBackup -Target $fileTarget -Anchor $anchor
    if ((Get-Content -LiteralPath $fileTarget -Raw).Trim() -ne 'original') { throw 'restore file content' }
    Throws { Restore-FileExact -Backup (Join-Path $anchor 'missing.txt') -Target $fileTarget -Anchor $anchor } 'restore rejects missing file backup'
    [void][IO.Directory]::CreateDirectory((Join-Path $anchor 'LocalSessions\2026-12-15\work\lab'))
    Throws { Resolve-VerifiedLab -Root $anchor -Lab 'LocalSessions\2026-12-15\work\lab' } 'explicit -Lab date outside verified dates rejected'
    Throws { Resolve-VerifiedLab -Root $anchor -Lab 'LocalSessions\2026-12-18\work\lab' } 'explicit -Lab second unverified date rejected'
    # Clean junction links before recursive temp cleanup.
    [IO.Directory]::Delete((Join-Path $nested 'link'))
    [IO.Directory]::Delete($junction)
    if ((Get-Content -LiteralPath (Join-Path $external 'secret.txt') -Raw).Trim() -ne 'keep') { throw 'external junction target modified' }

    # Protected manifest must include .pkm, .exe and .ps1 explicitly.
    $fakeSaved = Join-Path $tempRoot 'fakesaved'
    $fakeGame = Join-Path $tempRoot 'fakegame'
    $fakeMod = Join-Path $fakeGame 'Mods\NativeMods\UE4SS\Mods\PalKeyManager'
    [void][IO.Directory]::CreateDirectory((Join-Path $fakeSaved 'Config'))
    [void][IO.Directory]::CreateDirectory($fakeMod)
    Set-Content -LiteralPath (Join-Path $fakeMod 'overrides.pkm') -Value 'x'
    Set-Content -LiteralPath (Join-Path $fakeMod 'PalKeyManager.exe') -Value 'x'
    Set-Content -LiteralPath (Join-Path $fakeMod 'Set-Keys.ps1') -Value 'x'
    Set-Content -LiteralPath (Join-Path $fakeMod 'Scripts.lua') -Value 'x'
    $protected = Get-IsolationProtectedState -RealSaved $fakeSaved -OriginGame $fakeGame -WorkshopDir (Join-Path $tempRoot 'noworkshop')
    foreach ($needle in @('overrides.pkm ', 'PalKeyManager.exe ', 'Set-Keys.ps1 ', 'Scripts.lua ')) {
        if (@($protected | Where-Object { $_ -like "*$needle*" }).Count -lt 1) { throw "Protected manifest misses $needle" }
    }
    Pass 'protected manifest covers overrides.pkm and full package extensions'
    $labMods = Join-Path $tempRoot 'fakeLab\game\Mods\NativeMods\UE4SS\Mods'
    [void][IO.Directory]::CreateDirectory("$labMods\PKMInspector")
    [void][IO.Directory]::CreateDirectory("$labMods\Other")
    Set-Content "$labMods\PKMInspector\main.lua" 'fixture'
    Set-Content "$labMods\Other\main.lua" 'original'
    Set-Content "$labMods\mods.txt" 'Other : 1'
    Set-Content "$fakeGame\Mods\sample.pak" 'resource'
    $guarded = Get-IsolationProtectedState $fakeSaved $fakeGame "$tempRoot\noworkshop" "$tempRoot\fakeLab"
    if ($guarded.Count -ne $protected.Count + 3 -or $guarded -match 'PKMInspector' -or
        !($guarded -match 'Other\\main.lua ') -or !($guarded -match 'mods.txt ') -or !($guarded -match 'sample.pak ')) {
        throw 'Incomplete lab or resource fingerprint coverage'
    }
    Pass 'lab third-party files, enabled list and production resources protected'

    # --- Shared exit validation: exit 0 and Event loop end are insufficient ----
    Write-Output 'exit/stability and runner write-boundary guards:'
    $dumpRoot = Join-Path $tempRoot 'dump-guard'
    $dumpDir = Join-Path $dumpRoot 'UE4SS'
    [void][IO.Directory]::CreateDirectory($dumpDir)
    $dumpLog = Join-Path $dumpRoot 'UE4SS.log'
    Set-Content -LiteralPath $dumpLog -Value '[2026-12-17 18:00:00.000] Event loop end'
    $oldDump = Join-Path $dumpDir 'crash_old.dmp'
    Set-Content -LiteralPath $oldDump -Value 'old'
    $dumpBaseline = Get-DumpManifest -DumpDir $dumpDir
    $cleanExit = Assert-ExitClean -RunLabel 'unit clean' -ExitCode 0 -DumpDir $dumpDir -DumpBaseline $dumpBaseline -UeLogPath $dumpLog
    if (!$cleanExit.Verified) { throw 'clean exit validation not verified' }
    Pass 'clean exit accepted with old untouched dump and Event loop end'
    $badLog = Join-Path $dumpRoot 'ambiguous.log'
    foreach ($extra in @('[second] Event loop end', '[Lua] [Lab2] error: failed')) {
        Set-Content -LiteralPath $badLog -Value @('[first] Event loop end', $extra)
        Throws { Assert-ExitClean -RunLabel 'bad log' -ExitCode 0 -DumpDir $dumpDir -DumpBaseline $dumpBaseline -UeLogPath $badLog } "reject $extra"
    }
    $newDump = Join-Path $dumpDir 'crash_new.dmp'
    Set-Content -LiteralPath $newDump -Value 'new'
    Throws { Assert-ExitClean -RunLabel 'unit new dump' -ExitCode 0 -DumpDir $dumpDir -DumpBaseline $dumpBaseline -UeLogPath $dumpLog } 'exit 0 and Event loop end with new dump rejected'
    if (!(Test-Path -LiteralPath $oldDump) -or !(Test-Path -LiteralPath $newDump)) { throw 'exit validation removed dump evidence' }
    Pass 'old and new dumps preserved after failed exit validation'
    $dumpDir2 = Join-Path $dumpRoot 'UE4SS-overwrite'
    [void][IO.Directory]::CreateDirectory($dumpDir2)
    $overwriteDump = Join-Path $dumpDir2 'crash_old.dmp'
    Set-Content -LiteralPath $overwriteDump -Value 'old'
    $overwriteBaseline = Get-DumpManifest -DumpDir $dumpDir2
    Set-Content -LiteralPath $overwriteDump -Value 'overwritten-longer'
    Throws { Assert-ExitClean -RunLabel 'unit overwrite' -ExitCode 0 -DumpDir $dumpDir2 -DumpBaseline $overwriteBaseline -UeLogPath $dumpLog } 'overwritten dump rejected'
    $dumpDir3 = Join-Path $dumpRoot 'UE4SS-removed-old'
    [void][IO.Directory]::CreateDirectory($dumpDir3)
    $removedOld = Join-Path $dumpDir3 'crash_old_removed.dmp'
    Set-Content -LiteralPath $removedOld -Value 'old'
    $removedBaseline = Get-DumpManifest -DumpDir $dumpDir3
    Remove-Item -LiteralPath $removedOld -Force
    Throws { Assert-ExitClean -RunLabel 'unit old dump removed' -ExitCode 0 -DumpDir $dumpDir3 -DumpBaseline $removedBaseline -UeLogPath $dumpLog } 'removed old dump rejected'
    $noEndLog = Join-Path $dumpRoot 'UE4SS-no-end.log'
    Set-Content -LiteralPath $noEndLog -Value '[2026-12-17 18:00:00.000] stopped'
    Throws { Assert-ExitClean -RunLabel 'unit no end' -ExitCode 0 -DumpDir $dumpDir2 -DumpBaseline (Get-DumpManifest -DumpDir $dumpDir2) -UeLogPath $noEndLog } 'missing Event loop end rejected'
    Throws { Assert-ExitClean -RunLabel 'unit exit code' -ExitCode 3 -DumpDir $dumpDir2 -DumpBaseline (Get-DumpManifest -DumpDir $dumpDir2) -UeLogPath $dumpLog } 'nonzero exit rejected'
    Throws { Assert-ExitClean -RunLabel 'unit missing dir' -ExitCode 0 -DumpDir (Join-Path $dumpRoot 'missing') -DumpBaseline @{} -UeLogPath $dumpLog } 'uninspectable dump directory rejected'

    # --- Mock AutoPick2 sample: read-only success and failure paths -----------
    $metricDir = Join-Path $tempRoot 'autopick-mock-good'
    $metricMods = Join-Path $metricDir 'Mods'
    $metricBase = Join-Path $metricMods 'AutoPick2'
    $metricScripts = Join-Path $metricBase 'Scripts'
    [void][IO.Directory]::CreateDirectory($metricScripts)
    $fixtureScripts = Join-Path $PSScriptRoot 'Mods\AutoPick2\Scripts'
    Copy-Item -LiteralPath (Join-Path $fixtureScripts 'main.lua') -Destination (Join-Path $metricScripts 'main.lua') -Force
    Copy-Item -LiteralPath (Join-Path $fixtureScripts 'config.lua') -Destination (Join-Path $metricScripts 'config.lua') -Force
    $metricModsTxt = Join-Path $metricMods 'mods.txt'
    Set-Content -LiteralPath $metricModsTxt -Value "PalKeyManager : 1`nAutoPick2 : 1`n" -NoNewline -Encoding ascii
    $metricState = {
        $files = @(
            (Join-Path $metricScripts 'main.lua'), (Join-Path $metricScripts 'config.lua'), $metricModsTxt
        )
        @($files | ForEach-Object { "$_ $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash) $([IO.File]::GetLastWriteTimeUtc($_).Ticks)" })
    }
    $beforeMetric = & $metricState
    $metricLocks = @()
    try {
        foreach ($file in @((Join-Path $metricScripts 'main.lua'), (Join-Path $metricScripts 'config.lua'), $metricModsTxt)) {
            $metricLocks += [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        }
        [void](Assert-AutoPickIsolationSample -Base $metricBase -ModsTxt $metricModsTxt -Anchor $tempRoot -Label 'mock good')
    } finally {
        foreach ($stream in $metricLocks) { if ($null -ne $stream) { $stream.Dispose() } }
    }
    if ((& $metricState) -join "`n" -ne ($beforeMetric -join "`n")) { throw 'read-only sample validation changed protected files' }
    Pass 'mock sample success path does not write protected target'
    function New-SampleMock([string]$Name, [string]$ModsValue, [scriptblock]$Mutate) {
        $dir = Join-Path $tempRoot $Name
        $mods = Join-Path $dir 'Mods'
        $base = Join-Path $mods 'AutoPick2'
        $scripts = Join-Path $base 'Scripts'
        [void][IO.Directory]::CreateDirectory($scripts)
        Copy-Item -LiteralPath (Join-Path $fixtureScripts 'main.lua') -Destination (Join-Path $scripts 'main.lua') -Force
        Copy-Item -LiteralPath (Join-Path $fixtureScripts 'config.lua') -Destination (Join-Path $scripts 'config.lua') -Force
        $modsTxt = Join-Path $mods 'mods.txt'
        Set-Content -LiteralPath $modsTxt -Value $ModsValue -NoNewline -Encoding utf8
        if ($Mutate) { & $Mutate $base $scripts $modsTxt }
        return @{ Base = $base; ModsTxt = $modsTxt; Scripts = $scripts; Mods = $mods }
    }
    foreach ($case in @(
        @{ Name = 'autopick-mock-disabled'; Value = "PalKeyManager : 1`nAutoPick2 : 0`n"; Code = 'not uniquely enabled|mods.txt entry' },
        @{ Name = 'autopick-mock-conflict'; Value = "AutoPick2 : 1`nAutoPick2 : 1`n"; Code = 'mods.txt entry' },
        @{ Name = 'autopick-mock-extra'; Value = "AutoPick2 : 1`n"; Code = 'mods.txt entry' }
    )) {
        $mock = New-SampleMock $case.Name $case.Value $null
        if ($case.Name -eq 'autopick-mock-extra') {
            Set-Content -LiteralPath $mock.ModsTxt -Value "AutoPick2 : 1`nAutoPick2 : 0`n" -NoNewline -Encoding utf8
        }
        $mockBefore = @(
            (Join-Path $mock.Scripts 'main.lua'), (Join-Path $mock.Scripts 'config.lua'), $mock.ModsTxt
        ) | ForEach-Object { "$_ $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash) $([IO.File]::GetLastWriteTimeUtc($_).Ticks)" }
        $mockLocks = @()
        try {
            foreach ($file in @((Join-Path $mock.Scripts 'main.lua'), (Join-Path $mock.Scripts 'config.lua'), $mock.ModsTxt)) {
                $mockLocks += [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
            }
            $message = ''
            $rejected = $false
            try { [void](Assert-AutoPickIsolationSample -Base $mock.Base -ModsTxt $mock.ModsTxt -Anchor $tempRoot -Label $case.Name) }
            catch { $rejected = $true; $message = $_.Exception.Message }
            if (!$rejected -or $message -notmatch $case.Code) { throw "mock sample failure path wrong: $message" }
        } finally {
            foreach ($stream in $mockLocks) { if ($null -ne $stream) { $stream.Dispose() } }
        }
        $mockAfter = @(
            (Join-Path $mock.Scripts 'main.lua'), (Join-Path $mock.Scripts 'config.lua'), $mock.ModsTxt
        ) | ForEach-Object { "$_ $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash) $([IO.File]::GetLastWriteTimeUtc($_).Ticks)" }
        if (($mockAfter -join "`n") -ne ($mockBefore -join "`n")) { throw "mock sample failure path changed protected target ($($case.Name))" }
        Pass "mock sample failure path rejected without writes: $($case.Name)"
    }
    $wrongMock = New-SampleMock 'autopick-mock-wrong-hash' "AutoPick2 : 1`n" { param($b, $s, $m) Add-Content -LiteralPath (Join-Path $s 'config.lua') -Value '-- changed' }
    $wrongMessage = ''
    $wrongRejected = $false
    try { [void](Assert-AutoPickIsolationSample -Base $wrongMock.Base -ModsTxt $wrongMock.ModsTxt -Anchor $tempRoot -Label 'wrong hash') }
    catch { $wrongRejected = $true; $wrongMessage = $_.Exception.Message }
    if (!$wrongRejected -or $wrongMessage -notmatch 'hash mismatch') { throw "wrong hash sample not rejected: $wrongMessage" }
    Pass 'mock sample wrong fingerprint rejected'
    foreach ($runnerFile in @('Invoke-AutoPick2Isolation.ps1', 'Invoke-AutoPick2WithoutPKM.ps1')) {
        $runnerText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $runnerFile))
        foreach ($forbidden in @('Copy-AutoPickFromOrigin', 'Enable-AutoPickInLabModsTxt', 'nopkm-modstxt',
            'Remove-TreeSafe -Path $autopick', 'WriteAllBytes $modsTxt', 'Copy-Item -LiteralPath $originMain',
            'Restore-FileExact -Backup $modsTxtBackup')) {
            if ($runnerText.Contains($forbidden)) { throw "$runnerFile retains forbidden third-party write path: $forbidden" }
        }
    }
    Pass 'runners have no third-party copy/enable/delete/restore paths'

    # --- Lua fixture dialog guard (extract titleReady from each fixture) ---
    Write-Output 'Lua fixture dialog guards:'
    $fixtures = @(
        @{ File = 'palbox-launch.lua'; Name = 'palbox' },
        @{ File = 'palscouter-launch.lua'; Name = 'palscouter' },
        @{ File = 'ring-launch.lua'; Name = 'ring' },
        @{ File = 'autopick-launch.lua'; Name = 'autopick' }
    )
    foreach ($fixture in $fixtures) {
        $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $fixture.File))
        $a = $source.IndexOf('local titleChecks=0')
        $b = $source.IndexOf('local worldChecks=0')
        if ($a -lt 0 -or $b -le $a) { throw "Cannot locate titleReady region in $($fixture.File)" }
        $region = $source.Substring($a, $b - $a)
        $knownText = ([string]::new([char[]]@(
            0x7F51,0x7EDC,0x9519,0x8BEF,0x53D1,0x751F,0x3002,0x5F53,0x524D,0x65E0,0x6CD5,0x4F7F,0x7528,0x591A,0x4EBA,0x6E38,0x73A9,0x529F,0x80FD,0x3002,
            0x43,0x6F,0x6E,0x6E,0x65,0x63,0x74,0x4C,0x6F,0x67,0x69,0x6E,0x4E,0x6F,0x45,0x41,0x53,0x28,0x30,0x29,0x20,0x66,0x61,0x69,0x6C,0x65,0x64
        )) + " due to the platform OSS giving an empty auth token")
        $escaped = $knownText.Replace('\', '\\').Replace('"', '\"')
        $expectKnownOk = 1
        $mock = @"
local function log(s) print("[stub] "..tostring(s)) end
local function valid(o) return o~=nil end
local function name(o) local ok,s=pcall(function() return o:GetFName():ToString() end) if ok then return s end return "MockWidget" end
local dismissedLoginDialogs=0
local state={map="World /Game/Pal/Maps/MainWorld_5/PL_MainWorld5.PL_MainWorld5", dialogs={}, titleMenu=false}
local function peekState() return {}, state.map end
local function FindAllOf(kind)
    if kind=="WBP_PalDialog_C" then return state.dialogs end
    if kind=="WBP_TitleMenu_C" then
        if state.titleMenu then return {{IsVisible=function() return true end,GetOwningPlayer=function() return {} end}} end
        return {}
    end
    return {}
end
$region
local function dialogUnknown()
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, hits=0 }
end
local function dialogKnownMethod()
    local text={ToString=function() return "$escaped" end}
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end, hits=0 }
end
local function dialogKnownParameter()
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, Parameter={Message="$escaped"}, hits=0 }
end
local function dialogQuestion()
    local text={ToString=function() return "Enable multiplayer features?" end}
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end, hits=0 }
end
local function dialogQuestionMarker()
    local text={ToString=function() return "Enable multiplayer features? ConnectLoginNoEAS" end}
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end, hits=0 }
end
local function dialogChoiceKnown()
    local text={ToString=function() return "$escaped" end}
    local visible=function() return true end
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end,
        WBP_CommonPopupWindow={WBP_CommonButton_L={IsVisible=visible},WBP_CommonButton_R={IsVisible=visible}}, hits=0 }
end
local function dialogChoiceKnownOk()
    local text={ToString=function() return "$escaped" end}
    local visible=function() return true end
    local function button(label)
        return {IsVisible=visible, Text_Main={GetText=function() return {ToString=function() return label end} end}}
    end
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end,
        WBP_CommonPopupWindow={WBP_CommonButton_L=button("OK"),WBP_CommonButton_R=button("否")}, hits=0 }
end
local function dialogChoiceOkYes()
    local text={ToString=function() return "$escaped" end}
    local visible=function() return true end
    local function button(label)
        return {IsVisible=visible, Text_Main={GetText=function() return {ToString=function() return label end} end}}
    end
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end,
        WBP_CommonPopupWindow={WBP_CommonButton_L=button("OK"),WBP_CommonButton_R=button("Yes")}, hits=0 }
end
local function dialogChoiceExtraText()
    local text={ToString=function() return "$escaped Enable additional changes now." end}
    local visible=function() return true end
    local function button(label)
        return {IsVisible=visible, Text_Main={GetText=function() return {ToString=function() return label end} end}}
    end
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end,
        WBP_CommonPopupWindow={WBP_CommonButton_L=button("OK"),WBP_CommonButton_R=button("否")}, hits=0 }
end
local function dialogChoiceMarkerExtra()
    local text={ToString=function() return "ConnectLoginNoEAS(0) failed. Enable additional changes now." end}
    local visible=function() return true end
    local function button(label)
        return {IsVisible=visible, Text_Main={GetText=function() return {ToString=function() return label end} end}}
    end
    return { IsVisible=function() return true end, OnShortcutConfirm=function(self) self.hits=(self.hits or 0)+1 end, GetMainText=function() return text end,
        WBP_CommonPopupWindow={WBP_CommonButton_L=button("OK"),WBP_CommonButton_R=button("Yes")}, hits=0 }
end
local function run(map,dialogs,titleMenu)
    state.map=map; state.dialogs=dialogs; state.titleMenu=titleMenu or false
    local ok,err=pcall(titleReady)
    return ok,err
end
local login="World /Game/Pal/Maps/Login/PL_Login.PL_Login"
local main="World /Game/Pal/Maps/MainWorld_5/PL_MainWorld5.PL_MainWorld5"
local title="World /Game/Pal/Maps/Title/PL_Title.PL_Title"
local d
d=dialogUnknown(); local ok,ret=run(main,{d}); assert(ok and ret==false and d.hits==0,"main unknown confirmed")
d=dialogKnownMethod(); ok,ret=run(main,{d}); assert(ok and ret==false and d.hits==0,"main known-text confirmed")
d=dialogKnownMethod(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login known without readable buttons confirmed")
d=dialogKnownParameter(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login known parameter without buttons confirmed")
d=dialogUnknown(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login unknown confirmed")
d=dialogQuestion(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login multi-features question confirmed")
d=dialogQuestionMarker(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login question with marker confirmed")
d=dialogChoiceKnown(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login two-button choice confirmed")
d=dialogChoiceKnownOk(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==$expectKnownOk,"login two-button OK dialog policy")
d=dialogChoiceOkYes(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login right Yes not confirmed")
d=dialogChoiceExtraText(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login extra statement not confirmed")
d=dialogChoiceMarkerExtra(); ok,ret=run(login,{d}); assert(ok and ret==false and d.hits==0,"login marker extra statement not confirmed")
local known=dialogChoiceKnownOk(); local unknown=dialogUnknown()
ok,ret=run(login,{known,unknown}); assert(ok and ret==false and known.hits==1 and unknown.hits==0,"mixed dialogs")
d=dialogUnknown(); ok,ret=run(title,{d},true); assert(ok and ret==false and d.hits==0,"title unknown confirmed")
ok,ret=run(title,{},true); assert(ok and ret==true,"clean title not ready")
print("LUA_MOCKS_OK $($fixture.Name)")
"@
        $mockPath = Join-Path $tempRoot ("mock-" + $fixture.Name + ".lua")
        [IO.File]::WriteAllText($mockPath, $mock, (New-Object Text.UTF8Encoding($false)))
        $output = & $Logic $mockPath 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0 -or !$output.Contains("LUA_MOCKS_OK $($fixture.Name)")) {
            throw "Lua mock test failed for $($fixture.File): $output"
        }
        if ($output -notmatch 'Login') {
            # Diagnostics should mention the map/dialog state; basic log presence is enough here.
        }
        Pass "$($fixture.Name) titleReady mock scenarios"
    }

    # --- Proof verifier counterexamples -----------------------------------
    $sets = [ordered]@{
        Palbox = @{ Dir = 'dsh-palbox052-r4'; Verify = 'Verify-PalboxIsolation.ps1'; Other = 'dsh-ring052-r4' }
        PalScouter = @{ Dir = 'dsh-palpanel052-r4'; Verify = 'Verify-PalScouterIsolation.ps1'; Other = 'dsh-ring052-r4' }
        Ring = @{ Dir = 'dsh-ring052-r4'; Verify = 'Verify-RingIsolation.ps1'; Other = 'dsh-palbox052-r4' }
        AutoPick = @{ Dir = 'dsh-autopick052-r4'; Verify = 'Verify-AutoPick2Isolation.ps1'; Other = 'dsh-palbox052-r4' }
    }
    Write-Output 'proof verifier counterexamples:'
    function Invoke-VerifyExpect([string]$VerifyScript, [string]$ProofDir, [bool]$Accept, [switch]$Current) {
        $failed = $false
        $message = ''
        $output = ''
        $options = @{}
        if (!$Current) { $options.LegacyR4 = $true }
        try { $output = (& $VerifyScript -Proof $ProofDir @options 2>&1 | Out-String) } catch { $failed = $true; $message = $_.Exception.Message }
        if ($Accept -and $failed) { throw "Expected accept for $ProofDir but rejected: $message" }
        if (!$Accept -and !$failed) { throw "Expected rejection for $ProofDir but accepted: $output" }
        return $message
    }
    $negativeRoot = Join-Path $tempRoot 'negative'
    [void][IO.Directory]::CreateDirectory($negativeRoot)
    function New-Probe([string]$BaseProof, [string]$Name) {
        $dest = Join-Path $negativeRoot $Name
        if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
        Copy-Item -LiteralPath $BaseProof -Destination $dest -Recurse -Force
        return $dest
    }
    function Check-Probe([string]$VerifyScript, [string]$BaseProof, [string]$Name, [scriptblock]$Mutate, [switch]$Current) {
        $trial = New-Probe $BaseProof $Name
        & $Mutate $trial
        Invoke-VerifyExpect $VerifyScript $trial $false -Current:$Current | Out-Null
        Pass "reject $Name"
    }
    foreach ($key in $sets.Keys) {
        $info = $sets[$key]
        $baseProof = Join-Path $Root ("proof\" + $info.Dir)
        if (!(Test-Path -LiteralPath $baseProof)) {
            throw "Missing required proof proof\$($info.Dir); include it or adjust the regression contract explicitly"
        }
        $verify = Join-Path $PSScriptRoot $info.Verify
        $otherProof = Join-Path $Root ("proof\" + $info.Other)
        Invoke-VerifyExpect $verify $baseProof $true | Out-Null
        Pass "$key baseline proof accepted"
        $prefix = switch ($key) { 'Palbox' { 'palbox' } 'PalScouter' { 'palpanel' } 'Ring' { 'ring' } 'AutoPick' { 'autopick' } }
        Check-Probe $verify $baseProof "$key-other-source-after-restore" { param($d) Copy-Item -LiteralPath (Join-Path $otherProof 'stage0\overrides.pkm') -Destination (Join-Path $d 'stage3\overrides.pkm') -Force }
        Check-Probe $verify $baseProof "$key-bad-startup-config" { param($d) Edit-Text (Join-Path $d 'stage1\session.log') 'config [0-9A-F]{64}' 'config invalid' }
        Check-Probe $verify $baseProof "$key-missing-ui-logs" { param($d) Edit-Text (Join-Path $d 'stage0\UE4SS.log') '(?m)^.*\[Lab2\].*(manager entered|saved caption=).*\r?\n' '' }
        Check-Probe $verify $baseProof "$key-missing-readback-native-rows" { param($d) Edit-Text (Join-Path $d 'stage0\UE4SS.log') '(?m)^.*\[PalKeyManager\] native rows=.*\r?\n' '' }
        Check-Probe $verify $baseProof "$key-missing-final-newline" { param($d) Remove-TrailingLf (Join-Path $d 'stage3\overrides.pkm') }
        Check-Probe $verify $baseProof "$key-missing-driver-stage2" { param($d) Remove-Item -LiteralPath (Join-Path $d 'stage2\driver.txt') -Force }
        Check-Probe $verify $baseProof "$key-incomplete-driver" { param($d) Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) complete\r?$' '$1 incomple' }
        Check-Probe $verify $baseProof "$key-wrong-key" {
            param($d)
            if ($key -eq 'AutoPick') {
                Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 )\d+( 2 \d+\r?)$' '${1}250${2}'
            } else {
                Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 )\d+( 0 \d+\r?)$' '${1}250${2}'
            }
        }
        Check-Probe $verify $baseProof "$key-wrong-candidate-count" {
            param($d)
            if ($key -eq 'PalScouter') {
                Edit-Text (Join-Path $d 'stage2\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 5 125 0 )0(\r?)$' '${1}7${2}'
            } elseif ($key -eq 'Palbox') {
                Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 75 0 )1(\r?)$' '${1}2${2}'
            } elseif ($key -eq 'AutoPick') {
                Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 76 2 )1(\r?)$' '${1}2${2}'
            } else {
                Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 53 0 )1(\r?)$' '${1}2${2}'
            }
        }
        Check-Probe $verify $baseProof "$key-missing-eventloop-end" { param($d) Edit-Text (Join-Path $d 'stage0\UE4SS.log') '(?m)^.*Event loop end\r?\n' '' }
        Check-Probe $verify $baseProof "$key-post-restore-failed" {
            param($d)
            Edit-Text (Join-Path $d 'post-restore.txt') 'restore=verified' 'restore=failed'
            Edit-Text (Join-Path $d 'post-restore.txt') 'protected_after=\d+' 'protected_after=446'
        }
        Check-Probe $verify $baseProof "$key-post-restore-missing" { param($d) Remove-Item -LiteralPath (Join-Path $d 'post-restore.txt') -Force }
        Check-Probe $verify $baseProof "$key-post-restore-count-mismatch" { param($d) Edit-Text (Join-Path $d 'post-restore.txt') 'protected_after=\d+' 'protected_after=466' }
        Check-Probe $verify $baseProof "$key-summary-appended-restore-failed" { param($d) Edit-Text (Join-Path $d 'summary.txt') '(?s)\z' "`r`nRESTORE FAILED: simulated`r`n" }
        Check-Probe $verify $baseProof "$key-summary-trailing-content" { param($d) Edit-Text (Join-Path $d 'summary.txt') '(?s)\z' "`r`ntrailing`r`n" }
    }
    $palboxProof = Join-Path $Root 'proof\dsh-palbox052-r4'
    if (!(Test-Path -LiteralPath $palboxProof)) { $palboxProof = $null }
    $palboxVerify = Join-Path $PSScriptRoot 'Verify-PalboxIsolation.ps1'
    if ($palboxProof) {
    Check-Probe $palboxVerify $palboxProof 'Palbox-notices-both-before-L' {
        param($d)
        $ue = Join-Path $d 'stage0\UE4SS.log'
        $text = [IO.File]::ReadAllText($ue)
        $m = [regex]::Matches($text, '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[Lab2\] local notice 2\r?$')
        if ($m.Count -ne 1) { throw 'notice 2 missing' }
        $first = [regex]::Match($text, '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[Lab2\] local notice 1\r?$')
        $t1 = [datetime]::ParseExact($first.Groups[1].Value, 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
        $t2 = $t1.AddMilliseconds(10).ToString('yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
        $idx = $text.IndexOf($m[0].Value)
        $newLine = $m[0].Value.Substring(0, 1) + $t2 + $m[0].Value.Substring(24)
        [IO.File]::WriteAllText($ue, $text.Substring(0, $idx) + $newLine + $text.Substring($idx + $m[0].Value.Length))
    }
    Check-Probe $palboxVerify $palboxProof 'Palbox-duplicate-notice' {
        param($d)
        $ue = Join-Path $d 'stage0\UE4SS.log'
        $text = [IO.File]::ReadAllText($ue)
        $m = [regex]::Match($text, '(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] local notice 1\r?\n')
        if (!$m.Success) { throw 'notice 1 missing' }
        [IO.File]::WriteAllText($ue, $text.Insert($m.Index, $m.Value))
    }
    }
    $scouterProof = Join-Path $Root 'proof\dsh-palpanel052-r4'
    if (!(Test-Path -LiteralPath $scouterProof)) { $scouterProof = $null }
    $scouterVerify = Join-Path $PSScriptRoot 'Verify-PalScouterIsolation.ps1'
    if ($scouterProof) {
    Check-Probe $scouterVerify $scouterProof 'PalScouter-action-before-first-key' {
        param($d)
        Shift-UeLineTime (Join-Path $d 'stage0\UE4SS.log') '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[PalScouter\] Nearby panel ON' -5
    }
    Check-Probe $scouterVerify $scouterProof 'PalScouter-duplicate-action' {
        param($d)
        $ue = Join-Path $d 'stage1\UE4SS.log'
        $text = [IO.File]::ReadAllText($ue)
        $m = [regex]::Match($text, '(?m)^\[[^\]]+\] \[Lua\] \[PalScouter\] Nearby panel ON\r?\n')
        if (!$m.Success) { throw 'ON line missing' }
        [IO.File]::WriteAllText($ue, $text.Insert($m.Index, $m.Value))
    }
    }
    $ringProof = Join-Path $Root 'proof\dsh-ring052-r4'
    if (!(Test-Path -LiteralPath $ringProof)) { $ringProof = $null }
    $ringVerify = Join-Path $PSScriptRoot 'Verify-RingIsolation.ps1'
    if ($ringProof) {
    Check-Probe $ringVerify $ringProof 'Ring-action-before-first-key' {
        param($d)
        Shift-UeLineTime (Join-Path $d 'stage0\UE4SS.log') '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[RingOfMercyToggle\] no Ring of Mercy found' -5
    }
    Check-Probe $ringVerify $ringProof 'Ring-action-wrong-key-window' {
        param($d)
        Shift-UeLineTime (Join-Path $d 'stage0\UE4SS.log') '(?m)^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3})\d*\] \[Lua\] \[RingOfMercyToggle\] no Ring of Mercy found' 2
    }
    Check-Probe $ringVerify $ringProof 'Ring-duplicate-action' {
        param($d)
        $ue = Join-Path $d 'stage0\UE4SS.log'
        $text = [IO.File]::ReadAllText($ue)
        $m = [regex]::Match($text, '(?m)^\[[^\]]+\] \[Lua\] \[RingOfMercyToggle\] no Ring of Mercy found\r?\n')
        if (!$m.Success) { throw 'Ring event line missing' }
        [IO.File]::WriteAllText($ue, $text.Insert($m.Index, $m.Value))
    }
    }
    $autopickProof = Join-Path $Root 'proof\dsh-autopick052-r4'
    if (!(Test-Path -LiteralPath $autopickProof)) { throw 'Missing required evidence proof\dsh-autopick052-r4' }
    $autopickVerify = Join-Path $PSScriptRoot 'Verify-AutoPick2Isolation.ps1'
    Check-Probe $autopickVerify $autopickProof 'AutoPick-cdo-final-range' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\UE4SS.log') '(?m)^(.*autopick cdo n=\d+ range=)5000( method=\w+ phase=final\r?)$' '${1}160${2}'
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-cdo-missing-final' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\UE4SS.log') '(?m)^.*\[Lab2\] autopick cdo .* phase=final\r?\n' ''
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-wrong-modifier' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\driver.txt') '(?m)^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} 1 76 )2( 1\r?)$' '${1}0${2}'
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-snapshot-mask' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\snapshot.tsv') '76\t262144\t1\tAutoPick2' "76`t0`t1`tAutoPick2"
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-session-missing-settings' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\session.log') '(?m)^\d+ settings AutoPick2 [0-9A-F]{64}\r?\n' ''
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-native-rows-64' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\UE4SS.log') 'native rows=65 game=38 zh-Hans' 'native rows=64 game=38 zh-Hans'
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-result-only-stage' {
        param($d)
        [IO.File]::WriteAllText((Join-Path $d 'stage0\autopick-result.txt'), "stage=0`n")
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-dismissed-999' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\autopick-result.txt') 'dismissed_login_dialogs=4' 'dismissed_login_dialogs=999'
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-snapshot-kind-0' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\snapshot.tsv') '76\t262144\t1\tAutoPick2' "76`t262144`t0`tAutoPick2"
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-settings-not-prefix' {
        param($d)
        Edit-Text (Join-Path $d 'stage0\session.log') '(?m)^(\d+) settings AutoPick2' '${1} not settings AutoPick2'
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-stage1-opposite-request' {
        param($d)
        Edit-Text (Join-Path $d 'stage1\UE4SS.log') '(?s)\z' "`r`n[2026-12-17 00:00:00.000] [Lua] [PalKeyManager] AutoPick2/ToggleAutoPick ALT+L -> OFF requested`r`n"
    }
    Check-Probe $autopickVerify $autopickProof 'AutoPick-stage2-empty-snapshot' {
        param($d)
        [IO.File]::WriteAllText((Join-Path $d 'stage2\snapshot.tsv'), '')
    }
    $zeroDialogProbe = New-Probe $autopickProof 'AutoPick-online-zero-dialogs'
    Edit-Text (Join-Path $zeroDialogProbe 'stage0\autopick-result.txt') 'dismissed_login_dialogs=4' 'dismissed_login_dialogs=0'
    Edit-Text (Join-Path $zeroDialogProbe 'stage0\UE4SS.log') '(?m)^.*dismissed known offline login dialog count=.*\r?\n' ''
    Invoke-VerifyExpect $autopickVerify $zeroDialogProbe $true | Out-Null
    Pass 'AutoPick verifier accepts online zero dismissed dialogs'
    # Exercise the real writers and readers in temporary directories. No game
    # process is started. The retained traces supply inputs, never a new pass.
    . (Join-Path $PSScriptRoot 'AutoPick.Common.ps1')
    $distDir = Join-Path $tempRoot 'mock-dist'
    $installed = Join-Path $tempRoot 'mock-installed'
    foreach ($file in Get-PackagePaths) {
        $path = Join-Path $distDir $file
        [void][IO.Directory]::CreateDirectory((Split-Path $path))
        [IO.File]::WriteAllText($path,"fixture $file")
    }
    $controlArgs = @{ Dist=$distDir; Installed=$installed; Anchor=$tempRoot }
    $baseline = @(Get-ControlPackage @controlArgs -Preflight)
    $controlArgs.Baseline = $baseline
    Copy-Item -LiteralPath $distDir -Destination $installed -Recurse
    $marker = Join-Path $installed 'enabled.txt'
    $disabled = "$marker.disabled"
    Throws { Get-ControlPackage @controlArgs -Disabled } 'enabled marker during disabled launch'
    Copy-Item -LiteralPath $marker -Destination $disabled
    Throws { Get-ControlPackage @controlArgs } 'ambiguous enabled and disabled markers'
    Remove-Item -LiteralPath $disabled
    Add-Content -LiteralPath $marker -Value 'wrong'
    Throws { Get-ControlPackage @controlArgs } 'deployed package differs from preflight'
    Copy-Item -LiteralPath (Join-Path $distDir 'enabled.txt') -Destination $marker -Force
    $loaded = @(Get-ControlPackage @controlArgs)
    $mockUe = Join-Path $tempRoot 'mock-ue'
    [void][IO.Directory]::CreateDirectory($mockUe)
    $mockLog = Join-Path $mockUe 'UE4SS.log'
    Set-Content -LiteralPath $mockLog -Value '[2026-12-17 12:00:00] Event loop end'
    function Write-TestExit([string]$Directory) {
        Copy-Item -LiteralPath (Join-Path $Directory 'UE4SS.log') -Destination $mockLog -Force
        Write-ExitEvidence -RunDir $Directory -Anchor $tempRoot -ExitCode 0 -DumpDir $mockUe -DumpBaseline (Get-DumpManifest $mockUe)
    }
    foreach ($n in 0,1,2) {
        if ($n) { [IO.File]::WriteAllText((Join-Path $mockUe "old$n.dmp"),'mock') }
        $dir = Join-Path $tempRoot "exit-$n"
        [void][IO.Directory]::CreateDirectory($dir)
        Copy-Item -LiteralPath $mockLog -Destination $dir
        Write-TestExit $dir
        $fields = Read-KeyValues (Join-Path $dir 'exit-validation.txt')
        if ($fields.dumps_before -cne (@((Get-DumpManifest $mockUe).Keys | Sort-Object) -join ',')) { throw 'Lost old dump names' }
        Pass "exit evidence round trip with $n retained dumps"
    }
    $failureDir = Join-Path $tempRoot 'failed-exit'
    [void][IO.Directory]::CreateDirectory($failureDir)
    Throws { Write-ExitEvidence -RunDir $failureDir -Anchor $tempRoot -ExitCode 1 -DumpDir $mockUe -DumpBaseline @{} } 'failed process exit'
    if ((Read-KeyValues (Join-Path $failureDir 'exit-validation.txt')).status -cne 'failed') { throw 'Failure not recorded' }

    function Set-TestPublication([string]$SessionPath,[string]$Snapshot) {
        $hash = (Get-FileHash -LiteralPath $Snapshot).Hash
        $count = [IO.File]::ReadAllLines($Snapshot).Count - 1
        Edit-Text $SessionPath '(?m)^\d+ snapshot rows=.*$' "1 snapshot rows=1 us=42`n2 snapshot rows=$count us=18 sha256=$hash"
    }
    $manifestLog = 'Fork package SHA-256 baseline:' + "`n  " + ($baseline -join "`n  ")
    $nopkmVerify = Join-Path $PSScriptRoot 'Verify-AutoPick2WithoutPKM.ps1'
    $nopkmProof = Join-Path $Root 'proof\dsh-autopick052-nopkm'
    if (!(Test-Path -LiteralPath $nopkmProof)) { throw 'Missing no-PKM historical evidence' }
    Throws { & $nopkmVerify -Proof $nopkmProof } 'old no-PKM proof without exit evidence'
    $control = Join-Path $tempRoot 'control-proof'
    [void][IO.Directory]::CreateDirectory($control)
    Write-PackageManifest -Directory $control -Anchor $tempRoot -Lines $baseline
    $body = "PKM2`nAutoPick2 $autoBindingHash ToggleAutoPick ALT+L F20 -`n"
    foreach ($run in 'with-pkm','without-pkm') {
        $dir = Join-Path $control $run
        [void][IO.Directory]::CreateDirectory($dir)
        $old = Join-Path $nopkmProof $run
        foreach ($name in 'driver.txt','UE4SS.log','autopick-result.txt','autopick-done.txt','session.log') {
            Copy-Item -LiteralPath (Join-Path $old $name) -Destination $dir
        }
        $snap = Join-Path $dir 'snapshot.tsv'
        if ($run -eq 'without-pkm') {
            Rename-Item -LiteralPath $marker -NewName 'enabled.txt.disabled'
            Throws { Get-ControlPackage @controlArgs } 'disabled marker in normal launch'
            $loaded = @(Get-ControlPackage @controlArgs -Disabled)
            $snap = Join-Path $dir 'snapshot-retained-unchanged.tsv'
        }
        Copy-Item -LiteralPath (Join-Path $old 'snapshot.tsv') -Destination $snap
        $sessionPath = Join-Path $dir 'session.log'
        Set-TestPublication $sessionPath $snap
        [IO.File]::WriteAllText((Join-Path $dir 'overrides.pkm'), (Get-ExpectedOverridesFile $body))
        Edit-Text $sessionPath ' config [A-F0-9]{64}' (" config " + (Get-Sha256Text $body))
        Write-PackageManifest -Directory $dir -Anchor $tempRoot -Lines $loaded -Expected $baseline
        Write-ControlSnapshotState -RunDir $dir -Anchor $tempRoot -Source $snap
        Write-TestExit $dir
    }
    Rename-Item -LiteralPath $disabled -NewName 'enabled.txt'
    [IO.File]::WriteAllText((Join-Path $control 'summary.txt'),(@(
        $manifestLog,
        'Exit validation with-pkm PASSED (exit_code=0, event_loop_end=1, new_or_changed_dumps=0)',
        'Exit validation without-pkm PASSED (exit_code=0, event_loop_end=1, new_or_changed_dumps=0)',
        'Restore verified: pre-existing AutoPick2 and mods.txt left untouched; protected files before=448 after=448 changes=0; driver_logs_left='
    ) -join "`n"))
    [IO.File]::WriteAllText((Join-Path $control 'post-restore.txt'),"restore=verified`nprotected_before=448`nprotected_after=448`n")
    Invoke-VerifyExpect $nopkmVerify $control $true -Current | Out-Null
    Pass 'with/without PKM preflight, deployment and verification round trip'
    Check-Probe $nopkmVerify $control 'NoPKM-config' {
        param($d)
        foreach ($run in 'with-pkm','without-pkm') { Edit-Text "$d\$run\session.log" ' config [A-F0-9]{64}' (' config '+('0'*64)) }
    } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-inconsistent-run' { param($d) Edit-Text "$d\without-pkm\snapshot-state.txt" 'run=without-pkm' 'run=with-pkm' } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-duplicate-file' {
        param($d)
        [IO.File]::WriteAllLines("$d\package.sha256",[string[]](@($baseline[0])*10))
    } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-bad-package' { param($d) Edit-Text "$d\with-pkm\package.sha256" ' [A-F0-9]{64}' (' '+('A'*64)) } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-new-dump' { param($d) Set-Content -LiteralPath "$d\without-pkm\crash_mock.dmp" -Value 'mock' } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-error' { param($d) Set-Content -LiteralPath "$d\without-pkm\autopick-error.txt" -Value 'mock' } -Current
    Check-Probe $nopkmVerify $control 'NoPKM-exit-failed' { param($d) Edit-Text "$d\without-pkm\exit-validation.txt" 'new_or_changed_dumps=0' 'new_or_changed_dumps=1' } -Current

    # Adapt copies of the four historical traces to the current writer contract.
    # Only these temporary copies contain simulated publications and callbacks.
    foreach ($key in $sets.Keys) {
        $info = $sets[$key]
        $verify = Join-Path $PSScriptRoot $info.Verify
        $original = Join-Path $Root ("proof\" + $info.Dir)
        $modern = New-Probe $original "$key-current"
        Throws { & $verify -Proof $modern } "$key new proof missing exit records"
        Check-Probe $verify $original "$key-legacy-failed-exit" { param($d) Set-Content "$d\stage1\exit-validation.txt" 'status=failed' }
        Check-Probe $verify $original "$key-legacy-new-dump" { param($d) Set-Content "$d\stage1\mock.dmp" 'mock' }
        $summaryPath = Join-Path $modern 'summary.txt'
        Edit-Text $summaryPath '(?m)^Fork package SHA-256 baseline:\r?\n(?:  \S+ [A-F0-9]{64}\r?\n){10}' ($manifestLog+"`n")
        Remove-Item -LiteralPath "$modern\package.sha256"
        Write-PackageManifest -Directory $modern -Anchor $tempRoot -Lines $baseline
        if ($key -eq 'AutoPick') {
            Edit-Text $summaryPath '\A' "Shared-key control fixture: DirectOther sha256=$sharedFixtureHash`n"
            $cases = @(Get-AutoPickCases)
            $plan = "$sharedFixtureHash Local_Flash=F13"
            foreach ($action in 'Alt','Shift','Plain') {
                $id = (Get-Sha256Text ('function() print("[DirectTest] Shared'+$action+'L\n") end')).Substring(0,32)
                $binding = @{Alt='ALT+L'; Shift='SHIFT+L'; Plain='L'}[$action]
                $plan += " Anon_$id=$binding"
            }
        }
        foreach ($stage in 0..3) {
            $dir = Join-Path $modern "stage$stage"
            $snap = Join-Path $dir 'snapshot.tsv'
            $sessionPath = Join-Path $dir 'session.log'
            Remove-Item -LiteralPath "$dir\package.sha256"
            Write-PackageManifest -Directory $dir -Anchor $tempRoot -Lines $baseline -Expected $baseline
            if ($key -eq 'AutoPick') {
                $body = $cases[$stage].Body
                [IO.File]::WriteAllText("$dir\overrides.pkm",(Get-ExpectedOverridesFile $body))
                if ($stage -in 1,2) {
                    Edit-Text $sessionPath ' config [A-F0-9]{64}' (" config "+(Get-Sha256Text $cases[$stage-1].Body))
                }
                Edit-Text $sessionPath '(?m)direct DirectOther .*' "direct DirectOther $plan"
                [IO.File]::AppendAllText($snap,"76`t262144`t1`tDirectOther`n76`t65536`t1`tDirectOther`n76`t0`t1`tDirectOther`n")
                $uePath = Join-Path $dir 'UE4SS.log'
                if ($stage -lt 3) { Edit-Text $uePath 'native rows=65' 'native rows=68' }
                $times = [IO.File]::ReadAllLines("$dir\driver.txt")
                foreach ($i in 1,9) {
                    $stamp = $times[$i].Substring(0,23)
                    $text = [IO.File]::ReadAllText($uePath)
                    $next = [regex]::Matches($text, '(?m)^\[(.{23})\d*\]') |
                        Where-Object { $_.Groups[1].Value -gt $stamp } | Select-Object -First 1
                    [IO.File]::WriteAllText($uePath, $text.Insert($next.Index,"[$stamp] [Lua] [DirectTest] SharedAltL`n"))
                }
            }
            Set-TestPublication $sessionPath $snap
            Write-TestExit $dir
        }
        Invoke-VerifyExpect $verify $modern $true -Current | Out-Null
        Pass "$key strict four-stage round trip"
        Check-Probe $verify $modern "$key-missing-exit" { param($d) Remove-Item -LiteralPath "$d\stage0\exit-validation.txt" } -Current
        Check-Probe $verify $modern "$key-failed-exit" { param($d) Edit-Text "$d\stage2\exit-validation.txt" 'status=verified' 'status=failed' } -Current
        Check-Probe $verify $modern "$key-changed-dump" { param($d) Edit-Text "$d\stage1\exit-validation.txt" 'dumps_after=' 'dumps_after=new.dmp,' } -Current
        Check-Probe $verify $modern "$key-stage-error" { param($d) Set-Content "$d\stage3\mock-error.txt" 'mock' } -Current
        if ($key -eq 'AutoPick') {
            Check-Probe $verify $modern 'AutoPick-old-hash' { param($d) Copy-Item "$original\stage0\overrides.pkm" "$d\stage0\overrides.pkm" -Force } -Current
            Check-Probe $verify $modern 'AutoPick-no-fixture' { param($d) Edit-Text "$d\summary.txt" '(?m)^Shared-key control fixture:.*' '' } -Current
            Check-Probe $verify $modern 'AutoPick-missing-registration' { param($d) Edit-Text "$d\stage3\snapshot.tsv" '76\t65536\t1\tDirectOther' "76`t0`t1`tDirectOther" } -Current
            Check-Probe $verify $modern 'AutoPick-stale-fingerprint' { param($d) Edit-Text "$d\stage0\snapshot.tsv" '45\t0\t1\tBPModLoaderMod' "46`t0`t1`tBPModLoaderMod" } -Current
            Check-Probe $verify $modern 'AutoPick-fixture-plan' { param($d) Edit-Text "$d\stage0\session.log" 'direct DirectOther [A-F0-9]{64}' ('direct DirectOther '+('1'*64)) } -Current
            Check-Probe $verify $modern 'AutoPick-missing-control' {
                param($d)
                Edit-Text "$d\stage2\snapshot.tsv" '76\t0\t1\tDirectOther\r?\n' ''
                $hash = (Get-FileHash -LiteralPath "$d\stage2\snapshot.tsv").Hash
                Edit-Text "$d\stage2\session.log" 'rows=66 us=18 sha256=[0-9A-F]{64}' "rows=65 us=18 sha256=$hash"
            } -Current
            Check-Probe $verify $modern 'AutoPick-invalid-refresh' { param($d) Add-Content "$d\stage0\session.log" '3 snapshot unavailable' } -Current
            Check-Probe $verify $modern 'AutoPick-shared-stale' { param($d) Edit-Text "$d\stage1\UE4SS.log" '(?m)^\[.*\](?= \[Lua\] \[DirectTest\] SharedAltL)' '[2020-01-01 00:00:00.000]' } -Current
            Check-Probe $verify $modern 'AutoPick-shared-wrong-window' {
                param($d)
                $stamp = [IO.File]::ReadAllLines("$d\stage0\driver.txt")[5].Substring(0,23)
                Edit-Text "$d\stage0\UE4SS.log" '(?m)^\[.*\](?= \[Lua\] \[DirectTest\] SharedAltL)' "[$stamp]"
            } -Current
            Check-Probe $verify $modern 'AutoPick-shared-duplicate' {
                param($d)
                Edit-Text "$d\stage2\UE4SS.log" '(?m)^.*SharedAltL\r?\n' '$0$0'
            } -Current
            Check-Probe $verify $modern 'AutoPick-shared-missing' { param($d) Edit-Text "$d\stage1\UE4SS.log" '(?m)^.*SharedAltL.*' '' } -Current
            Check-Probe $verify $modern 'AutoPick-shared-shift' { param($d) Edit-Text "$d\stage0\UE4SS.log" 'SharedAltL' 'SharedShiftL' } -Current
            Check-Probe $verify $modern 'AutoPick-readback-wrong-size' { param($d) Edit-Text "$d\stage2\UE4SS.log" 'native rows=68' 'native rows=65' } -Current
        }
    }
    if ($script:checks -lt 175) { throw "Expected at least 175 regression checks, ran $($script:checks)" }
    Write-Output "Isolation review regression checks OK ($($script:checks) checks, executed=$($script:checks), skipped=0)"
} finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
