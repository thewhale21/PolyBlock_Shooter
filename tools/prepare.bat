@echo off
rem Has Godot read the project, with GODOT set by find_godot.bat. Gives 1 when a script has errors, which would leave the game
rem on a grey screen. After an update the first pass meets new scripts and may complain about them, so it gets three tries.
for /l %%N in (1,1,3) do (
	"%GODOT%" --headless --path "%~dp0.." --import > "%~dp0..\logs\import.log" 2>&1
	findstr /c:"SCRIPT ERROR" /c:"Parse Error" /c:"Failed to load script" "%~dp0..\logs\import.log" >nul || goto :fine
)
exit /b 1

:fine
exit /b 0
