@echo off
rem Saves everything to GitHub as a new version, which GitHub builds and publishes.
rem Use:  RELEASE.bat "What changed"
cd /d "%~dp0"
if "%~1"=="" (
	echo Say what changed, in quotes:  RELEASE.bat "Stage 15: installer"
	exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\release.ps1" "%~1"
exit /b %errorlevel%
