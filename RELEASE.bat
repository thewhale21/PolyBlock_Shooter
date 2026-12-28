@echo off
rem Saves everything to GitHub as a new version, which GitHub builds and publishes.
rem Use:  RELEASE.bat "What changed"
cd /d "%~dp0"
if "%~1"=="" (
	echo Say what changed, in quotes:  RELEASE.bat "Stage 15: installer"
	exit /b 1
)
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
echo Checking that the game starts...
call "%~dp0tools\prepare.bat"
if errorlevel 1 goto :broken
"%GODOT%" --headless --path . --quit-after 60 > logs\start.log 2>&1
findstr /c:"SCRIPT ERROR" /c:"Parse Error" /c:"Failed to load script" logs\start.log >nul && goto :broken
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\release.ps1" "%~1"
exit /b %errorlevel%

:broken
echo.
echo Not released: the game has script errors.
echo.
findstr /c:"SCRIPT ERROR" /c:"at: GDScript" logs\import.log logs\start.log
exit /b 1
