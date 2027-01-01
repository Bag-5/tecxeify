#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Installs the AppName Windows services via NSSM.

.DESCRIPTION
  Edit the config block below for your app, then run elevated:
    powershell -ExecutionPolicy Bypass -File .\install-services.ps1
    powershell -ExecutionPolicy Bypass -File .\install-services.ps1 -StartAgent

  NSSM binary: deployment\windows\tools\nssm.exe
  Get it from https://nssm.cc/release/nssm-2.24.zip (copy win64\nssm.exe into tools\).

  Note: services run under the service account and see the SYSTEM PATH, not
  your user PATH. Bare exe names are resolved on the current PATH and the
  resolved absolute path is registered with NSSM.
#>
[CmdletBinding()]
param(
    # Only install/start the agent/worker service when the app is enrolled.
    [switch]$StartAgent,
    [int]$HealthTimeoutSeconds = 30
)

# ---- EDIT THESE ----
$AppName       = "AppName"
$ApiPort       = 8001
$WebPort       = 3000
$InstallDir    = "C:\Program Files\AppName"   # where your web/api code lives
$ApiExe        = "python"                      # e.g. python, node, or a full path
$ApiArgs       = "-m uvicorn app.main:app --host 127.0.0.1 --port $ApiPort"
$WebExe        = "node"
$WebArgs       = "server.js"                   # e.g. your Next start entry / server.js
$ApiHealthPath = "/health/live"
$WebHealthPath = "/login"
# Agent/worker: leave empty unless you pass -StartAgent.
$AgentExe      = ""
$AgentArgs     = ""
$LogDir        = "$env:ProgramData\$AppName\logs"
# --------------------

$Nssm = Join-Path $PSScriptRoot "tools\nssm.exe"
if (-not (Test-Path -LiteralPath $Nssm)) {
    throw "nssm.exe not found at $Nssm - download from https://nssm.cc/release/nssm-2.24.zip and copy win64\nssm.exe into tools\"
}
if (-not (Test-Path -LiteralPath $InstallDir)) {
    throw "InstallDir not found: $InstallDir - build/place your web+api code there first."
}

function Resolve-Executable {
    param([string]$Exe)
    if ([System.IO.Path]::IsPathRooted($Exe)) {
        if (Test-Path -LiteralPath $Exe) { return $Exe }
        throw "Executable not found: $Exe"
    }
    $cmd = Get-Command $Exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) {
        throw "Executable '$Exe' was not found on PATH. Install it or set a full path in the config block."
    }
    return $cmd.Source
}

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Invoke-Nssm {
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [switch]$AllowFailure
    )
    # Start-Process -ArgumentList joins the array with spaces WITHOUT quoting,
    # so quote every argument that contains whitespace (DisplayName,
    # AppParameters, "C:\Program Files\..." paths) ourselves.
    $quoted = foreach ($a in $Arguments) {
        if ($a -eq "") { '""' }
        elseif ($a -match '[\s"]') { '"' + ($a -replace '"', '\"') + '"' }
        else { $a }
    }
    # Start-Process -Wait avoids PowerShell console-encoding errors with native exes.
    $proc = Start-Process -FilePath $Nssm -ArgumentList $quoted -Wait -NoNewWindow -PassThru
    if ($proc.ExitCode -ne 0 -and -not $AllowFailure) {
        throw "nssm $($Arguments[0]) $($Arguments[1]) failed with exit code $($proc.ExitCode)"
    }
    return $proc.ExitCode
}

