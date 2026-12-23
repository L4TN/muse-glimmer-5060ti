@echo off
title Ligar Muse
rem Dois cliques: mantem o WSL2 ligado, inicia o muse.service e espera ficar pronto.
rem Ajuste aqui se a sua distro ou a pasta do clone forem outras.
set "DISTRO=Ubuntu-24.04"
set "SCRIPTS=~/llm-muse/muse-glimmer-5060ti/scripts"

rem O WSL2 desliga quando nenhum processo do Windows o usa: deixa um escondido segurando.
wsl.exe -d %DISTRO% -- pgrep -f "^muse-keepalive" >nul 2>&1
if errorlevel 1 start "" conhost.exe --headless wsl.exe -d %DISTRO% -- bash -c "exec -a muse-keepalive sleep infinity"

echo Ligando o Muse, leva cerca de 1 minuto...
wsl.exe -d %DISTRO% -- %SCRIPTS%/start-muse.sh
if errorlevel 1 (echo. & echo O Muse nao subiu. Veja as mensagens acima.) else (echo. & echo Pronto: http://127.0.0.1:18080/)
pause
