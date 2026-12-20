# Replay filtered evidence only. Nothing here starts the game or touches a player profile.
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot '..\proof\native'
function Read-Trial([string]$Name){
    $lines=Get-Content -LiteralPath "$dir\$Name.log" -Encoding utf8
    if($lines[-2] -ne 'Exit 0' -or $lines[-1] -notmatch '^compared \d+ changes 0$' -or
       ($lines -match 'panel error|native helper !|Lab2\] (error|auto|world error)')){throw "Failed trial $Name"}
    return $lines
}
$base=Read-Trial base
if($base -match 'PalKeyManager'){throw 'unexpected activity in baseline'}
$page=Read-Trial ui3
foreach($mark in 'slot=5','native rows=55 game=38 zh-Hans','stage \+ filters \+ cancel OK','refresh retained',
                 'native rows=55 game=38 en','English retained','saved pending','restore previews discarded'){
    if(!($page -match $mark)){throw "Missing $mark"}
}
if(@($page -match '\[Lab2\] removed$').Count -ne 3){throw 'panel lifecycle'}
"Native edit, refresh, language and reopen passed"
foreach($case in 'newWorld','resume','disabled','removed','reinstalled'){
    $log=Read-Trial $case
    $mapped=$case -in 'newWorld','resume'
    if($case -eq 'newWorld'){
        if(!($log -match 'confirm creation')){throw 'creation'}
    }elseif(!($log -match 'PL_MainWorld5 selectedEmpty=false new=false')){throw "resume $case"}
    if(!($log -match 'title returned') -or !($log -match 'pawn BP_Player_')){throw "lifecycle $case"}
    if([bool]($log -match 'TogglePanel F8 -> F14 requested') -ne $mapped){throw "adapter $case"}
    $draws=@($log -match 'frameWindow'|ForEach-Object {[int]($_.Split('=')[-1])})
    $toggle=@($log -match 'Nearby panel (ON|OFF)$')
    if($toggle.Count -ne 2 -or $toggle[0] -notmatch ' ON$' -or $toggle[1] -notmatch ' OFF$' -or
       $draws.Count -ne 14 -or ($draws[0] -eq 0) -ne $mapped -or $draws[3] -lt 1 -or
       ($draws[6] -gt 0) -ne $mapped -or $draws[-1] -ne 0){throw "HUD $case"}
    $frames=Get-Content "$dir\$case.frames"
    if($frames.Count -ne 18 -or $frames[0] -ne 'HUD ready' -or $frames[-1] -ne 'complete'){throw "frames $case"}
    $slots=if($mapped){1,1}else{2,0}
    foreach($i in 0..15){
        $k=if($i%4 -ge 2){-1}elseif($i%8 -le 1){119}else{125}
        $n=if($k -eq -1){0}else{$slots[[int]($k -eq 125)]}
        if($frames[1+$i] -cne "$($i+1) $k 0 $n"){throw "dispatcher $case $i"}
    }
    "$case passed"
}

$baseSequence='Other Flash=1 Pin=1 Other Flash=2 Pin=2 Modified Anonymous Late Conditional Open Close'
foreach($case in 'scan','move','swap','verify','clean'){
    $log=Read-Trial $case
    $expected=$baseSequence
    $counts=4,0,4,0,4,0,1,1,2,1
    if($case -eq 'move'){
        $expected='Other Pin=1 Flash=1 Other Pin=2 Flash=2 Modified Open Anonymous Late Conditional Close'
        $counts=3,2,3,2,3,2,1,1,1,1
    }elseif($case -eq 'swap'){
        $expected='Other Anonymous Other Anonymous Modified Open Flash=1 Late Conditional Close'
        $counts=3,1,3,1,3,1,1,1,1,1
    }elseif($case -eq 'verify'){
        $expected='Other Flash=1 Pin=1 Other Flash=2 Pin=2 Modified Open Anonymous Late Conditional Close'
        $counts=4,1,4,1,4,1,1,1,1,1
    }
    $actual=($log -match '\[(Direct|Local)Test\] ' -replace '^.*Test\] ','') -join ' '
    if($actual -cne $expected){throw "$case dispatch $actual"}
    $frames=Get-Content "$dir\$case.frames"
    if($frames.Count -ne 41 -or $frames[-1] -ne 'complete'){throw "frames $case"}
    $keys=124,125,124,125,124,125,126,127,128,129
    foreach($i in 0..39){
        $j=$i -shr 2
        $k=$keys[$j];$mask=[int]($j -in 4,5);$n=$counts[$j]
        if($i%4 -ge 2){$k=-1;$mask=0;$n=0}
        if($frames[$i] -cne "$($i+1) $k $mask $n"){throw "$case step $i"}
    }
    if($case -eq 'scan' -and (!($log -match 'forwarder \+ readonly rename saved') -or !($log -match 'capture focus cancel=true'))){throw 'native edit'}
    if($case -eq 'verify' -and (!($log -match 'single restore preserved rename') -or !($log -match 'all restored'))){throw 'native restore'}
    "$case passed"
}

# 0.4.1 live refresh, localized layout and full-file rejection.
$late=Get-Content "$dir\refresh041.log" -Encoding utf8
foreach($mark in 'late test absent before registration','late test found read-only','late test repeat ok',
                 'native helper !5','late test stale rejected','late test draft preserved','^Exit 0$','^compared \d+ changes 0$'){
    if(!($late -match $mark)){throw "live refresh $mark"}
}
if($late -match 'panel error|\[Lab2\] error' -or @($late -match 'native helper').Count -ne 1){throw 'unexpected refresh failure'}
$layout=Read-Trial layout041
$measures=@($layout -match 'layout test .* viewport=')
if($measures.Count -ne 5 -or ($measures -notmatch 'hit=20 overflow=0 .*focus=true') -or
    !($measures -match '1280.0x720.0') -or !($measures -match '1440.0x900.0')){throw 'viewport checks'}
$edited=Read-Trial edit041
if(!($edited -match 'saved pending') -or !($edited -match 'restore previews discarded')){throw 'edit 041'}
foreach($trial in 'world041','bad041'){
    $log=Read-Trial $trial
    $mapped=$trial -eq 'world041'
    $draws=@($log -match 'frameWindow'|ForEach-Object {[int]($_.Split('=')[-1])})
    $toggles=@($log -match 'Nearby panel (ON|OFF)$')
    $frames=Get-Content "$dir\$trial.frames"
    if($toggles.Count -ne 2 -or $toggles[0] -notmatch ' ON$' -or $toggles[-1] -notmatch ' OFF$' -or
       !($log -match 'title returned') -or $draws.Count -ne 14 -or ($draws[0] -eq 0) -ne $mapped -or
       $draws[3] -le 0 -or ($draws[6] -gt 0) -ne $mapped -or $draws[-1] -ne 0 -or
       $frames.Count -ne 18 -or $frames[-1] -ne 'complete'){throw "world 041 $trial"}
    $ref=if($mapped){'resume'}else{'disabled'}
    if(Compare-Object $frames (Get-Content "$dir\$ref.frames") -SyncWindow 0){throw "frame order $trial"}
    "$trial passed"
}
'Live refresh and layout passed'
