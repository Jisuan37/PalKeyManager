[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Target,
    [string]$Expected,
    [ValidatePattern('^[A-Za-z0-9_]{1,48}$')][string]$Adapter,
    [string]$Root=$PSScriptRoot,
    [switch]$Lab,
    [string]$Other
)
$ErrorActionPreference='Stop'
$Root=(Resolve-Path -LiteralPath $Root).Path
if((Split-Path $Root -Leaf) -cne 'PalKeyManager' -or (Get-Item -LiteralPath $Root).LinkType) {throw 'Invalid mod folder'}
$file=Join-Path $Root 'overrides.pkm'
if($Adapter -eq 'AutoPick2'){throw 'AutoPick2 requires the dedicated settings entry'}
if((Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file -Force).LinkType){throw 'Refuse linked overrides'}
if([IO.File]::Exists($file) -and ([IO.File]::ReadAllLines($file))[1] -eq 'PKM2'){
    throw 'Open PalKeyManager.exe to edit the multi-action configuration / 请在设置窗口中编辑多动作配置。'
}
if($Target -eq 'INHERIT' -and !$Other){
    if((Test-Path -LiteralPath $file) -and $PSCmdlet.ShouldProcess($file,'Remove active overrides')){
        [IO.File]::Move($file,"$Root\previous-$([guid]::NewGuid()).bak")
    }
    return
}
function Get-Chord([string]$Chord) {
    $words=$Chord.ToUpperInvariant().Replace('CTRL+','CONTROL+').Split('+')
    $key=$words[-1]
    if($key -cnotmatch '^(F([1-9]|1[0-9]|2[0-4])|[A-Z]|(NUM_)?(ZERO|ONE|TWO|THREE|FOUR|FIVE|SIX|SEVEN|EIGHT|NINE)|MULTIPLY|ADD|SUBTRACT|DECIMAL|DIVIDE|HOME|END|PAGE_UP|PAGE_DOWN|INS|DEL|SPACE|RETURN|BACKSPACE|TAB|UP_ARROW|DOWN_ARROW|LEFT_ARROW|RIGHT_ARROW|ESCAPE)$'){throw "Unknown key $key"}
    $parts=@()
    foreach($m in 'CONTROL','ALT','SHIFT'){if($words -contains $m){$parts+=$m}}
    if($words.Length -ne $parts.Count+1){throw 'Duplicate or invalid modifier'}
    return ($parts+@($key))-join '+'
}
$mods=Split-Path $Root
if($Lab) {
    if(!(Test-Path -LiteralPath "$mods\..\..\..\..\pkm-lab-only")){throw 'Tests require a lab'}
    $source='PKMProbeA'
    $hash='ACFD730906244D5CD9F43EEE7C6B3798A6BABA54CA28F93C62525C0BC6B7C6F7'
    $items=@(@{Id='A';From='F13';To=$Target},@{Id='Other';From='F15';To=$Other})
} elseif ($Adapter) {
    if(!$Expected -or $Adapter -in 'PalScouter','PKMProbeA' -or $Other){throw 'Invalid adapter request'}
    $descriptor=(Get-Content -LiteralPath "$Root\adapters\$Adapter.pkma" -Raw).Trim() -split '\s+'
    if ($descriptor.Count -ne 4 -or $descriptor[0] -cne 'FirstNamedBindV1' -or $descriptor[1] -cne $Adapter -or
        $descriptor[2] -cnotmatch '^[0-9A-F]{64}$' -or $descriptor[3] -cnotmatch '^[A-Za-z0-9_]{1,48}$'){throw 'Invalid adapter'}
    $source=$Adapter
    $hash=$descriptor[2]
    $items=@(@{Id=$descriptor[3];From=(Get-Chord $Expected);To=$Target})
} else {
    if ($Other) {throw 'Only TogglePanel is enabled'}
    $source='PalScouter'
    $hash='5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2'
    $config="$mods\$source\PalScouter.userconfig.lua"
    if (!(Test-Path -LiteralPath $config)) {$config="$mods\$source\Scripts\config.lua"}
    $found=@(Select-String -LiteralPath $config -Pattern '^\s*TogglePanel\s*=\s*"([A-Za-z0-9_+]+)"\s*,?\s*(--.*)?$')
    if($found.Count -ne 1){throw 'Cannot confirm TogglePanel'}
    $baseline=Get-Chord $found[0].Matches[0].Groups[1].Value
    if($Expected -and (Get-Chord $Expected) -ne $baseline){throw 'Original key changed, reload'}
    $items=@(@{Id='TogglePanel';From=$baseline;To=$Target})
}
if((Get-FileHash -LiteralPath "$mods\$source\Scripts\main.lua").Hash -ne $hash){throw 'Unsupported entry script'}
if(!$Lab -and [IO.File]::Exists($file)) {
    $last=[IO.File]::ReadAllLines($file)
    if ($last.Count -ne 5 -or $last[2] -cne $source){throw 'Restore previous source first / 请先恢复原覆盖'}
}
$rows=@('PKM1',$source,$hash)
foreach ($item in $items) {
    if(!$item.To -or $item.To -eq 'INHERIT'){continue}
    $key=if($item.To -eq 'OFF'){'OFF'}else{Get-Chord $item.To}
    if ($key -eq $item.From){throw 'Use INHERIT to clear an override'}
    if($key -match '(^|\+)F([5-9]|10)$') {Write-Warning 'Palium may also react even with modifiers. / Palium 可能同时响应。'}
    $rows+="$($item.Id) $($item.From) $key"
}
if ($rows.Count -le 3){throw 'No changes'}
$body=($rows -join [char]10)+[char]10
$utf8=[Text.UTF8Encoding]::new($false)
$sha=[Security.Cryptography.SHA256]::Create()
try{$sum=[BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($body))).Replace('-','')}finally{$sha.Dispose()}
if ($PSCmdlet.ShouldProcess($file,($rows[3..($rows.Count-1)] -join ', '))) {
    $tmp="$Root\$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$sum+[char]10+$body,$utf8)
        if([IO.File]::Exists($file)){[IO.File]::Replace($tmp,$file,"$Root\previous-$([guid]::NewGuid()).bak")}
        else{[IO.File]::Move($tmp,$file)}
    }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    Write-Output 'Pending full restart / 完整重启后重新核验'
}


