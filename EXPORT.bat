@echo off
rem Builds the Windows game here, in export\. RELEASE.bat has GitHub do the same for everybody else.
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\build.ps1" "%GODOT%"
echo.
pause
