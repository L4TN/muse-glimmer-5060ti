@echo off
title Start Muse
rem Double-click: keeps WSL2 running, starts muse.service and waits until it is ready.
rem Change these if your distro or clone folder is different.
set "DISTRO=Ubuntu-24.04"
set "SCRIPTS=~/llm-muse/muse-glimmer-5060ti/scripts"

rem WSL2 shuts down when no Windows process uses it: keep a hidden one attached.
wsl.exe -d %DISTRO% -- pgrep -f "^muse-keepalive" >nul 2>&1
if errorlevel 1 start "" conhost.exe --headless wsl.exe -d %DISTRO% -- bash -c "exec -a muse-keepalive sleep infinity"

echo Starting Muse, this takes about 1 minute...
wsl.exe -d %DISTRO% -- %SCRIPTS%/start-muse.sh
if errorlevel 1 (echo. & echo Muse did not start. See the messages above.) else (echo. & echo Ready: http://127.0.0.1:18080/)
pause
