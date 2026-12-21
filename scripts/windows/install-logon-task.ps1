# Create a Windows logon task that boots WSL2 and keeps it alive, so an enabled muse.service starts
# with Windows. Run in a normal (non-admin) PowerShell. Remove with -Remove.
param(
    [string]$Distro = 'Ubuntu-24.04',
    [string]$TaskName = 'Muse Glimmer (WSL2)',
    [switch]$Remove
)
if ($Remove) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Removed task '$TaskName'"; return
}
$action = New-ScheduledTaskAction -Execute 'conhost.exe' `
    -Argument "--headless wsl.exe -d $Distro -- bash -c 'exec -a muse-keepalive sleep infinity'"
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings `
    -Description 'Boots WSL2 at logon and keeps it running; systemd then starts muse.service (Muse Glimmer on 127.0.0.1:18080).' -Force | Out-Null
Write-Host "Task '$TaskName' registered (runs at logon)."
