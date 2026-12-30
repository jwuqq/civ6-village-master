param([string]$ModsRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization VI\Mods"))
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'Mod\VillageLens'
$dest = Join-Path $ModsRoot 'VillageLens'
if (-not (Test-Path -LiteralPath $ModsRoot -PathType Container)) { throw "Mods folder missing: $ModsRoot" }
if (Test-Path -LiteralPath $dest) { throw "Existing installation left untouched: $dest" }
$files = Get-ChildItem -LiteralPath $source -File
if ($files.Count -lt 10 -or -not (Test-Path -LiteralPath (Join-Path $source 'VillageLens.modinfo'))) { throw 'Incomplete package' }
New-Item -ItemType Directory -Path $dest | Out-Null
foreach ($f in $files) {
    $target = Join-Path $dest $f.Name
    Copy-Item -LiteralPath $f.FullName -Destination $target -ErrorAction Stop
    if ((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $f.FullName).Hash) { throw "Verification failed: $target" }
}
Write-Host "Verified $($files.Count) files: $dest"
