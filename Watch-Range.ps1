param([string]$LogRoot=(Join-Path $HOME "AppData\Local\Firaxis Games\Sid Meier's Civilization VI\Logs"), [double]$Minutes=20)
$ErrorActionPreference='Stop'
$path=Join-Path $LogRoot 'Lua.log'
$deadline=(Get-Date).AddMinutes($Minutes)
$offset=0
$created=0
if(Test-Path -LiteralPath $path){
 $item=Get-Item -LiteralPath $path
 $offset=$item.Length
 $created=$item.CreationTimeUtc.Ticks
}
$lines=New-Object 'System.Collections.Generic.List[string]'
$tail=''
$armed=$false
Write-Host 'Load the original turn-one range save and enter the map. Waiting for mixed1...'
while((Get-Date) -lt $deadline){
 Start-Sleep -Seconds 1
 if(!(Test-Path -LiteralPath $path)){ $offset=0; $tail='';continue }
 $item=Get-Item -LiteralPath $path
 if($item.Length -lt $offset -or $item.CreationTimeUtc.Ticks -ne $created){
   $offset=0; $tail=''; $created=$item.CreationTimeUtc.Ticks
 }
 if($item.Length -eq $offset){continue}
 try {
   $stream=[IO.File]::Open($path,'Open','Read',[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
 } catch [IO.IOException] {continue}
 try {
   $stream.Position=$offset
   $reader=New-Object IO.StreamReader($stream)
   $chunk=$tail+$reader.ReadToEnd()
   $offset=$stream.Position
 } finally {$stream.Dispose()}
 $parts=$chunk.Split([char]10)
 $tail=$parts[-1]
 for($i=0;$i -lt $parts.Length-1;$i++){
   $line=$parts[$i].TrimEnd()
   if($line -match 'VL\|UI ready\|mixed1'){ $armed=$true }
   if(!$armed -or $line -notmatch 'VL\|'){continue}
   $lines.Add($line)
   Write-Host $line
   if($line -match 'VL\|AUTO\|[^|]+\|\d+\|\d+$'){$deadline=Get-Date;break}
 }
}
if(!$lines.Count){throw 'No mixed1 UI marker. Check the loaded version and Lua.log.'}
$dir=New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot ('snapshot\Mixed-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')))
$out=Join-Path $dir.FullName 'Lua.log'
$lines | Set-Content -LiteralPath $out -Encoding UTF8
Write-Host "Log saved: $out"
if(Get-Command python -ErrorAction SilentlyContinue){
 & python -B (Join-Path $PSScriptRoot 'mixed_report.py') $out --csv (Join-Path $dir.FullName 'results.csv')
}

