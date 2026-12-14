# Registers the OfficeGuard supervisor to run as SYSTEM at every boot and restart if it ever stops.
param([Parameter(Mandatory = $true)][string]$Exe)
$ErrorActionPreference = "Stop"
$action    = New-ScheduledTaskAction -Execute $Exe -Argument "supervisor"
$trigger   = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings  = New-ScheduledTaskSettingsSet -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) `
             -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
             -StartWhenAvailable -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName "OfficeGuard" -Action $action -Trigger $trigger -Principal $principal `
    -Settings $settings -Description "OfficeGuard device monitoring (company IT policy)" -Force | Out-Null
Start-ScheduledTask -TaskName "OfficeGuard"
Write-Output "OfficeGuard task registered"
