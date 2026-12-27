# Downloads Godot into this folder, once, for people who have not installed it. PLAY.bat and the GitHub build use this.
param([string]$Number = "4.8", [string]$Kind = "stable")
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$root = Split-Path -Parent $PSScriptRoot
$name = "Godot_v$Number-${Kind}_win64.exe.zip"
$url = "https://github.com/godotengine/godot/releases/download/$Number-$Kind/$name"
$pack = Join-Path $env:TEMP $name
Write-Host "Downloading Godot $Number, the engine the game runs on (only this once)..."
try {
    Invoke-WebRequest -Uri $url -OutFile $pack -UseBasicParsing
    Expand-Archive -Path $pack -DestinationPath $root -Force
    Remove-Item $pack
} catch {
    Write-Host "That did not work: $($_.Exception.Message)"
    exit 1
}
if (-not (Get-ChildItem -Path $root -Filter "Godot_v$Number*console.exe")) {
    Write-Host "The download did not contain what was expected."
    exit 1
}
Write-Host "Godot is ready."
exit 0
