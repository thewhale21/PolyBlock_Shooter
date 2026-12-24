@echo off
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
echo Preparing project...
"%GODOT%" --headless --path . --import > logs\import.log 2>&1
echo Starting Salient. This window closes when you quit the game.
"%GODOT%" --path . > logs\play.log 2>&1
