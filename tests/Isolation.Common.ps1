# Shared isolation guards for the project-owned configuration isolation tests.
# Only used by tests; never shipped. All writes are checked against the verified
# project lab and reject reparse points (junctions/symlinks) at every level.
Set-StrictMode -Version 2.0

function Get-IsolationRepoRoot {
    param([string]$TestsDirectory)
    $root = (Resolve-Path -LiteralPath (Join-Path $TestsDirectory '..')).Path
    $leaf = Split-Path -Leaf $root
    if ($leaf -notin @('PalKeyManager', 'PalKeyManager-DSH')) { throw "Unexpected repository directory: $leaf" }
    if ((Resolve-Path -LiteralPath $TestsDirectory).Path -ine (Join-Path $root 'tests')) { throw 'Tests path guard' }
    foreach ($required in @('CMakeLists.txt', 'tools\Build.ps1', 'package\Scripts\main.lua', 'AGENTS.md')) {
        if (!(Test-Path -LiteralPath (Join-Path $root $required))) { throw "Missing repository file $required" }
    }
    if ((Get-Item -LiteralPath $root -Force).LinkType -or
        ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Repository root is a linked path: $root"
    }
    return $root
}

function Assert-NotReparse {
    param([string]$Path)
    if (!(Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Linked or reparse path rejected: $Path"
    }
}

function Assert-PathChainSafe {
    param([string]$Path, [string]$Anchor)
    $anchorFull = [IO.Path]::GetFullPath($Anchor).TrimEnd('\', '/')
    $full = [IO.Path]::GetFullPath($Path)
    if (!(Test-Path -LiteralPath $anchorFull -PathType Container)) { throw "Missing anchor directory $anchorFull" }
    Assert-NotReparse $anchorFull
    if ($full.TrimEnd('\', '/') -ieq $anchorFull) { return $anchorFull }
    if (!$full.StartsWith($anchorFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Path escapes anchor: $Path (anchor $anchorFull)"
    }
    $relative = $full.Substring($anchorFull.Length + 1)
    $current = $anchorFull
    foreach ($part in ($relative -split '[\\/]')) {
        if ($part -eq '') { continue }
        $current = Join-Path $current $part
        if ((Test-Path -LiteralPath $current) -or ([IO.File]::Exists($current)) -or ([IO.Directory]::Exists($current))) {
            Assert-NotReparse $current
        } else {
            break
        }
    }
    return $full
}

function Assert-TreeHasNoReparse {
    param([string]$Path)
    if (!([IO.File]::Exists($Path) -or [IO.Directory]::Exists($Path))) { return }
    Assert-NotReparse $Path
    $attributes = [IO.File]::GetAttributes($Path)
    if (($attributes -band [IO.FileAttributes]::Directory) -eq 0) { return }
    $stack = New-Object 'System.Collections.Generic.Stack[string]'
    $stack.Push($Path)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        foreach ($entry in [IO.Directory]::GetFileSystemEntries($dir)) {
            Assert-NotReparse $entry
            if (([IO.File]::GetAttributes($entry) -band [IO.FileAttributes]::Directory) -ne 0) {
                $stack.Push($entry)
            }
        }
    }
}

function Assert-SafeTarget {
    param([string]$Path, [string]$Anchor, [switch]$Tree)
    $full = Assert-PathChainSafe -Path $Path -Anchor $Anchor
    if ($Tree -and ([IO.Directory]::Exists($full))) { Assert-TreeHasNoReparse $full }
    return $full
}

function Resolve-VerifiedLab {
    param([string]$Root, [string]$Lab)
    $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    if (!$Lab) {
        $existing = @()
        foreach ($candidate in @('LocalSessions\2026-12-16\work\lab', 'LocalSessions\2026-12-17\work\lab')) {
            $candidateFull = [IO.Path]::GetFullPath((Join-Path $rootFull $candidate))
            if ([IO.Directory]::Exists($candidateFull)) { $existing += $candidate }
        }
        if ($existing.Count -ne 1) {
            throw 'Specify -Lab with one verified isolated directory under LocalSessions\<date>\work\lab'
        }
        $Lab = $existing[0]
    }
    $relative = $Lab -replace '/', '\'
    if ($relative -cnotmatch '^LocalSessions\\(2026-12-16|2026-12-17)\\work\\lab$') {
        throw 'Lab path must be LocalSessions\2026-12-16\work\lab or LocalSessions\2026-12-17\work\lab'
    }
    $full = Assert-PathChainSafe -Path (Join-Path $rootFull $relative) -Anchor $rootFull
    if ((Split-Path -Leaf $full) -cne 'lab') { throw 'Lab path leaf guard' }
    if (![IO.Directory]::Exists($full)) { throw "Missing isolated lab $full" }
    Assert-TreeHasNoReparse (Join-Path $full 'game\Mods\NativeMods\UE4SS\Mods\PKMInspector')
    return $full
}

function Get-IsolationProtectedState {
    param([string]$RealSaved, [string]$OriginGame, [string]$WorkshopDir, [string]$Lab)
    $items = New-Object 'System.Collections.Generic.List[string]'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $add = {
        param([string]$line)
        if ($seen.Add($line)) { $items.Add($line) }
    }
    foreach ($dir in @("$RealSaved\Config", "$OriginGame\Mods", "$OriginGame\Pal\Binaries\Win64\Palium", $WorkshopDir)) {
        if (![IO.Directory]::Exists($dir)) { continue }
        foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File) {
            if ($f.Extension -in '.ini', '.lua', '.json', '.txt', '.dll', '.state', '.pak', '.png', '.jpg') {
                & $add "$($f.FullName) $((Get-FileHash -LiteralPath $f.FullName).Hash)"
            }
        }
    }
    if ($Lab) {
        # Only our deployed package and two lab fixtures change between stages.
        $labMods = Join-Path $Lab 'game\Mods'
        Assert-TreeHasNoReparse $labMods
        foreach ($f in Get-ChildItem -LiteralPath $labMods -File -Recurse -Force -ErrorAction Stop) {
            $relative = $f.FullName.Substring($labMods.Length + 1)
            if ($relative -match '^NativeMods\\UE4SS\\Mods\\(PalKeyManager|PKMLab|PKMInspector)\\') { continue }
            if ($f.Extension -in '.log', '.dmp') { continue }
            & $add "$($f.FullName) $((Get-FileHash -LiteralPath $f.FullName -ErrorAction Stop).Hash)"
        }
    }
    $prod = Join-Path $OriginGame 'Mods\NativeMods\UE4SS\Mods\PalKeyManager'
    if ([IO.Directory]::Exists($prod)) {
        Assert-TreeHasNoReparse $prod
        foreach ($f in Get-ChildItem -LiteralPath $prod -Recurse -File -Force) {
            & $add "$($f.FullName) $((Get-FileHash -LiteralPath $f.FullName).Hash)"
        }
    }
    foreach ($name in @('overrides.pkm', 'language.txt', 'culture.txt')) {
        $path = Join-Path $prod $name
        if ([IO.File]::Exists($path)) {
            & $add "$path $((Get-FileHash -LiteralPath $path).Hash)"
        } else {
            & $add "$path absent"
        }
    }
    $saves = Join-Path $RealSaved 'SaveGames'
    if ([IO.Directory]::Exists($saves)) {
        foreach ($f in Get-ChildItem -LiteralPath $saves -Recurse -File) {
            & $add "$($f.FullName) $($f.Length) $($f.LastWriteTimeUtc.Ticks)"
        }
    }
    return @($items | Sort-Object)
}

function Enter-LabLock {
    param([string]$Work, [string]$Root, [string]$Tag)
    $workFull = Assert-PathChainSafe -Path $Work -Anchor $Root
    if (![IO.Directory]::Exists($workFull)) { throw "Missing work directory $workFull" }
    $lockPath = Assert-PathChainSafe -Path (Join-Path $workFull 'lab.lock') -Anchor $Root
    $stream = $null
    try {
        $stream = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    } catch {
        throw "Lab lock is held by another isolation run: $lockPath"
    }
    try {
        $text = "pid=$PID tag=$Tag time=$((Get-Date).ToString('o'))`n"
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
        $stream.SetLength(0)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
    } catch {
        $stream.Dispose()
        throw "Cannot write lab lock: $lockPath"
    }
    return @{ Path = $lockPath; Stream = $stream; Tag = $Tag }
}

function Assert-LabLockHeld {
    param([hashtable]$Lock)
    if ($null -eq $Lock -or $null -eq $Lock.Stream -or !$Lock.Stream.CanWrite) { throw 'Lab lock is not held' }
    if (!$Lock.Stream.SafeFileHandle.IsInvalid) {
        # FileShare.None means no other process can open this file while we hold it.
        return
    }
    throw 'Lab lock handle is invalid'
}

function Exit-LabLock {
    param([hashtable]$Lock)
    if ($null -eq $Lock) { return }
    if ($null -ne $Lock.Stream) {
        try { $Lock.Stream.Dispose() } catch { }
    }
    if ($Lock.Path -and (Test-Path -LiteralPath $Lock.Path)) {
        try { Remove-Item -LiteralPath $Lock.Path -Force -ErrorAction Stop } catch { }
    }
}

function Get-CompetingProcesses {
    $items = @(Get-Process -Name 'Palworld*', 'Pal-Win64*', 'PalKeyManager' -ErrorAction Ignore)
    return $items
}

function Assert-SteamAndSessionIdle {
    param([string]$Phase)
    if (@(Get-Process -Name steam -ErrorAction Ignore).Count -eq 0) { throw "Steam is not running ($Phase)" }
    $competing = @(Get-CompetingProcesses)
    if ($competing.Count -gt 0) {
        $names = ($competing | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ','
        throw "Competing game or manager process present ($Phase): $names"
    }
    $steamKey = Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction Ignore
    $running = if ($null -ne $steamKey -and $steamKey.PSObject.Properties.Name -contains 'RunningAppID') { $steamKey.RunningAppID } else { $null }
    if ($null -ne $running -and [int]$running -gt 0) {
        # Steam may take a moment to clear RunningAppID after a closed lab
        # process. Wait briefly; a real competing app remains and is rejected.
        for ($i = 0; $i -lt 30 -and $null -ne $running -and [int]$running -gt 0; $i++) {
            Start-Sleep -Milliseconds 500
            $steamKey = Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction Ignore
            $running = if ($null -ne $steamKey -and $steamKey.PSObject.Properties.Name -contains 'RunningAppID') { $steamKey.RunningAppID } else { $null }
            if (@(Get-CompetingProcesses).Count -gt 0) {
                $competing = @(Get-CompetingProcesses)
                $names = ($competing | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ','
                throw "Competing game or manager process present ($Phase): $names"
            }
        }
        if ($null -ne $running -and [int]$running -gt 0) { throw "Steam RunningAppID=$running ($Phase)" }
    }
}

function Assert-NoGameProcesses {
    param([string]$Phase)
    $competing = @(Get-CompetingProcesses)
    if ($competing.Count -gt 0) {
        $names = ($competing | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ','
        throw "Game process still present ($Phase): $names"
    }
}

function Test-NoReparseTreeSafe {
    param([string]$Path)
    try { Assert-TreeHasNoReparse $Path; return $true } catch { return $false }
}

function Copy-TreeSafe {
    param([string]$From, [string]$To, [string]$Anchor)
    $fromFull = Assert-PathChainSafe -Path $From -Anchor $Anchor
    if (![IO.Directory]::Exists($fromFull)) { throw "Missing source directory $fromFull" }
    Assert-TreeHasNoReparse $fromFull
    $toFull = Assert-PathChainSafe -Path $To -Anchor $Anchor
    if ([IO.File]::Exists($toFull)) { throw "Destination is a file: $toFull" }
    [void][IO.Directory]::CreateDirectory($toFull)
    Assert-TreeHasNoReparse $toFull
    foreach ($entry in Get-ChildItem -LiteralPath $fromFull -Force) {
        if ($entry.PSIsContainer) {
            Copy-TreeSafe -From $entry.FullName -To (Join-Path $toFull $entry.Name) -Anchor $Anchor
        } else {
            $dest = Assert-PathChainSafe -Path (Join-Path $toFull $entry.Name) -Anchor $Anchor
            Copy-Item -LiteralPath $entry.FullName -Destination $dest -Force
            if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $entry.FullName).Hash) {
                throw "Copy hash mismatch $($entry.FullName)"
            }
        }
    }
}

function Copy-DirectoryContentsSafe {
    param([string]$From, [string]$To, [string]$Anchor)
    $toFull = Assert-PathChainSafe -Path $To -Anchor $Anchor
    if ([IO.File]::Exists($toFull)) { throw "Destination is a file: $toFull" }
    [void][IO.Directory]::CreateDirectory($toFull)
    Assert-TreeHasNoReparse $toFull
    Copy-TreeSafe -From $From -To $toFull -Anchor $Anchor
}

function Remove-TreeSafe {
    param([string]$Path, [string]$Anchor)
    $full = Assert-PathChainSafe -Path $Path -Anchor $Anchor
    if (!(Test-Path -LiteralPath $full)) { return }
    Assert-TreeHasNoReparse $full
    Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction Stop
    if (Test-Path -LiteralPath $full) { throw "Failed to remove $full" }
}

function Get-PathManifest {
    param([string]$Path, [string]$Anchor)
    $full = Assert-PathChainSafe -Path $Path -Anchor $Anchor
    $result = New-Object 'System.Collections.Generic.List[string]'
    if ([IO.File]::Exists($full)) {
        $result.Add("$((Split-Path -Leaf $full)) $((Get-FileHash -LiteralPath $full).Hash)")
    } elseif ([IO.Directory]::Exists($full)) {
        Assert-TreeHasNoReparse $full
        $prefix = $full.TrimEnd('\', '/').Length + 1
        foreach ($f in Get-ChildItem -LiteralPath $full -Recurse -File -Force | Sort-Object FullName) {
            $rel = $f.FullName.Substring($prefix)
            $result.Add("$rel $((Get-FileHash -LiteralPath $f.FullName).Hash)")
        }
    } else {
        throw "Missing manifest path $full"
    }
    return @($result | Sort-Object)
}

function Compare-Manifest {
    param([string[]]$Expected, [string[]]$Actual, [string]$Label)
    $delta = @(Compare-Object -ReferenceObject @($Expected) -DifferenceObject @($Actual) -CaseSensitive)
    if ($delta.Count -gt 0) {
        $sample = ($delta | Select-Object -First 4 | ForEach-Object { $_.InputObject }) -join '; '
        throw "Manifest mismatch ($Label): $sample"
    }
}

function Restore-DirectoryExact {
    param([string]$Backup, [string]$Target, [string]$Anchor)
    $backupFull = Assert-PathChainSafe -Path $Backup -Anchor $Anchor
    $targetFull = Assert-PathChainSafe -Path $Target -Anchor $Anchor
    if (![IO.Directory]::Exists($backupFull)) { throw "Missing backup directory $backupFull" }
    Assert-TreeHasNoReparse $backupFull
    $manifest = Get-PathManifest -Path $backupFull -Anchor $Anchor
    Remove-TreeSafe -Path $targetFull -Anchor $Anchor
    Copy-TreeSafe -From $backupFull -To $targetFull -Anchor $Anchor
    Compare-Manifest -Expected $manifest -Actual (Get-PathManifest -Path $targetFull -Anchor $Anchor) -Label "restore $targetFull"
}

function Restore-FileExact {
    param([string]$Backup, [string]$Target, [string]$Anchor)
    $backupFull = Assert-PathChainSafe -Path $Backup -Anchor $Anchor
    $targetFull = Assert-PathChainSafe -Path $Target -Anchor $Anchor
    if (![IO.File]::Exists($backupFull)) { throw "Missing backup file $backupFull" }
    Assert-NotReparse $backupFull
    $expected = (Get-FileHash -LiteralPath $backupFull).Hash
    $targetParent = Split-Path -Parent $targetFull
    $targetParentFull = Assert-PathChainSafe -Path $targetParent -Anchor $Anchor
    if (![IO.Directory]::Exists($targetParentFull)) { throw "Missing target directory $targetParentFull" }
    if ([IO.Directory]::Exists($targetFull)) { throw "Target is a directory: $targetFull" }
    if ([IO.File]::Exists($targetFull)) { Assert-NotReparse $targetFull }
    Copy-Item -LiteralPath $backupFull -Destination $targetFull -Force
    if ((Get-FileHash -LiteralPath $targetFull).Hash -ne $expected) { throw "Restored file hash mismatch $targetFull" }
}

function Get-Sha256Text {
    param([string]$InputText)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($InputText)) } finally { $sha.Dispose() }
    return ([BitConverter]::ToString($hash) -replace '-', '')
}

function Get-AutoPickBindingHash {
    param([string]$MainHash, [string]$SettingsHash)
    return (Get-Sha256Text ($MainHash + ':' + $SettingsHash))
}

function Assert-SessionRecordUnique {
    param([string]$Text, [string]$Kind, [string]$Owner, [string]$Value = '', [string]$Label = 'session')
    $needle = "$Kind $Owner"
    $found = @()
    foreach ($raw in ($Text -split "`n")) {
        $line = $raw.TrimEnd("`r")
        if ($line.IndexOf($needle, [StringComparison]::Ordinal) -lt 0) { continue }
        if ($Kind -eq 'start') {
            if ($line -cnotmatch ('^\d+ start ' + [regex]::Escape($Owner) + '$')) {
                throw "$Label malformed $needle record: $line"
            }
            $found += 'start'
        } elseif ($Kind -eq 'settings') {
            if ($line -cnotmatch ('^\d+ settings ' + [regex]::Escape($Owner) + ' ([0-9A-F]{64})$')) {
                throw "$Label malformed $needle record: $line"
            }
            $found += $Matches[1]
        } elseif ($Kind -eq 'direct') {
            if ($line -cnotmatch ('^\d+ direct ' + [regex]::Escape($Owner) + ' ([A-F0-9]{64}) ([A-Za-z0-9_+= ]+)$')) {
                throw "$Label malformed $needle record: $line"
            }
            $found += ($Matches[1] + ' ' + $Matches[2])
        } else {
            throw "$Label unsupported record kind $Kind"
        }
    }
    if ($found.Count -ne 1) { throw "$Label expected unique $needle record count=$($found.Count)" }
    if ($Value -ne '' -and $found[0] -cne $Value) {
        throw "$Label $needle value=$($found[0]) expected=$Value"
    }
    return $found[0]
}

# Read-only validation for the pre-provisioned, enabled AutoPick2 isolation
# sample. It never creates, copies, modifies, deletes or restores the sample or
# mods.txt.
function Assert-AutoPickIsolationSample {
    param([string]$Base, [string]$ModsTxt, [string]$Anchor,
        [hashtable]$Expected = @{}, [string]$Label = 'AutoPick2')
    if ($Expected.Count -eq 0) {
        $Expected = @{
            'Scripts\main.lua'   = '6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A'
            'Scripts\config.lua' = '2927445AD9C5DC39C28EE166F6668A3B006FDC50A6BDFCC58971398BE6AF6C52'
        }
    }
    if (![IO.Directory]::Exists($Base)) { throw "Missing AutoPick2 sample ($Label): $Base" }
    $baseFull = Assert-PathChainSafe -Path $Base -Anchor $Anchor
    Assert-NotReparse $baseFull
    $scripts = Join-Path $baseFull 'Scripts'
    if (![IO.Directory]::Exists($scripts)) { throw "Missing AutoPick2 Scripts ($Label): $scripts" }
    Assert-NotReparse $scripts
    $dirs = @(Get-ChildItem -LiteralPath $baseFull -Recurse -Directory -Force)
    if ($dirs.Count -ne 1 -or $dirs[0].FullName -ine $scripts) {
        throw "Unexpected AutoPick2 directories ($Label)"
    }
    $files = @(Get-ChildItem -LiteralPath $baseFull -Recurse -File -Force | Sort-Object FullName)
    $expectedPaths = @($Expected.Keys | ForEach-Object { Join-Path $baseFull $_ } | Sort-Object)
    if ($files.Count -ne $expectedPaths.Count) {
        throw "Unexpected AutoPick2 file count ($Label): $($files.Count)"
    }
    for ($i = 0; $i -lt $files.Count; $i++) {
        if ($files[$i].FullName -ine $expectedPaths[$i]) {
            throw "Unexpected AutoPick2 file ($Label): $($files[$i].FullName)"
        }
        Assert-NotReparse $files[$i].FullName
        $rel = $files[$i].FullName.Substring($baseFull.Length + 1)
        if ((Get-FileHash -LiteralPath $files[$i].FullName -Algorithm SHA256).Hash -ne $Expected[$rel]) {
            throw "AutoPick2 file hash mismatch ($Label): $rel"
        }
    }
    if ($ModsTxt) {
        $modsFull = Assert-PathChainSafe -Path $ModsTxt -Anchor $Anchor
        if (![IO.File]::Exists($modsFull) -or [IO.Directory]::Exists($modsFull)) {
            throw "Missing mods.txt ($Label): $modsFull"
        }
        Assert-NotReparse $modsFull
        $text = [IO.File]::ReadAllText($modsFull)
        $entries = @($text -split "`r?`n" | Where-Object { $_ -match '^\s*AutoPick2\s*:' })
        if ($entries.Count -ne 1) { throw "AutoPick2 mods.txt entry count=$($entries.Count) ($Label)" }
        if ($entries[0] -cnotmatch '^AutoPick2\s*:\s*1\s*$') {
            throw "AutoPick2 is not uniquely enabled in mods.txt ($Label)"
        }
    }
    return @{ Base = $baseFull; Scripts = $scripts; ModsTxt = $ModsTxt }
}

function Get-DumpManifest {
    param([string]$DumpDir)
    if (![IO.Directory]::Exists($DumpDir)) { throw "Cannot inspect dump directory: $DumpDir" }
    $result = @{}
    try {
        $files = @([IO.Directory]::GetFiles($DumpDir, '*.dmp', [IO.SearchOption]::TopDirectoryOnly))
    } catch {
        throw "Cannot inspect dump directory: $DumpDir"
    }
    foreach ($path in $files) {
        try {
            Assert-NotReparse $path
            $info = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash
            $result[[IO.Path]::GetFileName($path)] = "$($info.Length):$($info.LastWriteTimeUtc.Ticks):$hash"
        } catch {
            throw "Cannot inspect dump file: $path"
        }
    }
    return $result
}

function Assert-ExitLog([string]$Label, [string]$Log) {
    if ([regex]::Matches($Log, '(?m)^\[[^\]\r\n]+\] Event loop end\r?$').Count -ne 1 -or $Log -match '\[Lab2\] error') {
        throw "$Label incomplete or failed UE4SS log"
    }
}

function Assert-ExitClean {
    param([string]$RunLabel, [int]$ExitCode, [string]$DumpDir,
        [hashtable]$DumpBaseline, [string]$UeLogPath,
        [string[]]$ForbiddenMarkers = @())
    if ($ExitCode -ne 0) { throw "$RunLabel exit code $ExitCode" }
    if ($null -eq $DumpBaseline) { throw "$RunLabel missing dump baseline" }
    $after = Get-DumpManifest -DumpDir $DumpDir
    if (![IO.File]::Exists($UeLogPath)) { throw "$RunLabel missing UE4SS.log" }
    try { $ueText = [IO.File]::ReadAllText($UeLogPath) } catch { throw "$RunLabel unreadable UE4SS.log" }
    Assert-ExitLog $RunLabel $ueText
    foreach ($marker in @($ForbiddenMarkers)) {
        if ($marker -and [IO.File]::Exists($marker)) { throw "$RunLabel error marker present: $marker" }
    }
    $newDumps = @()
    $changedDumps = @()
    $missingDumps = @()
    foreach ($name in @($after.Keys | Sort-Object)) {
        if (!$DumpBaseline.ContainsKey($name)) { $newDumps += $name }
        elseif ($DumpBaseline[$name] -cne $after[$name]) { $changedDumps += $name }
    }
    foreach ($name in @($DumpBaseline.Keys | Sort-Object)) {
        if (!$after.ContainsKey($name)) { $missingDumps += $name }
    }
    if ($newDumps.Count -gt 0 -or $changedDumps.Count -gt 0 -or $missingDumps.Count -gt 0) {
        throw "$RunLabel dump state changed: new=$($newDumps -join ',') changed=$($changedDumps -join ',') missing=$($missingDumps -join ',')"
    }
    return @{
        ExitCode = 0
        EventLoopEnd = $true
        DumpsBefore = @($DumpBaseline.Keys | Sort-Object)
        DumpsAfter = @($after.Keys | Sort-Object)
        NewDumps = @()
        ChangedDumps = @()
        Verified = $true
    }
}

# The build has a fixed inventory. Extra user data in the installed directory
# is not part of the package, and no path is taken from an untrusted manifest.
function Get-PackagePaths {
    'dlls\main.dll', 'enabled.txt', 'Get-Keys.ps1', 'locales\en.json', 'locales\zh-Hans.json',
    'owner.id', 'PalKeyManager.exe', 'README.txt', 'Scripts\main.lua', 'Set-Keys.ps1'
}

function Get-PackageHashLines {
    param([string]$Base, [string]$Anchor, [switch]$Disabled)
    $unexpected = if ($Disabled) { 'enabled.txt' } else { 'enabled.txt.disabled' }
    [void](Assert-PathChainSafe -Path $Base -Anchor $Anchor)
    if (Test-Path -LiteralPath (Join-Path $Base $unexpected)) { throw "Unexpected package marker $unexpected" }
    foreach ($rel in Get-PackagePaths) {
        $name = if ($Disabled -and $rel -ceq 'enabled.txt') { 'enabled.txt.disabled' } else { $rel }
        $file = Assert-PathChainSafe -Path (Join-Path $Base $name) -Anchor $Anchor
        if (![IO.File]::Exists($file)) { throw "Missing package file $name" }
        "$rel $((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
    }
}

function Assert-PackageLines {
    param([string[]]$Lines, [string[]]$Expected)
    $paths = @(Get-PackagePaths)
    if ($Lines.Count -ne $paths.Count) { throw 'Package manifest count' }
    for ($i = 0; $i -lt $paths.Count; $i++) {
        if ($Lines[$i] -cnotmatch ('^' + [regex]::Escape($paths[$i]) + ' [A-F0-9]{64}$')) {
            throw "Package manifest expected $($paths[$i])"
        }
    }
    if ($null -ne $Expected -and ($Lines -join "`n") -cne ($Expected -join "`n")) {
        throw 'Package differs from the build baseline'
    }
}

function Write-PackageManifest {
    param([string]$Directory, [string]$Anchor, [string[]]$Lines, [string[]]$Expected)
    Assert-PackageLines -Lines $Lines -Expected $Expected
    $path = Assert-PathChainSafe -Path (Join-Path $Directory 'package.sha256') -Anchor $Anchor
    if (Test-Path -LiteralPath $path) { throw "Package manifest already exists in $Directory" }
    Set-Content -LiteralPath $path -Value $Lines -Encoding ascii
}

function Assert-PackageEvidence {
    param([string]$Proof, [string]$Summary, [string]$Suite, [switch]$LegacyR4)
    # Legacy replay requires the recorded harness identity and cannot mask
    # partial modern evidence, even if the supplied directory is a copy.
    $r4 = @{
        AutoPick2 = 'fc0edb65116a171f4a85e56fd8f5ffd5d58834dc'
        Palbox = 'de11c1a4f71a2e4674fc506270266f66b1c8c756'
        PalScouter = 'de11c1a4f71a2e4674fc506270266f66b1c8c756'
        Ring = '09feadf48ac5c6001c18e63481a77e42e510e6a3'
    }
    if ($LegacyR4) {
        $commits = [regex]::Matches($Summary, '(?m)^Harness commit=(\S+)\r?$')
        if ($commits.Count -ne 1 -or $commits[0].Groups[1].Value -cne $r4[$Suite] -or
            $Summary -match '(?m)^(Shared-key control fixture:|Exit validation )') { throw 'Not the recorded r4 harness' }
        Write-Output "$Suite historical r4 replay only (exit stability unverified)"
    }
    $runs = if ($Suite -eq 'WithoutPKM') { 'with-pkm','without-pkm' } else { 'stage0','stage1','stage2','stage3' }
    $files = @(Get-ChildItem -LiteralPath $Proof -Force -Recurse -File -ErrorAction Stop)
    $failures = @($files | Where-Object { $_.Name -match '(\.dmp|-error\.txt|protected-delta\.txt|post-restore-delta\.txt)$' })
    if ($failures.Count) { throw "Failure artifact: $($failures[0].FullName)" }
    $exitFiles = @($files | Where-Object Name -eq 'exit-validation.txt')
    if ($LegacyR4 -and $exitFiles.Count) { throw 'Unexpected exit evidence in historical replay' }
    if (!$LegacyR4 -and $exitFiles.Count -ne $runs.Count) { throw 'Missing or extra exit evidence' }
    $baseline = @([regex]::Matches($Summary, '(?m)^  (\S+ [A-F0-9]{64})\r?$') | ForEach-Object { $_.Groups[1].Value })
    $lines = [IO.File]::ReadAllLines((Join-Path $Proof 'package.sha256'))
    Assert-PackageLines -Lines $lines -Expected $baseline
    foreach ($run in $runs) {
        $dir = Join-Path $Proof $run
        Assert-PackageLines -Lines ([IO.File]::ReadAllLines((Join-Path $dir 'package.sha256'))) -Expected $lines
        if (!$LegacyR4) { Assert-ExitEvidence -RunDir $dir }
    }
}

function Write-ExitEvidence {
    param([string]$RunDir, [string]$Anchor, [int]$ExitCode, [string]$DumpDir,
          [hashtable]$DumpBaseline, [string[]]$ForbiddenMarkers)
    $path = Assert-PathChainSafe -Path (Join-Path $RunDir 'exit-validation.txt') -Anchor $Anchor
    if (Test-Path -LiteralPath $path) { throw "Existing exit evidence in $RunDir" }
    $label = Split-Path -Leaf $RunDir
    try {
        $result = Assert-ExitClean -RunLabel $label -ExitCode $ExitCode -DumpDir $DumpDir `
            -DumpBaseline $DumpBaseline -UeLogPath (Join-Path $DumpDir 'UE4SS.log') -ForbiddenMarkers $ForbiddenMarkers
        Set-Content -LiteralPath $path -Encoding utf8 -Value @(
            "run=$label", 'status=verified', 'exit_code=0', 'event_loop_end=1',
            "dumps_before=$($result.DumpsBefore -join ',')",
            "dumps_after=$($result.DumpsAfter -join ',')",
            'new_or_changed_dumps=0'
        )
        Assert-ExitEvidence -RunDir $RunDir
    } catch {
        Set-Content -LiteralPath $path -Encoding utf8 -Value @("run=$label", 'status=failed', "reason=$($_.Exception.Message)")
        throw
    }
}

function Read-KeyValues([string]$Path) {
    $values = @{}
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line -eq '') { continue }
        if ($line -cnotmatch '^([a-z0-9_]+)=(.*)$') { throw "Malformed key/value line in $Path" }
        if ($values.ContainsKey($Matches[1])) { throw "Duplicate key $($Matches[1]) in $Path" }
        $values[$Matches[1]] = $Matches[2]
    }
    return $values
}

function Assert-ExitEvidence([string]$RunDir) {
    $label = Split-Path -Leaf $RunDir
    $values = Read-KeyValues (Join-Path $RunDir 'exit-validation.txt')
    if ($values.Count -ne 7 -or $values.run -cne $label -or $values.status -cne 'verified' -or
        $values.exit_code -cne '0' -or $values.event_loop_end -cne '1' -or $values.new_or_changed_dumps -cne '0' -or
        !$values.ContainsKey('dumps_before') -or !$values.ContainsKey('dumps_after') -or
        $values.dumps_before -cne $values.dumps_after) { throw "$label exit validation failed" }
    $log = [IO.File]::ReadAllText((Join-Path $RunDir 'UE4SS.log'))
    Assert-ExitLog $label $log
}

function Assert-SnapshotPublication {
    param([string]$Session, [string]$Path, [int]$Rows, [switch]$LegacyR4)
    $records = [regex]::Matches($Session, '(?m)^\d+ snapshot\b.*$')
    if (!$records.Count) { throw 'Missing snapshot publication' }
    $last = $records[$records.Count - 1].Value
    if ($last -cnotmatch '^\d+ snapshot rows=(\d+)(?: us=\d+)?(?: sha256=([A-F0-9]{64}))?\r?$' -or
        [int]$Matches[1] -ne $Rows) { throw "Invalid final snapshot publication: $last" }
    if ($LegacyR4 -and $Matches[2]) { throw 'Unexpected current snapshot in r4 replay' }
    if (!$LegacyR4 -and $Matches[2] -cne (Get-FileHash -LiteralPath $Path).Hash) {
        throw 'Latest snapshot fingerprint does not match the file'
    }
}

function Get-ExpectedOverridesFile {
    param([string]$Body)
    return ((Get-Sha256Text $Body) + "`n" + $Body)
}

function Assert-OverridesExact {
    param([string]$Path, [string]$ExpectedBody, [string]$Label)
    if (![IO.File]::Exists($Path)) { throw "Missing overrides.pkm ($Label)" }
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 66) { throw "Short overrides.pkm ($Label)" }
    if ($bytes[64] -ne 10 -or $bytes[$bytes.Length - 1] -ne 10) { throw "Missing LF framing ($Label)" }
    foreach ($b in $bytes) { if ($b -eq 13) { throw "Unexpected CR ($Label)" } }
    $checksum = [Text.Encoding]::ASCII.GetString($bytes, 0, 64)
    if ($checksum -notmatch '^[0-9A-F]{64}$') { throw "Invalid checksum field ($Label)" }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $digest = ([BitConverter]::ToString($sha.ComputeHash($bytes, 65, $bytes.Length - 65)) -replace '-', '') } finally { $sha.Dispose() }
    if ($digest -ne $checksum) { throw "Invalid checksum value ($Label)" }
    $expected = (Get-ExpectedOverridesFile $ExpectedBody)
    $expectedBytes = [Text.Encoding]::UTF8.GetBytes($expected)
    if ([Convert]::ToBase64String($bytes) -cne [Convert]::ToBase64String($expectedBytes)) {
        throw "overrides.pkm content mismatch ($Label)"
    }
    return $checksum
}

function Assert-SessionStartupConfig {
    param([string]$SessionPath, [string]$Expected, [int]$Stage)
    if (![IO.File]::Exists($SessionPath)) { throw "Missing session.log (stage $Stage)" }
    $text = [IO.File]::ReadAllText($SessionPath)
    $lines = @([regex]::Matches($text, '(?m)^\d+ config (.+?)\r?$') | ForEach-Object { $_.Groups[1].Value.TrimEnd("`r") })
    if ($lines.Count -ne 1) { throw "Stage $Stage session.log config record count=$($lines.Count)" }
    if ($lines[0] -cne $Expected) { throw "Stage $Stage startup config $($lines[0]) expected $Expected" }
    if (!$text.Contains('PalKeyManager 0.5.2') -or !$text.Contains('start PalKeyManager')) {
        throw "Stage $Stage session.log baseline"
    }
}

# The native catalog contains one extra Ring gamepad row. OFF removes the
# registration in stage 2 but its action remains visible for restoration.
function Get-FixtureUiRows {
    param([string]$Path, [string]$Prefix, [int]$Stage)
    $target = @{ palbox='PalboxAnywhere'; palpanel='PalScouter'; ring='RingOfMercyToggle'; autopick='AutoPick2' }
    $counts = @{ BPModLoaderMod=1; DirectConditional=2; DirectLocal=2; DirectSample=4
        PalboxAnywhere=2; PalScouter=50; RingOfMercyToggle=1 }
    $rows = @(Import-Csv -LiteralPath $Path -Delimiter "`t")
    $other = @($rows | Where-Object source -ceq 'DirectOther' | ForEach-Object { "$($_.vk):$($_.mask):$($_.kind)" } | Sort-Object)
    if (($other -join ',') -cnotin @('124:0:1','124:0:1,76:0:1,76:262144:1,76:65536:1')) {
        throw 'Unexpected DirectOther registrations'
    }
    $counts.DirectOther = $other.Count
    if ($Prefix -eq 'autopick' -or $rows.source -ccontains 'AutoPick2') { $counts.AutoPick2 = 1 }
    if ($Stage -eq 2) { $counts[$target[$Prefix]]-- }
    foreach ($row in $rows) {
        if ($row.kind -cne '1' -or $counts.Keys -cnotcontains $row.source) { throw "Unexpected registration $($row.source)" }
        $counts[$row.source]--
    }
    foreach ($source in $counts.Keys) {
        if ($counts[$source] -ne 0) { throw "Unexpected $source row count in $Prefix stage $Stage" }
    }
    return $rows.Count + 1 + [int]($Stage -eq 2)
}

function Assert-UiSaveLogs {
    param([string]$UeText, [string]$Prefix, [int]$Stage, [string]$Caption, [string]$CompletePattern, [string]$SnapshotPath)
    $tags = [ordered]@{
        Manager = "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] $([regex]::Escape($Prefix)) stage $Stage manager entered\r?$"
        Saved   = "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] $([regex]::Escape($Prefix)) stage $Stage saved caption=$([regex]::Escape($Caption))\r?$"
    }
    if ($UeText -notmatch $tags.Manager) { throw "$Prefix stage $Stage missing manager entered log" }
    if ($UeText -notmatch $tags.Saved) { throw "$Prefix stage $Stage missing saved caption log" }
    if ($UeText -notmatch $CompletePattern) { throw "$Prefix stage $Stage missing completion log" }
    if ($UeText -notmatch '(?m)^\[[^\]]+\] Event loop end\r?$') { throw "$Prefix stage $Stage missing Event loop end" }
    if ($UeText -notmatch '(?m)^\[[^\]]+\] \[Lua\] \[PalKeyManager\] options entry attached\r?$') {
        throw "$Prefix stage $Stage missing options entry attached"
    }
    $expectedRows = Get-FixtureUiRows -Path $SnapshotPath -Prefix $Prefix -Stage $Stage
    $rows = [regex]::Matches($UeText, '(?m)^\[[^\]]+\] \[Lua\] \[PalKeyManager\] native rows=.*$')
    $entered = [regex]::Match($UeText, $tags.Manager)
    $saved = [regex]::Match($UeText, $tags.Saved)
    if ($rows.Count -lt 2 -or $rows[0].Index -lt $entered.Index -or $rows[$rows.Count - 1].Index -gt $saved.Index) {
        throw "$Prefix stage $Stage missing native save readback"
    }
    foreach ($row in $rows) {
        if (!$row.Value.TrimEnd("`r").EndsWith(" native rows=$expectedRows game=38 zh-Hans")) {
            throw "$Prefix stage $Stage expected $expectedRows native rows"
        }
    }
}

function Assert-UiNoSaveLogs {
    param([string]$UeText, [string]$Prefix, [int]$Stage, [string]$CompletePattern)
    if ($UeText -match "(?m)^\[[^\]]+\] \[Lua\] \[Lab2\] $([regex]::Escape($Prefix)) stage $Stage (manager entered|saved caption=)") {
        throw "$Prefix stage $Stage unexpected UI save logs"
    }
    if ($UeText -notmatch $CompletePattern) { throw "$Prefix stage $Stage missing completion log" }
    if ($UeText -notmatch '(?m)^\[[^\]]+\] Event loop end\r?$') { throw "$Prefix stage $Stage missing Event loop end" }
}

function Assert-RestoreArtifacts {
    param([string]$ProofDir, [string]$Label)
    $summaryPath = Join-Path $ProofDir 'summary.txt'
    $postPath = Join-Path $ProofDir 'post-restore.txt'
    if (![IO.File]::Exists($summaryPath)) { throw "$Label missing summary.txt" }
    if (![IO.File]::Exists($postPath)) { throw "$Label missing post-restore.txt" }
    $summary = [IO.File]::ReadAllText($summaryPath)
    $post = [IO.File]::ReadAllText($postPath)
    if ($summary -match 'RESTORE FAILED' -or $summary -match '(?m)^FAILED\s*:' -or $post -match 'RESTORE FAILED') {
        throw "$Label contradictory failure marker"
    }
    $restoreMatches = @([regex]::Matches($summary, '(?m)^Restore verified:'))
    $passedMatches = @([regex]::Matches($summary, '(?m)^All four stages passed; protected files before=(\d+) after=\1 changes=0\r?$'))
    if ($restoreMatches.Count -ne 1) { throw "$Label summary restore verified count=$($restoreMatches.Count)" }
    if ($passedMatches.Count -ne 1) { throw "$Label summary completion count=$($passedMatches.Count)" }
    $restoreMatch = $restoreMatches[0]
    $passed = $passedMatches[0]
    if ($passed.Index -le $restoreMatch.Index) { throw "$Label summary completion precedes restore verification" }
    $tail = $summary.Substring($passed.Index + $passed.Length)
    if ($tail.Trim() -ne '') { throw "$Label summary has content after completion line" }
    $summaryBefore = 0
    if (![int]::TryParse($passed.Groups[1].Value, [ref]$summaryBefore) -or $summaryBefore -lt 447) {
        throw "$Label summary protected count invalid: $($passed.Groups[1].Value)"
    }
    $values = @{}
    foreach ($raw in [IO.File]::ReadAllLines($postPath)) {
        $line = $raw.Trim()
        if ($line -eq '') { continue }
        # Older runs wrote a literal \n at the end of the final field; trim it.
        $line = $line -replace '\\n$', ''
        if ($line -notmatch '^([a-z_]+)=(.*)$') { throw "$Label unexpected post-restore line: $line" }
        if ($values.ContainsKey($Matches[1])) { throw "$Label duplicate post-restore key $($Matches[1])" }
        $values[$Matches[1]] = $Matches[2]
    }
    if (!$values.ContainsKey('restore') -or $values['restore'] -cne 'verified') {
        throw "$Label post-restore restore=$($values['restore'])"
    }
    if (!$values.ContainsKey('protected_before') -or !$values.ContainsKey('protected_after')) {
        throw "$Label post-restore protected counts missing"
    }
    $before = 0
    $after = 0
    if (![int]::TryParse($values['protected_before'], [ref]$before) -or
        ![int]::TryParse($values['protected_after'], [ref]$after)) {
        throw "$Label post-restore protected counts not numeric"
    }
    if ($before -ne $after) { throw "$Label post-restore protected counts differ: $before != $after" }
    if ($before -ne $summaryBefore) { throw "$Label post-restore counts $before/$after vs summary $summaryBefore" }
    if ($before -lt 447) { throw "$Label post-restore protected count below 447: $before" }
    return @{ Summary = $summary; Post = $post; ProtectedBefore = $before; ProtectedAfter = $after }
}

function Get-IsolationProvenance {
    param([string]$Root, [string]$InvokePath, [string]$CommonPath, [string]$FixturePath, [string]$DriverPath)
    $commit = 'unknown'
    $worktree = 'unknown'
    try {
        $git = Get-Command git -ErrorAction Stop
        $commit = (& $git.Source -C $Root rev-parse HEAD 2>$null | Select-Object -First 1)
        if (!$commit) { $commit = 'unknown' }
        $status = (& $git.Source -C $Root status --porcelain --untracked-files=no 2>$null | Out-String).Trim()
        $worktree = if ($status -eq '') { 'clean' } else { 'dirty' }
    } catch {
        $commit = 'unknown'
        $worktree = 'unknown'
    }
    $hash = {
        param([string]$Path)
        if ([IO.File]::Exists($Path)) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
        return 'missing'
    }
    if ((Split-Path -Leaf $InvokePath) -like 'Invoke-AutoPick2*') {
        "Harness autopick_common_sha256=$(& $hash (Join-Path $PSScriptRoot 'AutoPick.Common.ps1'))"
    }
    return @(
        "Harness commit=$commit",
        "Harness worktree=$worktree",
        "Harness invoke_sha256=$(& $hash $InvokePath)",
        "Harness common_sha256=$(& $hash $CommonPath)",
        "Harness fixture_sha256=$(& $hash $FixturePath)",
        "Harness driver_sha256=$(& $hash $DriverPath)"
    )
}

function Parse-IsolationTime {
    param([string]$Text)
    return [datetime]::ParseExact($Text, 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
}

function Read-IsolationDriver {
    param([string]$Path, [int[]]$Keys, [int[]]$ExpectedCounts, [string]$Label,
          [int[]]$Modifiers = [int[]]::new($Keys.Count))
    if ($Modifiers.Count -ne $Keys.Count) { throw "Driver modifier count ($Label)" }
    if (![IO.File]::Exists($Path)) { throw "Missing driver log ($Label): $Path" }
    $lines = @([IO.File]::ReadAllLines($Path) | ForEach-Object { $_.TrimEnd("`r") } | Where-Object { $_ -ne '' })
    $expectedLines = 2 + 4 * $Keys.Count
    if ($lines.Count -ne $expectedLines) { throw "Driver shape ($Label): $($lines.Count) lines expected $expectedLines" }
    $stampPattern = '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) '
    $allStamps = New-Object 'System.Collections.Generic.List[datetime]'
    $pressStamps = New-Object 'System.Collections.Generic.List[datetime]'
    $counts = New-Object 'System.Collections.Generic.List[int]'
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $m = [regex]::Match($lines[$i], $stampPattern)
        if (!$m.Success) { throw "Driver line $($i + 1) missing timestamp ($Label)" }
        $stamp = Parse-IsolationTime $m.Groups[1].Value
        if ($allStamps.Count -gt 0 -and $stamp -lt $allStamps[$allStamps.Count - 1]) {
            throw "Driver timestamps not monotonic ($Label) at line $($i + 1)"
        }
        $allStamps.Add($stamp)
    }
    $first = $lines[0].Substring(24).Trim()
    if ($first -ne 'HUD ready') { throw "Driver first line not HUD ready ($Label)" }
    $last = $lines[$lines.Count - 1].Substring(24).Trim()
    if ($last -ne 'complete') { throw "Driver missing complete ($Label)" }
    for ($k = 0; $k -lt $Keys.Count; $k++) {
        $pressStamps.Add($allStamps[1 + 4 * $k])
        $expectedCount = $ExpectedCounts[$k]
        $counts.Add($expectedCount)
        $expectedKeys = @($Keys[$k], $Keys[$k], -1, -1)
        $expectedLineCounts = @($expectedCount, $expectedCount, 0, 0)
        for ($j = 0; $j -lt 4; $j++) {
            $index = 1 + 4 * $k + $j
            $fields = $lines[$index].Substring(24).Trim() -split '\s+'
            if ($fields.Count -ne 4) { throw "Driver field count at line $($index + 1) ($Label)" }
            $expectedModifier = if ($j -lt 2) { $Modifiers[$k] } else { 0 }
            if ([int]$fields[0] -ne ($index) -or [int]$fields[1] -ne $expectedKeys[$j] -or
                [int]$fields[2] -ne $expectedModifier -or [int]$fields[3] -ne $expectedLineCounts[$j]) {
                throw "Driver step mismatch at line $($index + 1) ($Label): $($lines[$index])"
            }
        }
    }
    return @{
        PressStamps = $pressStamps.ToArray()
        AllStamps   = $allStamps.ToArray()
        Counts      = $counts.ToArray()
        Raw         = $lines
    }
}

function Get-KeyWindowIndex {
    param([datetime]$Time, [datetime[]]$PressStamps, [int]$LastWindowMs = 3000)
    if ($PressStamps.Count -eq 0) { throw 'No press timestamps' }
    if ($Time -lt $PressStamps[0]) { throw "Action before first key press: $($Time.ToString('HH:mm:ss.fff')) < $($PressStamps[0].ToString('HH:mm:ss.fff'))" }
    for ($i = 0; $i -lt $PressStamps.Count - 1; $i++) {
        if ($Time -ge $PressStamps[$i] -and $Time -lt $PressStamps[$i + 1]) { return $i }
    }
    $last = $PressStamps.Count - 1
    if ($Time -ge $PressStamps[$last] -and $Time -le $PressStamps[$last].AddMilliseconds($LastWindowMs)) { return $last }
    throw "Action outside key windows: $($Time.ToString('HH:mm:ss.fff'))"
}

function Remove-DriverLogsForTag {
    param([string]$GameDir, [string]$Tag, [string]$Anchor, [int]$TimeoutSeconds = 20)
    $gameFull = Assert-PathChainSafe -Path $GameDir -Anchor $Anchor
    if (![IO.Directory]::Exists($gameFull)) { return @() }
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ($true) {
        $left = @(Get-ChildItem -LiteralPath $gameFull -Filter "driver-$Tag-stage*.txt" -File -ErrorAction Ignore)
        if ($left.Count -eq 0) { return @() }
        foreach ($f in $left) {
            $full = Assert-PathChainSafe -Path $f.FullName -Anchor $Anchor
            Assert-NotReparse $full
            try { Remove-Item -LiteralPath $full -Force -ErrorAction Stop } catch { }
        }
        $remaining = @(Get-ChildItem -LiteralPath $gameFull -Filter "driver-$Tag-stage*.txt" -File -ErrorAction Ignore)
        if ($remaining.Count -eq 0) { return @() }
        if ((Get-Date) -ge $deadline) {
            # GPU driver updater helpers (nvngx_update) can hold recently
            # written files in the isolated game root for a while. Leftover
            # driver logs are confined to the ignored lab and are reported,
            # not treated as a failed restore of package/profile/markers.
            return @($remaining | ForEach-Object { $_.Name })
        }
        Start-Sleep -Milliseconds 500
    }
}
