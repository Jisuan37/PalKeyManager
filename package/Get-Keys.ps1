[CmdletBinding()]
param([string]$Root=$PSScriptRoot,[switch]$ConflictsOnly,[string]$Key,[ValidateSet('zh-Hans','en')][string]$Language='zh-Hans')
$ErrorActionPreference='Stop'
$words=Get-Content -LiteralPath "$Root\locales\$Language.json" -Raw -Encoding UTF8 |ConvertFrom-Json
$modRoot=Split-Path $Root
$snapshot="$Root\snapshot.tsv"
if(!(Test-Path -LiteralPath $snapshot)){Write-Warning $words.unknown;return}
$vk=@{8='BACKSPACE';9='TAB';13='RETURN';27='ESCAPE';32='SPACE';33='PAGE_UP';34='PAGE_DOWN';35='END';36='HOME';37='LEFT_ARROW';38='UP_ARROW';39='RIGHT_ARROW';40='DOWN_ARROW';45='INS';46='DEL'}
$vk+=@{1='LEFT_MOUSE_BUTTON';2='RIGHT_MOUSE_BUTTON';4='MIDDLE_MOUSE_BUTTON';5='XBUTTON_ONE';6='XBUTTON_TWO'}
$vk+=@{106='MULTIPLY';107='ADD';109='SUBTRACT';110='DECIMAL';111='DIVIDE'}
function Get-Name([int]$code,[int]$mask) {
    $parts=@()
    if($mask -band 131072){$parts+='CONTROL'}
    if($mask -band 262144){$parts+='ALT'}
    if($mask -band 65536){$parts+='SHIFT'}
    if($code -ge 112 -and $code -le 135){$parts+='F'+($code-111)}
    elseif($code -ge 65 -and $code -le 90){$parts+=[string][char]$code}
    elseif(($code -ge 48 -and $code -le 57) -or ($code -ge 96 -and $code -le 105)){
        $numbers='ZERO','ONE','TWO','THREE','FOUR','FIVE','SIX','SEVEN','EIGHT','NINE'
        if($code -ge 96){$parts+='NUM_'+$numbers[$code-96]}else{$parts+=$numbers[$code-48]}
    }elseif($vk.ContainsKey($code)){$parts+=$vk[$code]}else{$parts+="VK_$code"}
    return $parts -join '+'
}
$seen=@{}
$rows=@(Import-Csv -LiteralPath $snapshot -Delimiter ([char]9) -Encoding UTF8| ForEach-Object {
    $source=$_.source
    if(!$source){$source="UE4SS[$($_.kind)]"}
    $chord=Get-Name $_.vk $_.mask
    $sig="$source/$chord"
    $seen[$sig]=1+$seen[$sig]
    [pscustomobject]@{Source=$source;Chord=$chord;Slot=$seen[$sig];Kind=$_.kind}
})
foreach($r in $rows) {
    if ($Key -and $Key -ne $r.Chord){continue}
    $others=@($rows |Where-Object {$_ -ne $r -and $_.Chord -eq $r.Chord} |ForEach-Object {$_.Source})
    if ($ConflictsOnly -and !$others.Count){continue}
    [pscustomobject]@{Source=$r.Source;Observed=$r.Chord;Callback=$r.Slot;PossibleOverlap=$others -join ', ';Status=$words.readOnly}
}

