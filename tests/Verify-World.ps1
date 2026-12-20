$ErrorActionPreference='Stop'
foreach($test in 'v3confirm','v3resume','v3removed','v3reinstall'){
    $path=Join-Path $PSScriptRoot "..\proof\v3\$test"
    $log=Get-Content "$path.log"
    $frames=Get-Content "$path.frames"
    $mapped=$test -in 'v3confirm','v3resume'
    $slots=if($mapped){1,1}else{2,0}
    if($frames.Count -ne 18 -or $frames[-1] -ne 'complete'){throw "$test incomplete"}
    foreach($k in 0..15){
        $key=if($k%4 -ge 2){-1}elseif($k%8 -eq 0 -or $k%8 -eq 1){119}else{125}
        $count=if($key -eq -1){0}else{$slots[[int]($key -eq 125)]}
        if($frames[1+$k] -ne "$($k+1) $key 0 $count"){throw "$test input mismatch $k"}
    }
    $draws=@($log -match 'frameWindow' | ForEach-Object {[int]($_.Split('=')[-1])})
    $toggles=@($log -match 'Nearby panel (ON|OFF)$')
    if($toggles.Count -ne 2 -or $toggles[0] -notmatch ' ON$' -or $toggles[1] -notmatch ' OFF$'){throw "$test panel"}
    if($draws.Count -ne 14 -or ($draws[0] -eq 0) -ne $mapped -or $draws[3] -lt 1 -or ($draws[6] -gt 0) -ne $mapped -or $draws[13]){throw "$test draw windows"}
    if($test -ne 'v3confirm' -and !($log -match 'PL_MainWorld5 selectedEmpty=false new=false')){throw "$test resume"}
    if(!($log -match 'PL_Title selectedEmpty=.*new=.*'|Select-Object -Skip 1) -or $log[-2] -ne 'Exit 0' -or $log[-1] -ne 'compared 427 changes 0'){throw "$test exit"}
    "$test passed"
}
