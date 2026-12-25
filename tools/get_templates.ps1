# Fetches Godot's export templates for the installed version, once. EXPORT.bat calls this.
param([string]$Godot)
$ProgressPreference = "SilentlyContinue"
$version = (& $Godot --version | Select-Object -Last 1).Trim()
if ($version -notmatch '^(\d+\.\d+(?:\.\d+)?)\.(stable|rc\d+|beta\d+|dev\d+)') {
    Write-Host "Could not tell which Godot this is: $version"
    exit 1
}
$number = $Matches[1]
$kind = $Matches[2]
$folder = Join-Path $env:APPDATA "Godot\export_templates\$number.$kind"
if (Test-Path (Join-Path $folder "windows_release_x86_64.exe")) { exit 0 }
$url = "https://github.com/godotengine/godot/releases/download/$number-$kind/Godot_v$number-${kind}_export_templates.tpz"
$pack = Join-Path $env:TEMP "godot_templates.zip"
Write-Host "Downloading Godot's export templates (about 1 GB, only this once)..."
try {
    Invoke-WebRequest -Uri $url -OutFile $pack -UseBasicParsing
} catch {
    Write-Host "The download failed: $($_.Exception.Message)"
    Write-Host "Instead, open project.godot in Godot, choose Editor > Manage Export Templates > Download and Install, then run EXPORT.bat again."
    exit 1
}
New-Item -ItemType Directory -Force -Path $folder | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($pack)
foreach ($entry in $zip.Entries) {
    if ($entry.Name -like "windows_*x86_64*" -or $entry.Name -eq "version.txt") {
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $folder $entry.Name), $true)
    }
}
$zip.Dispose()
Remove-Item $pack
Write-Host "Templates installed."
exit 0
