@echo off
title Parar Muse
rem Dois cliques: para o muse.service e libera a GPU.
rem Ajuste aqui se a sua distro ou a pasta do clone forem outras.
set "DISTRO=Ubuntu-24.04"
set "SCRIPTS=~/llm-muse/muse-glimmer-5060ti/scripts"

wsl.exe -d %DISTRO% -- %SCRIPTS%/stop-muse.sh
pause
