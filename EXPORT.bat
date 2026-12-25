@echo off
rem Builds a Windows version that runs without Godot, in export\PolyBlock Shooter.
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\get_templates.ps1" "%GODOT%"
if errorlevel 1 (
	pause
	exit /b 1
)
echo Preparing project...
"%GODOT%" --headless --path . --import > logs\import.log 2>&1
set "OUT=export\PolyBlock Shooter"
if not exist "%OUT%" mkdir "%OUT%"
type nul > export\.gdignore
echo Building...
"%GODOT%" --headless --path . --export-release "Windows Desktop" "%OUT%\PolyBlock Shooter.exe" > logs\export.log 2>&1
if not exist "%OUT%\PolyBlock Shooter.exe" (
	echo The build did not work. Details are in logs\export.log
	pause
	exit /b 1
)
xcopy /e /i /y /q mods "%OUT%\mods" >nul
echo.
echo Done. Zip the folder "%OUT%" to share the game. Whoever gets it runs PolyBlock Shooter.exe.
echo Windows may warn about an unknown publisher the first time, because the program is not signed.
pause
