#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Stops and removes the AppName services.

.NOTES
  Deliberately does NOT delete %ProgramData%\AppName (config, logs, data).
  Remove that directory manually only if you really mean it.
#>
[CmdletBinding()]
param(
    [string]$AppName = "AppName"
)

$Nssm = Join-Path $PSScriptRoot "tools\nssm.exe"
if (-not (Test-Path -LiteralPath $Nssm)) {
    throw "nssm.exe not found at $Nssm - it is required to remove the services (download from https://nssm.cc/release/nssm-2.24.zip)."
}

function Invoke-Nssm {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $quoted = foreach ($a in $Arguments) {
        if ($a -eq "") { '""' }
        elseif ($a -match '[\s"]') { '"' + ($a -replace '"', '\"') + '"' }
        else { $a }
    }
    # Start-Process -Wait avoids PowerShell console-encoding errors with native exes.
    $proc = Start-Process -FilePath $Nssm -ArgumentList $quoted -Wait -NoNewWindow -PassThru
    return $proc.ExitCode
}

foreach ($svc in @("$AppName-Agent", "$AppName-Web", "$AppName-API")) {
    if (Get-Service -Name $svc -ErrorAction SilentlyContinue) {
        Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
        $code = Invoke-Nssm -Arguments @("remove", $svc, "confirm")
        if ($code -eq 0) {
            Write-Host "Removed $svc"
        } else {
            Write-Warning "nssm remove $svc exited with code $code - check 'Get-Service $svc' and 'sc.exe delete $svc'"
        }
    } else {
        Write-Host "Not installed: $svc"
    }
}
Write-Host "User data preserved at $env:ProgramData\$AppName"
