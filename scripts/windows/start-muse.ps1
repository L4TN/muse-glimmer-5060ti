# Start Muse Glimmer (muse.service -> Docker inside WSL2) from Windows and keep WSL2 alive.
# API: http://127.0.0.1:18080/v1
#   .\start-muse.ps1 [-Distro Ubuntu-24.04] [-Repo ~/llm-muse/muse-glimmer-5060ti] [-Trace]
param(
    [string]$Distro = 'Ubuntu-24.04',
    [string]$Repo = '~/llm-muse/muse-glimmer-5060ti',
    [switch]$Trace
)
$ErrorActionPreference = 'Stop'

# WSL2 stops its VM when no Windows process is attached to it: hold one, headless (no window).
$alive = Get-CimInstance Win32_Process -Filter "Name='wsl.exe'" | Where-Object { $_.CommandLine -match 'muse-keepalive' }
if (-not $alive) {
    Start-Process conhost.exe -ArgumentList "--headless wsl.exe -d $Distro -- bash -c 'exec -a muse-keepalive sleep infinity'" -WindowStyle Hidden
}

$envPrefix = if ($Trace) { 'MUSE_TRACE=1 ' } else { '' }
wsl.exe -d $Distro -- bash -lc "${envPrefix}$Repo/scripts/start-muse.sh"
if ($LASTEXITCODE -ne 0) { throw "start-muse.sh failed (exit $LASTEXITCODE). Log: wsl -d $Distro -- tail -50 ~/llm-muse/bel-server.log" }
Write-Host 'Muse Glimmer pronto em http://127.0.0.1:18080/v1'
