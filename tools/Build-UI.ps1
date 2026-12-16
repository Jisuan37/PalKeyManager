[CmdletBinding()]
param([Parameter(Mandatory)][string]$VS,[string]$Root=(Split-Path $PSScriptRoot))
$ErrorActionPreference='Stop'
$framework="$env:windir\Microsoft.NET\Framework64\v4.0.30319"
$csc="$VS\MSBuild\Current\Bin\Roslyn\csc.exe"
$ui="$Root\ui"
$build="$Root\build"
$options=@('/nologo','/langversion:latest','/utf8output','/codepage:65001','/deterministic+','/platform:x64','/optimize+','/warnaserror+','/nostdlib+','/noconfig')
foreach($ref in 'mscorlib','System','System.Core','System.Xaml','System.Web.Extensions','System.Xml','WPF\PresentationCore','WPF\PresentationFramework','WPF\WindowsBase') {
    $options+="/r:$framework\$ref.dll"
}
$options+="/resource:$ui\Shell.xaml,Shell.xaml"
$options+="/win32manifest:$ui\app.manifest"
$sources=@(Get-ChildItem -LiteralPath $ui -Filter *.cs |Sort-Object Name|ForEach-Object {$_.FullName})
& $csc @options /target:winexe "/out:$build\PalKeyManager.exe" @sources
if($LASTEXITCODE){throw 'UI build'}
& $csc @options /target:exe /main:PKM.Tests "/out:$build\TestUI.exe" @sources "$Root\tests\UI.cs"
if($LASTEXITCODE){throw 'UI test build'}
& "$build\TestUI.exe" "$Root\package"
if($LASTEXITCODE){throw 'UI tests failed'}
