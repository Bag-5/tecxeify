#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Stops and removes the AppName services.

.NOTES
  Deliberately does NOT delete %ProgramData%\AppName (config, logs, data).
  Remove that directory manually only if you really mean it.
#>
param(
    [string]$AppName = "AppName"
)

$Nssm = Join-Path $PSScriptRoot "tools\nssm.exe"
function Invoke-Nssm([string[]]$NssmArgs) {
    Start-Process -FilePath $Nssm -ArgumentList $NssmArgs -Wait -NoNewWindow
}

foreach ($svc in @("$AppName-API", "$AppName-Web", "$AppName-Agent")) {
    if (Get-Service $svc -ErrorAction SilentlyContinue) {
        Stop-Service $svc -ErrorAction SilentlyContinue
        Invoke-Nssm @("remove", $svc, "confirm")
        Write-Host "Removed $svc"
    }
}
Write-Host "User data preserved at $env:ProgramData\$AppName"
