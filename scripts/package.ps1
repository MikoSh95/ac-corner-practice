# Builds CornerPractice-<version>.zip ready to drag-and-drop onto Content Manager.
# Usage:  .\scripts\package.ps1            (uses VERSION from manifest.ini)
#         .\scripts\package.ps1 0.3.0      (explicit version)
param([string]$Version = "")

$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
$manifest = Join-Path $repo "lua\CornerPractice\manifest.ini"

if (-not $Version) {
    $Version = (Select-String -Path $manifest -Pattern '^VERSION\s*=\s*(.+)$').Matches.Groups[1].Value.Trim()
}
if (-not $Version) { throw "Could not read VERSION from manifest.ini" }

$zipName = "CornerPractice-$Version.zip"
$zipPath = Join-Path $repo $zipName
$stage = Join-Path $env:TEMP "corner-practice-stage"

Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path "$stage\apps\lua\CornerPractice" -Force | Out-Null
Copy-Item "$repo\lua\CornerPractice\*" "$stage\apps\lua\CornerPractice\" -Force

Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$stage\apps" -DestinationPath $zipPath -CompressionLevel Optimal
Remove-Item $stage -Recurse -Force

Write-Host "Created $zipPath"
Write-Host "Drag it onto the Content Manager window to install."
