# Saves the work to GitHub as a new version. GitHub then builds the game and the installer and publishes them.
param([Parameter(Mandatory = $true)][string]$Message)
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Stop-Release([string]$why) {
    Write-Host ""
    Write-Host "Not released: $why"
    exit 1
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Stop-Release "git is not installed" }
git fetch --tags --quiet
if ($LASTEXITCODE -ne 0) { Stop-Release "GitHub could not be reached" }
$file = Join-Path $root "project.godot"
$text = [System.IO.File]::ReadAllText($file)
if ($text -notmatch 'config/version="(\d+)\.(\d+)\.(\d+)"') { Stop-Release "project.godot has no config/version" }
$major = [int]$Matches[1]
$minor = [int]$Matches[2]
$patch = [int]$Matches[3]
$was = "$major.$minor.$patch"
# A version that is out already gets the next number along.
while (git tag -l "v$major.$minor.$patch") { $patch++ }
$version = "$major.$minor.$patch"
if ($version -ne $was) {
    $text = $text.Replace("config/version=`"$was`"", "config/version=`"$version`"")
    [System.IO.File]::WriteAllText($file, $text, (New-Object System.Text.UTF8Encoding($false)))
}
git add -A
if ($LASTEXITCODE -ne 0) { Stop-Release "git could not add the files" }
git diff --cached --quiet
if ($LASTEXITCODE -ne 0) {
    git commit --quiet -m $Message
    if ($LASTEXITCODE -ne 0) { Stop-Release "git could not commit" }
}
git push origin HEAD
if ($LASTEXITCODE -ne 0) { Stop-Release "git could not push. Your work is committed here; run this again when it is sorted out" }
git tag -a "v$version" -m $Message
if ($LASTEXITCODE -ne 0) { Stop-Release "git could not make the tag v$version" }
git push origin "v$version"
if ($LASTEXITCODE -ne 0) {
    git tag -d "v$version" | Out-Null
    Stop-Release "git could not push the tag"
}
Write-Host ""
Write-Host "Version $version is on its way. GitHub takes about ten minutes to build it."
Write-Host "Progress:  https://github.com/thewhale21/PolyBlock_Shooter/actions"
Write-Host "Download:  https://github.com/thewhale21/PolyBlock_Shooter/releases/latest"
exit 0
