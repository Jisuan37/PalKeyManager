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
Write-Output 'Atomicity, revision, key validation, cancellation and restore OK'
