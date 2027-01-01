#Requires -Version 5.1
<#
.SYNOPSIS
  End-to-end installer smoke test for a Tecxeify-built app.

.DESCRIPTION
  Runs the packaged setup (built earlier with ISCC.exe) through its full
  lifecycle and asserts each stage:

    1. Silent install exits 0 and installs the exe + icon.
    2. A marker file is written under %ProgramData%\<App> (simulating user data).
    3. Silent uninstall exits 0 and removes the installed exe.
    4. The marker under %ProgramData% still exists (uninstall preserves data).

  Prereqs: a compiled <App>-Setup-<version>.exe (see docs/installer.md).
  This tests the INSTALLER only. Service registration stays a separate
  elevated step (deployment\windows\install-services.ps1 + verify.ps1).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\test-installer.ps1 `
      -SetupExe .\dist\MyApp-Setup-0.1.0.exe -AppName MyApp -ExeName MyApp.exe

.EXAMPLE
  # Keep the app installed afterwards (skip uninstall stage):
  .\scripts\test-installer.ps1 -SetupExe .\dist\MyApp-Setup-0.1.0.exe -AppName MyApp -KeepInstalled
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SetupExe,
    [Parameter(Mandatory)][string]$AppName,
    [string]$ExeName,
    [switch]$KeepInstalled
)

$ErrorActionPreference = "Stop"
if (-not $ExeName) { $ExeName = "$AppName.exe" }
$SetupExe = (Resolve-Path -LiteralPath $SetupExe).Path

$installed = $false
$marker = Join-Path "$env:ProgramData\$AppName" "tecxeify-e2e-marker.txt"

function Assert-True([bool]$Cond, [string]$Msg) {
    if (-not $Cond) { throw "FAIL: $Msg" }
    Write-Host "OK   $Msg"
}

function Find-InstalledExe {
    # PrivilegesRequired=lowest resolves {autopf} per-user, so probe the
    # usual locations: per-user Programs, then machine-wide Program Files.
    $candidates = @(
        (Join-Path "${env:LocalAppData}\Programs\$AppName" $ExeName),
        (Join-Path "${env:ProgramFiles}\$AppName" $ExeName),
        (Join-Path "${env:ProgramFiles(x86)}\$AppName" $ExeName)
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -ErrorAction SilentlyContinue) }
    if ($candidates) { return $candidates[0] }
    return $null
}

try {
    Write-Host "== Silent install =="
    $p = Start-Process -FilePath $SetupExe -ArgumentList @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART") -Wait -PassThru -NoNewWindow
    Assert-True ($p.ExitCode -eq 0) "silent install exit code 0 (got $($p.ExitCode))"
    $installed = $true

    $exe = Find-InstalledExe
    Assert-True ($null -ne $exe) "installed exe found ($ExeName)"
    $icon = Join-Path (Split-Path $exe) "icon.ico"
    Assert-True (Test-Path -LiteralPath $icon) "icon.ico installed next to exe"
    $unins = Join-Path (Split-Path $exe) "unins000.exe"
    Assert-True (Test-Path -LiteralPath $unins) "uninstaller present"

    Write-Host "`n== User-data preservation =="
    New-Item -ItemType Directory -Force -Path (Split-Path $marker) | Out-Null
    Set-Content -LiteralPath $marker -Value "tecxeify e2e marker"
    Assert-True (Test-Path -LiteralPath $marker) "marker written under %ProgramData%\$AppName"

    if ($KeepInstalled) {
        Write-Host "`n-KeepInstalled given; skipping uninstall stage."
        Write-Host "E2E installer test PASSED (install stage)."
        return
    }

    Write-Host "`n== Silent uninstall =="
    $u = Start-Process -FilePath $unins -ArgumentList @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART") -Wait -PassThru -NoNewWindow
    Assert-True ($u.ExitCode -eq 0) "silent uninstall exit code 0 (got $($u.ExitCode))"
    $installed = $false
    Assert-True (-not (Test-Path -LiteralPath $exe)) "exe removed after uninstall"
    Assert-True (Test-Path -LiteralPath $marker) "user data preserved after uninstall (marker still exists)"

    Write-Host "`nE2E installer test PASSED."
}
finally {
    if ($installed -and -not $KeepInstalled) {
        Write-Warning "Test failed mid-run with app still installed. Last installed exe: $(Find-InstalledExe)"
    }
}
