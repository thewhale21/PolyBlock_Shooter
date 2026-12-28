@echo off
cd /d "%~dp0"
call "%~dp0find_godot.bat"
if errorlevel 1 exit /b 1
echo Preparing project...
call "%~dp0tools\prepare.bat"
if errorlevel 1 (
	echo A script has an error, so nothing can be tested:
	findstr /c:"SCRIPT ERROR" /c:"at: GDScript" logs\import.log
	pause
	exit /b 1
)
if exist logs\selftest.txt del logs\selftest.txt
echo Testing every map, mode and vehicle at high speed. This takes about three minutes...
"%GODOT%" --headless --path . -- --selftest > logs\check.log 2>&1
echo.
if exist logs\selftest.txt (type logs\selftest.txt) else (echo The test did not finish. Details are in logs\check.log)
echo.
echo Now taking pictures of every map. A window opens for about a minute; leave it alone until it closes.
if exist logs\photos.txt del logs\photos.txt
"%GODOT%" --path . -- --photos > logs\photos.log 2>&1
if exist logs\photos.txt (type logs\photos.txt) else (echo The pictures did not finish. Details are in logs\photos.log)
echo Now timing the picture at low settings, twice. Two windows open for about 40 seconds each; leave them alone.
if exist logs\bench.txt del logs\bench.txt
"%GODOT%" --path . --rendering-method forward_plus -- --bench > logs\bench_full.log 2>&1
"%GODOT%" --path . --rendering-method mobile -- --bench > logs\bench_light.log 2>&1
if exist logs\bench.txt (type logs\bench.txt) else (echo The timing did not finish. Details are in logs\bench_full.log)
findstr /c:"SCRIPT ERROR" /c:"Parse Error" /c:"SHADER ERROR" logs\import.log logs\check.log logs\photos.log logs\bench_full.log logs\bench_light.log >nul && echo Script errors were found. Details are in the logs folder.
echo.
pause
