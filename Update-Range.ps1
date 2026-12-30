param([string]$ModsRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization VI\Mods"),[switch]$Restore)
$ErrorActionPreference='Stop'
$old=@{
 'VillageLens.xml'='E6BA8B3FEE657BED1978FDF4B90D54F2E40AA9A8AC2C8CDA02628A48A036661B'
 'VillageLens.lua'='3D965F9462460F2F819CFE23C541D36CCF81093BBFDD53883FC815D89DD80DE6'
 'VLForecast.lua'='2D805E12B318587315325004D300686939A6C70804E4FEF427202277DE5F2B32'
}
$jobs=foreach($file in $old.Keys) {
 $dest=Join-Path $ModsRoot "VillageLens\$file"
 $src=Join-Path $PSScriptRoot "Mod\VillageLens\$file"
 $backup=Join-Path $PSScriptRoot "auto2-$file.bak"
 $from=$old[$file]
 $to=(Get-FileHash -LiteralPath $src).Hash
 if($Restore){$from,$to=$to,$from; $src=$backup}
 $current=(Get-FileHash -LiteralPath $dest).Hash
 if($current -eq $to){continue}
 if($current -ne $from){throw "Unknown version: $file"}
 if(!$Restore -and !(Test-Path -LiteralPath $backup)){Copy-Item -LiteralPath $dest -Destination $backup}
 if((Get-FileHash -LiteralPath $backup).Hash -ne $old[$file]){throw 'Backup mismatch'}
 [pscustomobject]@{Target=$dest;Source=$src;Before=$from;After=$to}
}
foreach($job in $jobs){
 $temp=$job.Target+'.'+[guid]::NewGuid().ToString()+'.tmp'
 [IO.File]::Copy($job.Source,$temp,$false)
 if((Get-FileHash -LiteralPath $temp).Hash -ne $job.After -or (Get-FileHash -LiteralPath $job.Target).Hash -ne $job.Before){throw 'File changed'}
 [IO.File]::Replace($temp,$job.Target,($temp+'.previous'))
 if((Get-FileHash -LiteralPath $job.Target).Hash -ne $job.After){throw 'Verification failed'}
}
Write-Host 'Verified. Reload the test save.'
