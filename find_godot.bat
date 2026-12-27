@echo off
rem Sets GODOT to a Godot 4 executable. Looks at an existing GODOT variable, this folder, winget, Downloads and
rem PATH, and downloads it if there is none.
if defined GODOT if exist "%GODOT%" exit /b 0
set "GODOT="
for %%D in ("%~dp0." "%LOCALAPPDATA%\Microsoft\WinGet\Packages" "%USERPROFILE%\Downloads" "%USERPROFILE%\Desktop") do call :scan "%%~D"
if not defined GODOT for /f "delims=" %%F in ('where godot 2^>nul') do set "GODOT=%%F"
if defined GODOT exit /b 0
rem Not installed: fetch it into this folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\get_godot.ps1"
call :scan "%~dp0."
if defined GODOT exit /b 0
echo.
echo Godot 4 could not be fetched. Download it from https://godotengine.org/download/windows, unzip it into this folder
echo and try again.
echo.
pause
exit /b 1

:scan
if defined GODOT exit /b 0
if not exist "%~1" exit /b 0
for /f "delims=" %%F in ('dir /b /s /a-d "%~1\Godot_v4*console.exe" 2^>nul') do set "GODOT=%%F"
exit /b 0
