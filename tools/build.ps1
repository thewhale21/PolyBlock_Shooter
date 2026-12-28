# Builds the Windows game, a zip of it and, where Inno Setup is installed, an installer. EXPORT.bat and the GitHub release
# both use this, so what is tried at home is what is published.
param([Parameter(Mandatory = $true)][string]$Godot, [switch]$NeedInstaller)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Stop-Build([string]$why) {
    Write-Host ""
    Write-Host "The build stopped: $why"
    exit 1
}

# Runs a program, keeps what it prints in a file and gives back what it printed.
function Invoke-Logged([string]$program, [string]$line, [string]$log, [int]$seconds) {
    $errors = "$log.err"
    $p = Start-Process -FilePath $program -ArgumentList $line -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $errors
    $null = $p.Handle
    if (-not $p.WaitForExit($seconds * 1000)) {
        $p.Kill()
        Stop-Build "$program took longer than $seconds seconds. See $log"
    }
    $p.WaitForExit()
    Get-Content $errors | Add-Content $log
    Remove-Item $errors
    return [string](Get-Content $log -Raw)
}

if ((Get-Content "project.godot" -Raw) -notmatch 'config/version="([^"]+)"') { Stop-Build "project.godot has no config/version" }
$version = $Matches[1]
$trouble = 'SCRIPT ERROR|Parse Error|SHADER ERROR'
$logs = Join-Path $root "logs"
$export = Join-Path $root "export"
$stage = Join-Path $export "stage\PolyBlock Shooter"
$dist = Join-Path $export "release"
$exe = Join-Path $stage "PolyBlock Shooter.exe"
$serverStage = Join-Path $export "stage\PolyBlock Server"
$serverExe = Join-Path $serverStage "PolyBlock Server.exe"
foreach ($old in @((Join-Path $export "stage"), $dist)) { if (Test-Path $old) { Remove-Item $old -Recurse -Force } }
foreach ($folder in @($logs, $stage, $serverStage, $dist)) { New-Item -ItemType Directory -Force -Path $folder | Out-Null }
Set-Content -Path (Join-Path $export ".gdignore") -Value ""

& (Join-Path $PSScriptRoot "get_templates.ps1") $Godot
if ($LASTEXITCODE -ne 0) { Stop-Build "Godot's export files are missing" }

Write-Host "PolyBlock Shooter $version"
Write-Host "Preparing project..."
# Twice: in a fresh copy the first pass does not know every script yet and complains about it.
$null = Invoke-Logged $Godot '--headless --path . --import' (Join-Path $logs "import.log") 900
$said = Invoke-Logged $Godot '--headless --path . --import' (Join-Path $logs "import.log") 900
if ($said -match $trouble) {
    $said -split "`n" | Where-Object { $_ -match "$trouble|at: GDScript" } | ForEach-Object { Write-Host $_ }
    Stop-Build "the project has errors. See logs\import.log"
}

Write-Host "Building..."
$said = Invoke-Logged $Godot "--headless --path . --export-release `"Windows Desktop`" `"$exe`"" (Join-Path $logs "export.log") 900
if (-not (Test-Path $exe)) { Stop-Build "no program came out. See logs\export.log" }
if ($said -match $trouble) { Stop-Build "the export has errors. See logs\export.log" }
Copy-Item "mods" $stage -Recurse
Copy-Item "tools\icon.ico" $stage
Copy-Item "docs\THIRD_PARTY.txt" $stage
Copy-Item "docs\MODDING.md" (Join-Path $stage "mods\MODDING.md")