function Install-Service {
    param(
        [string]$Name,
        [string]$DisplayName,
        [string]$Exe,
        [string]$Arguments,
        [string]$WorkingDir,
        [string[]]$EnvExtras = @()
    )
    # Idempotent re-install: stop/remove may fail when the service doesn't exist yet.
    Invoke-Nssm -Arguments @("stop", $Name) -AllowFailure | Out-Null
    Invoke-Nssm -Arguments @("remove", $Name, "confirm") -AllowFailure | Out-Null
    Invoke-Nssm -Arguments @("install", $Name, $Exe) | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "DisplayName", $DisplayName) | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "Description", "$DisplayName (AppName desktop stack)") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppParameters", $Arguments) | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppDirectory", $WorkingDir) | Out-Null
    # Separate stdout/stderr files: NSSM warns against pointing both at one file.
    Invoke-Nssm -Arguments @("set", $Name, "AppStdout", "$LogDir\$Name.out.log") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppStderr", "$LogDir\$Name.err.log") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppRotateFiles", "1") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppRotateBytes", "10485760") | Out-Null  # 10 MB
    Invoke-Nssm -Arguments @("set", $Name, "Start", "SERVICE_AUTO_START") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppExit", "Default", "Restart") | Out-Null
    Invoke-Nssm -Arguments @("set", $Name, "AppRestartDelay", "10000") | Out-Null    # 10s
    if ($EnvExtras.Count -gt 0) {
        # One call: each "nssm set ... AppEnvironmentExtra" REPLACES the whole value.
        Invoke-Nssm -Arguments (@("set", $Name, "AppEnvironmentExtra") + $EnvExtras) | Out-Null
    }
}

function Test-ServiceUrl {
    param([string]$Url, [int]$TimeoutSeconds)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        try {
            Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop | Out-Null
            return $true
        } catch {
            # Any HTTP response (even 4xx) means the service is listening.
            if ($_.Exception.Response) { return $true }
        }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Show-ServiceDiagnostic {
    param([string]$ServiceName)
    $svc = Get-Service $ServiceName -ErrorAction SilentlyContinue
    if ($svc) { Write-Host "  $ServiceName status: $($svc.Status)" }
    foreach ($f in Get-ChildItem -Path $LogDir -Filter "$ServiceName.*.log" -ErrorAction SilentlyContinue) {
        Write-Host "  --- last lines of $($f.Name) ---"
        Get-Content -LiteralPath $f.FullName -Tail 20 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  $_" }
    }
}

$ApiExe = Resolve-Executable -Exe $ApiExe
$WebExe = Resolve-Executable -Exe $WebExe

Install-Service -Name "$AppName-API" -DisplayName "$AppName API" `
    -Exe $ApiExe -Arguments $ApiArgs -WorkingDir $InstallDir

Install-Service -Name "$AppName-Web" -DisplayName "$AppName Web" `
    -Exe $WebExe -Arguments $WebArgs -WorkingDir $InstallDir `
    -EnvExtras @("NEXT_PUBLIC_API_URL=http://127.0.0.1:$ApiPort")

if ($StartAgent) {
    if ([string]::IsNullOrWhiteSpace($AgentExe)) {
        throw "-StartAgent was given, but `$AgentExe / `$AgentArgs are not configured in the script. Fill them in first."
    }
    $AgentExe = Resolve-Executable -Exe $AgentExe
    Install-Service -Name "$AppName-Agent" -DisplayName "$AppName Agent" `
        -Exe $AgentExe -Arguments $AgentArgs -WorkingDir $InstallDir
    Start-Service "$AppName-Agent"
}

Start-Service "$AppName-API"
Start-Service "$AppName-Web"

Write-Host "Installed. Verifying health endpoints..."
$apiUrl = "http://127.0.0.1:$ApiPort$ApiHealthPath"
$webUrl = "http://127.0.0.1:$WebPort$WebHealthPath"

if (-not (Test-ServiceUrl -Url $apiUrl -TimeoutSeconds $HealthTimeoutSeconds)) {
    Show-ServiceDiagnostic -ServiceName "$AppName-API"
    throw "API health check failed: $apiUrl did not respond within $HealthTimeoutSeconds seconds"
}
Write-Host "  OK  $apiUrl"

if (-not (Test-ServiceUrl -Url $webUrl -TimeoutSeconds $HealthTimeoutSeconds)) {
    Show-ServiceDiagnostic -ServiceName "$AppName-Web"
    throw "Web health check failed: $webUrl did not respond within $HealthTimeoutSeconds seconds"
}
Write-Host "  OK  $webUrl"

Write-Host ""
Write-Host "Installed and healthy:"
Write-Host "  Get-Service $AppName*"
Write-Host "  Logs: $LogDir"
Write-Host "  Re-check anytime: powershell -ExecutionPolicy Bypass -File .\verify.ps1"
