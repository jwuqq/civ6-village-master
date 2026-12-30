param([string]$ModsRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization VI\Mods"),[switch]$Restore)
$ErrorActionPreference='Stop'
$dest=Join-Path $ModsRoot 'VillageLens\VillageLens.lua'
$src=Join-Path $PSScriptRoot 'Mod\VillageLens\VillageLens.lua'
$old='674C079D3E758BC860CCB8ECA8B2D049AFEF24D2B6ED98D00392BB2D888B7D17'
$backup=Join-Path $PSScriptRoot 'VillageLens-v05.bak'
$new=(Get-FileHash -LiteralPath $src).Hash
$current=(Get-FileHash -LiteralPath $dest).Hash
if ($Restore) {
    if ($current -ne $new -or (Get-FileHash -LiteralPath $backup).Hash -ne $old) { throw 'Unexpected version; stopped.' }
    $src=$backup
    $new=$old
} else {
    if ($current -eq $new) { Write-Host 'Already updated'; return }
    if ($current -ne $old -and $current -ne 'C346DFA84592AA4FC5B988678D4865B8456F5A8D533F2DB03CADBFE7F8E6877F') { throw 'Unknown version; stopped.' }
    if ($current -eq $old -and -not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $dest -Destination $backup }
    if ((Get-FileHash -LiteralPath $backup).Hash -ne $old) { throw 'Invalid backup.' }
}
$temp=Join-Path (Split-Path $dest) ('VL-'+[guid]::NewGuid().ToString()+'.tmp')
[IO.File]::Copy($src,$temp,$false)
if ((Get-FileHash -LiteralPath $temp).Hash -ne $new -or (Get-FileHash -LiteralPath $dest).Hash -ne $current) { throw 'File mismatch.' }
[IO.File]::Replace($temp,$dest,($temp+'.previous'))
if ((Get-FileHash -LiteralPath $dest).Hash -ne $new) {throw 'Verification failed.'}
Write-Host 'Verified. Reload the first-turn test save.'
