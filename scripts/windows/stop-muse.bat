@echo off
title Stop Muse
rem Double-click: stops muse.service and frees the GPU.
rem Change these if your distro or clone folder is different.
set "DISTRO=Ubuntu-24.04"
set "SCRIPTS=~/llm-muse/muse-glimmer-5060ti/scripts"

wsl.exe -d %DISTRO% -- %SCRIPTS%/stop-muse.sh
pause