Write-Host "Starting it once to see that it runs..."
$said = Invoke-Logged $exe "--headless --quit-after 200 --log-file `"$(Join-Path $logs 'firstrun_game.log')`"" (Join-Path $logs "firstrun.log") 180
$own = Join-Path $logs "firstrun_game.log"
if (Test-Path $own) { $said += [string](Get-Content $own -Raw) }
if ($said -match "$trouble|Missing file:|Failed loading resource") { Stop-Build "the finished game reports errors. See logs\firstrun.log" }

Write-Host "Building the server..."
$said = Invoke-Logged $Godot "--headless --path . --export-release `"Windows Server`" `"$serverExe`"" (Join-Path $logs "export_server.log") 900
if (-not (Test-Path $serverExe)) { Stop-Build "no server came out. See logs\export_server.log" }
if ($said -match $trouble) { Stop-Build "the server's export has errors. See logs\export_server.log" }
Copy-Item "mods" $serverStage -Recurse
Copy-Item "tools\icon.ico" $serverStage
Copy-Item "tools\server.cfg" $serverStage
Copy-Item "tools\Start server.bat" $serverStage
Copy-Item "docs\SERVER.md" (Join-Path $serverStage "Read me.txt")
Copy-Item "docs\THIRD_PARTY.txt" $serverStage

Write-Host "Starting the server once to see that it runs..."
$own = Join-Path $logs "firstrun_server_game.log"
if (Test-Path $own) { Remove-Item $own }
$said = Invoke-Logged $serverExe "--headless --quit-after 300 --log-file `"$own`"" (Join-Path $logs "firstrun_server.log") 180
if (Test-Path $own) { $said += [string](Get-Content $own -Raw) }
if ($said -match "$trouble|Missing file:|Failed loading resource") { Stop-Build "the finished server reports errors. See logs\firstrun_server.log" }
if ($said -notmatch "is running on port") { Stop-Build "the finished server did not start listening. See logs\firstrun_server_game.log" }
if ($said -notmatch "Change the settings at") { Stop-Build "the finished server did not open its settings page. See logs\firstrun_server_game.log" }

Write-Host "Packing..."
Compress-Archive -Path $stage -DestinationPath (Join-Path $dist "PolyBlock-Shooter-Windows.zip")
Compress-Archive -Path $serverStage -DestinationPath (Join-Path $dist "PolyBlock-Server-Windows.zip")

$iscc = $null
$found = Get-Command "iscc.exe" -ErrorAction SilentlyContinue
if ($found) { $iscc = $found.Source }
foreach ($place in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, (Join-Path $env:LOCALAPPDATA "Programs"))) {
    foreach ($edition in @("Inno Setup 7", "Inno Setup 6")) {
        if (-not $iscc -and $place) {
            $guess = Join-Path $place "$edition\ISCC.exe"
            if (Test-Path $guess) { $iscc = $guess }
        }
    }
}
if ($iscc) {
    Write-Host "Making the installers..."
    & $iscc "/Qp" "/DVersion=$version" "/DStage=$stage" "/O$dist" (Join-Path $PSScriptRoot "installer.iss")
    if ($LASTEXITCODE -ne 0) { Stop-Build "the installer could not be made" }
    & $iscc "/Qp" "/DVersion=$version" "/DStage=$serverStage" "/O$dist" (Join-Path $PSScriptRoot "server.iss")
    if ($LASTEXITCODE -ne 0) { Stop-Build "the server's installer could not be made" }
} elseif ($NeedInstaller) {
    Stop-Build "Inno Setup is not installed"
} else {
    Write-Host "No installer this time: that needs Inno Setup (winget install --id JRSoftware.InnoSetup -e)."
}

# A copy to play here. Anything the player has added to it stays.
$play = Join-Path $export "PolyBlock Shooter"
New-Item -ItemType Directory -Force -Path $play | Out-Null
Copy-Item (Join-Path $stage "*") $play -Recurse -Force
Write-Host ""
Write-Host "Done. To play:  export\PolyBlock Shooter\PolyBlock Shooter.exe"
Write-Host "To share, in export\release:"
Get-ChildItem $dist | ForEach-Object { Write-Host ("  {0}  {1:N0} MB" -f $_.Name, ($_.Length / 1MB)) }
exit 0
