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
#>
param(
    # Only start the agent/worker service when the app is enrolled.
    [switch]$StartAgent
)

# ---- EDIT THESE ----
$AppName   = "AppName"
$ApiPort   = 8001
$WebPort   = 3000
$InstallDir = "C:\Program Files\AppName"   # where your web/api code lives
$ApiExe    = "python"                      # e.g. python, node
$ApiArgs   = "-m uvicorn app.main:app --host 127.0.0.1 --port $ApiPort"
$WebExe    = "node"
$WebArgs   = "server.js"                   # e.g. your Next start entry / server.js
$LogDir    = "$env:ProgramData\$AppName\logs"
# --------------------

$Nssm = Join-Path $PSScriptRoot "tools\nssm.exe"
if (-not (Test-Path $Nssm)) {
    throw "nssm.exe not found at $Nssm — download from https://nssm.cc/release/nssm-2.24.zip"
}
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Invoke-Nssm([string[]]$NssmArgs) {
    # Start-Process -Wait avoids PowerShell console-encoding errors with native exes.
    Start-Process -FilePath $Nssm -ArgumentList $NssmArgs -Wait -NoNewWindow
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
    Invoke-Nssm @("stop", $Name)
    Invoke-Nssm @("remove", $Name, "confirm")
    Invoke-Nssm @("install", $Name, $Exe)
    Invoke-Nssm @("set", $Name, "DisplayName", $DisplayName)
    Invoke-Nssm @("set", $Name, "Description", "$DisplayName (AppName desktop stack)")
    Invoke-Nssm @("set", $Name, "AppParameters", $Arguments)
    Invoke-Nssm @("set", $Name, "AppDirectory", $WorkingDir)
    Invoke-Nssm @("set", $Name, "AppStdout", "$LogDir\$Name.log")
    Invoke-Nssm @("set", $Name, "AppStderr", "$LogDir\$Name.log")
    Invoke-Nssm @("set", $Name, "AppRotateFiles", "1")
    Invoke-Nssm @("set", $Name, "AppRotateBytes", "10485760")  # 10 MB
    Invoke-Nssm @("set", $Name, "Start", "SERVICE_AUTO_START")
    Invoke-Nssm @("set", $Name, "AppExit", "Default", "Restart")
    Invoke-Nssm @("set", $Name, "AppRestartDelay", "10000")    # 10s
    foreach ($kv in $EnvExtras) {
        Invoke-Nssm @("set", $Name, "AppEnvironmentExtra", $kv)
    }
}

Install-Service -Name "$AppName-API" -DisplayName "$AppName API" `
    -Exe $ApiExe -Arguments $ApiArgs -WorkingDir $InstallDir

Install-Service -Name "$AppName-Web" -DisplayName "$AppName Web" `
    -Exe $WebExe -Arguments $WebArgs -WorkingDir $InstallDir `
    -EnvExtras @("NEXT_PUBLIC_API_URL=http://127.0.0.1:$ApiPort")

if ($StartAgent) {
    # Gate behind enrollment: only uncomment/register once your app supports it.
    # Install-Service -Name "$AppName-Agent" -DisplayName "$AppName Agent" `
    #     -Exe $AgentExe -Arguments $AgentArgs -WorkingDir $InstallDir
    Write-Host "Agent service: -StartAgent given, but no agent command configured yet (see script)."
}

Start-Service "$AppName-API"
Start-Service "$AppName-Web"

Write-Host "Installed. Verify:"
Write-Host "  Get-Service $AppName*"
Write-Host "  Invoke-WebRequest http://127.0.0.1:$ApiPort/health/live"
Write-Host "  Invoke-WebRequest http://127.0.0.1:$WebPort/login"
