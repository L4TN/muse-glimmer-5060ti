# Stop Muse Glimmer. -ReleaseWsl also ends the keepalive so WSL2 can shut down and free its RAM.
param(
    [string]$Distro = 'Ubuntu-24.04',
    [string]$Repo = '~/llm-muse/muse-glimmer-5060ti',
    [switch]$ReleaseWsl
)
wsl.exe -d $Distro -- bash -lc "$Repo/scripts/stop-muse.sh"
if ($ReleaseWsl) {
    Get-CimInstance Win32_Process -Filter "Name='wsl.exe'" | Where-Object { $_.CommandLine -match 'muse-keepalive' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -ErrorAction SilentlyContinue }
}
