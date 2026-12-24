@echo off
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
echo Preparing project...
"%GODOT%" --headless --path . --import > logs\import.log 2>&1
if exist logs\selftest.txt del logs\selftest.txt
echo Running a 4 minute battle at high speed...
"%GODOT%" --headless --path . -- --selftest > logs\check.log 2>&1
echo.
if exist logs\selftest.txt (type logs\selftest.txt) else (echo The test did not finish. Details are in logs\check.log)
echo.
pause
