@echo off
cd /d "%~dp0"
echo Making the radio voices. This takes a minute or two and only needs doing once.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\make_voices.ps1"
echo.
echo Start the game with PLAY.bat to hear them.
pause
