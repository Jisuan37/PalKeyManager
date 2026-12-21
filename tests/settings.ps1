param([string]$Root,[string]$TestDir)
$ErrorActionPreference='Stop'
$cmd="$Root\package\Set-Keys.ps1"
$case="$TestDir\fixture-$([guid]::NewGuid())"
$pkg="$case\PalKeyManager"
$entry="$case\Portable\Scripts\main.lua"
New-Item -ItemType Directory -Path "$pkg\adapters","$case\Portable\Scripts"|Out-Null
Set-Content $entry 'local action="Select";RegisterKeyBind(Key.NUM_ONE,function() print(action) end)' -Encoding ascii
$hash=(Get-FileHash $entry).Hash
Set-Content "$pkg\adapters\Portable.pkma" "FirstNamedBindV1 Portable $hash Select" -Encoding ascii
$file="$pkg\overrides.pkm"
New-Item -ItemType Directory -Path "$case\AutoPick2\Scripts" | Out-Null
Copy-Item -LiteralPath "$Root\tests\Mods\AutoPick2\Scripts\main.lua" -Destination "$case\AutoPick2\Scripts"
$autoHash=(Get-FileHash -LiteralPath "$case\AutoPick2\Scripts\main.lua").Hash
foreach ($owner in 'AutoPick2','autopick2') {
    Set-Content -LiteralPath "$pkg\adapters\$owner.pkma" -Value "FirstNamedBindV1 $owner $autoHash ToggleAutoPick" -Encoding ascii
    $failed=$false
    try { & $cmd -Root $pkg -Adapter $owner -Expected ALT+L -Target F20 | Out-Null } catch { $failed=$true }
    if (!$failed -or (Test-Path -LiteralPath $file)) { throw "Dedicated source accepted as portable adapter: $owner" }
}
$argsPKM=@{Adapter='Portable';Expected='NUM_ONE';Root=$pkg}
& $cmd @argsPKM -Target 'SHIFT+CTRL+ONE' |Out-Null
if((Get-Content $file)[4] -cne 'Select NUM_ONE CONTROL+SHIFT+ONE'){throw 'key normalization'}
$initial=(Get-FileHash $file).Hash
function Assert-Denied([scriptblock]$Operation) {
    $failed=$false
    try {& $Operation|Out-Null}catch{$failed=$true}
    if(!$failed -or (Get-FileHash $file).Hash -ne $initial){throw 'failed validation did not preserve existing config'}
}
Assert-Denied {& $cmd @argsPKM -Target 'SHIFT+SHIFT+F5'}
Assert-Denied {& $cmd @argsPKM -Target 'NOPE'}
& $cmd @argsPKM -Target F14 -WhatIf
if ((Get-FileHash $file).Hash -ne $initial){throw 'cancel'}
$lock=[IO.File]::Open($file,'Open','Read','Read')
try{Assert-Denied {& $cmd @argsPKM -Target F14}}finally{$lock.Dispose()}
Add-Content $entry '-- update'
Assert-Denied {& $cmd @argsPKM -Target F15}
& $cmd -Root $pkg -Target INHERIT
if(Test-Path $file){throw 'restore'}
Copy-Item -LiteralPath "$Root\package\locales" -Destination $pkg -Recurse
@("vk`tmask`tkind`tsource","1`t0`t1`tOne","2`t0`t1`tTwo","4`t0`t1`tThree",
  "5`t458752`t1`tFour","6`t0`t1`tFive") | Set-Content -LiteralPath "$pkg\snapshot.tsv" -Encoding utf8
$list="$Root\package\Get-Keys.ps1"
$observed=@(& $list -Root $pkg)
if(($observed.Observed -join ',') -cne 'LEFT_MOUSE_BUTTON,RIGHT_MOUSE_BUTTON,MIDDLE_MOUSE_BUTTON,CONTROL+ALT+SHIFT+XBUTTON_ONE,XBUTTON_TWO'){
    throw "Mouse names in snapshot: $($observed.Observed -join ',')"
}
$filtered=@(& $list -Root $pkg -Key 'CONTROL+ALT+SHIFT+XBUTTON_ONE')
if($filtered.Count -ne 1 -or $filtered[0].Source -cne 'Four'){throw 'mouse chord filter'}
Write-Output 'Atomicity, revision, key validation, cancellation and restore OK'
