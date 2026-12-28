@echo off
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
echo Preparing project...
call "%~dp0tools\prepare.bat"
if errorlevel 1 (
	echo.
	echo The game cannot start, because one of its scripts has an error:
	echo.
	findstr /c:"SCRIPT ERROR" /c:"at: GDScript" logs\import.log
	echo.
	echo Everything Godot said is in logs\import.log
	echo.
	pause
	exit /b 1
)
echo Starting PolyBlock Shooter. Closes when you quit the game.
"%GODOT%" --path . > logs\play.log 2>&1
