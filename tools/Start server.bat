@echo off
title PolyBlock Server
cd /d "%~dp0"
rem With "quiet" the settings page is not opened. Starting with Windows uses that.
set "SHOW=-- --open"
if /i "%~1"=="quiet" set "SHOW="
echo Close this window to stop the server.
echo.
if exist "PolyBlock Server.console.exe" (
	"PolyBlock Server.console.exe" --headless %SHOW%
) else (
	start "" /wait "PolyBlock Server.exe" --headless %SHOW%
)
echo.
echo The server has stopped.
pause
