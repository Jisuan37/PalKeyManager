$ErrorActionPreference='Stop'
$baseline='Other Flash=1 Pin=1 Other Flash=2 Pin=2 Modified Anonymous Late Conditional'
foreach($test in 'd1base','d2scan','d3move','d4swap','d5restore','d5mapped','d6removed'){
    $prefix=Join-Path $PSScriptRoot "..\proof\direct\$test"
    $log=Get-Content "$prefix.log"
    $frames=Get-Content "$prefix.frames"
    if($frames.Length -ne 41 -or $frames[-1] -ne 'complete'){throw "$test missing frames"}
    $expected=$baseline
    $counts=4,0,4,0,4,0,1,1,1,0
    if($test -in 'd3move','d5mapped'){
        $expected='Other Pin=1 Flash=1 Other Pin=2 Flash=2 Modified Anonymous Late Conditional'
        $counts=3,1,3,1,3,1,1,1,1,0
    }
    if($test -eq 'd4swap'){
        $expected='Other Anonymous Other Anonymous Modified Flash=1 Late Conditional'
        $counts=3,0,3,0,3,0,1,1,1,0
    }
    $actual=($log -match '\[DirectTest\] ' -replace '^.*\[DirectTest\] ','') -join ' '
    if($actual -cne $expected){throw "$test dispatch $actual"}
    $keys=124,125,124,125,124,125,126,127,128,129
    foreach($index in 0..39){
        $i=$index -shr 2
        $key=$keys[$i];$mask=[int]($i -in 4,5);$n=$counts[$i]
        if($index%4 -ge 2){$key=-1;$mask=0;$n=0}
        if($frames[$index] -ne "$($index+1) $key $mask $n"){throw "$test step $index"}
    }
    if($log[-2] -ne 'Exit 0' -or $log[-1] -notmatch '^compared \d+ changes 0$'){throw "$test exit"}
    Write-Output "$test passed"
}
