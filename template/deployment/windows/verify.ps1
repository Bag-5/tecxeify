#Requires -Version 5.1
<#
.SYNOPSIS
  Verifies the AppName services are installed, running and answering HTTP.

.DESCRIPTION
  Exit code 0 when every required check passes, 1 otherwise.
  Does not require elevation:
    powershell -ExecutionPolicy Bypass -File .\verify.ps1
#>
[CmdletBinding()]
param(
    [string]$AppName = "AppName",
    [int]$ApiPort = 8001,
    [int]$WebPort = 3000,
    [string]$ApiHealthPath = "/health/live",
    [string]$WebHealthPath = "/login",
    [int]$TimeoutSeconds = 5
)

$LogDir = "$env:ProgramData\$AppName\logs"
$failed = 0

function Test-Url {
    param([string]$Url, [int]$TimeoutSec = 5)
    try {
        $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec $TimeoutSec -ErrorAction Stop
        return $r.StatusCode
    } catch {
        if ($_.Exception.Response) {
            return [int]$_.Exception.Response.StatusCode
        }
        return $null
    }
}

function Test-AppService {
    param([string]$Name, [string]$Url, [int]$TimeoutSec)
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $svc) {
        Write-Host "FAIL  $Name - service not installed"
        $script:failed++
        return
    }
    if ($svc.Status -ne "Running") {
        Write-Host "FAIL  $Name - status $($svc.Status)"
        $script:failed++
        return
    }
    $code = Test-Url -Url $Url -TimeoutSec $TimeoutSec
    if ($null -eq $code) {
        Write-Host "FAIL  $Name - running, but $Url did not respond"
        $script:failed++
        return
    }
    Write-Host "OK    $Name - running, $Url -> HTTP $code"
}

Write-Host "Checking $AppName services..."
Test-AppService -Name "$AppName-API" -Url "http://127.0.0.1:$ApiPort$ApiHealthPath" -TimeoutSec $TimeoutSeconds
Test-AppService -Name "$AppName-Web" -Url "http://127.0.0.1:$WebPort$WebHealthPath" -TimeoutSec $TimeoutSeconds

# Optional agent: report only, never fail verification when it isn't installed.
$agent = Get-Service -Name "$AppName-Agent" -ErrorAction SilentlyContinue
if ($agent) {
    Write-Host "INFO  $AppName-Agent - status $($agent.Status)"
}

if (-not (Test-Path -LiteralPath $LogDir)) {
    Write-Host "WARN  log directory missing: $LogDir"
}

if ($failed -gt 0) {
    Write-Host ""
    Write-Host "$failed check(s) failed. Recent logs ($LogDir):"
    foreach ($f in Get-ChildItem -Path $LogDir -Filter "*.log" -ErrorAction SilentlyContinue) {
        Write-Host "--- $($f.Name) (last 10 lines) ---"
        Get-Content -LiteralPath $f.FullName -Tail 10 -ErrorAction SilentlyContinue
    }
    exit 1
}

Write-Host "All checks passed."
exit 0
