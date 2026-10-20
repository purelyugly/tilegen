# Build script for TileGen Aseprite Extension
$ErrorActionPreference = "Stop"

$archiveZip = "TileGen.zip"
$extensionFile = "TileGen.aseprite-extension"

$filesToPack = @(
    "package.json",
    "tilegen.lua",
    "core.lua",
    "presets",
    "LICENSE",
    "README.md"
)

Write-Host "Packaging TileGen extension..." -ForegroundColor Cyan

if (Test-Path $archiveZip) { Remove-Item $archiveZip -Force }
if (Test-Path $extensionFile) { Remove-Item $extensionFile -Force }

Compress-Archive -Path $filesToPack -DestinationPath $archiveZip -Force
Move-Item -Path $archiveZip -Destination $extensionFile -Force

Write-Host "Done! Successfully generated $extensionFile" -ForegroundColor Green
