#Requires -Version 5.1
<#
.SYNOPSIS
  Scaffolds a new desktop app from template/ and stamps your app's identity.

.DESCRIPTION
  Copies template\desktop and template\deployment into -Dest, then replaces
  every placeholder so you don't have to hunt for AppName, ports, install
  paths and the Inno Setup AppId by hand:

    AppName            -> -Name
    appname            -> lower-case slug (Cargo package, identifier)
    com.example.appname-> -Identifier
    3000 / 8001        -> -WebPort / -ApiPort
    C:\Program Files\AppName -> -InstallDir
    AppId GUID         -> fresh GUID

.EXAMPLE
  .\new-app.ps1 -Name InvoiceDesk -Dest C:\src\invoicedesk

.EXAMPLE
  .\new-app.ps1 -Name "Invoice Desk" -Dest C:\src\invoicedesk -ApiPort 8011 -WebPort 3011 -Identifier com.acme.invoicedesk
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][string]$Name,
    [Parameter(Position = 1)][string]$Dest = ".",
    [int]$ApiPort = 8001,
    [int]$WebPort = 3000,
    [string]$InstallDir,
    [string]$Identifier,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$Template = Join-Path $PSScriptRoot "template"
if (-not (Test-Path -LiteralPath (Join-Path $Template "desktop"))) {
    throw "template\ not found next to this script ($Template). Run new-app.ps1 from the Tecxeify repo."
}

if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._-]*$') {
    throw "Name '$Name' contains characters that are not safe for file names. Use letters, digits, spaces, '.', '_' or '-'."
}
if ($ApiPort -lt 1 -or $ApiPort -gt 65535 -or $WebPort -lt 1 -or $WebPort -gt 65535) {
    throw "Ports must be between 1 and 65535."
}
if ($ApiPort -eq $WebPort) {
    throw "ApiPort and WebPort must differ."
}

$slug = ($Name.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
if ([string]::IsNullOrWhiteSpace($slug)) { throw "Could not derive a slug from '$Name'." }
if (-not $Identifier) { $Identifier = "com.example.$slug" }
if ($Identifier -notmatch '^[A-Za-z0-9][A-Za-z0-9.-]*$') {
    throw "Identifier '$Identifier' must look like a reverse-DNS id (letters, digits, '.', '-')."
}
if (-not $InstallDir) { $InstallDir = "C:\Program Files\$Name" }

$Dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Dest)
$repoRoot = (Resolve-Path -LiteralPath $PSScriptRoot).Path.TrimEnd('\', '/')
if ($Dest -eq $repoRoot -or $Dest.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to scaffold into the Tecxeify repo itself ($Dest). Pass -Dest <your project folder>."
}
if ((Test-Path -LiteralPath $Dest) -and -not $Force) {
    $existing = Get-ChildItem -LiteralPath $Dest -Force -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) {
        throw "Destination '$Dest' is not empty. Pass -Force to overwrite files in it."
    }
}

$appId = [guid]::NewGuid().ToString().ToUpperInvariant()
$textExtensions = @(".json", ".toml", ".rs", ".html", ".ps1", ".iss", ".md", ".txt", ".cfg", ".cmd", ".yml", ".yaml")
$skipDirs = @("tools", "target", "gen", "dist", "node_modules", ".git")

function Copy-TemplateTree {
    param([string]$From, [string]$To)
    New-Item -ItemType Directory -Force -Path $To | Out-Null
    foreach ($item in Get-ChildItem -LiteralPath $From -Force) {
        $target = Join-Path $To $item.Name
        if ($item.PSIsContainer) {
            if ($skipDirs -contains $item.Name) { continue }
            Copy-TemplateTree -From $item.FullName -To $target
        } else {
            Copy-Item -LiteralPath $item.FullName -Destination $target -Force
        }
    }
}

Copy-TemplateTree -From (Join-Path $Template "desktop") -To (Join-Path $Dest "desktop")
Copy-TemplateTree -From (Join-Path $Template "deployment") -To (Join-Path $Dest "deployment")

# Carry the icon generator along so the scaffolded project can rebuild its icons.
$makeIcons = Join-Path $PSScriptRoot "scripts\make-icons.py"
if (Test-Path -LiteralPath $makeIcons) {
    New-Item -ItemType Directory -Force -Path (Join-Path $Dest "scripts") | Out-Null
    Copy-Item -LiteralPath $makeIcons -Destination (Join-Path $Dest "scripts\make-icons.py") -Force
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$stamped = 0
foreach ($file in Get-ChildItem -LiteralPath $Dest -Recurse -File) {
    if ($textExtensions -notcontains $file.Extension.ToLowerInvariant()) { continue }
    $text = [System.IO.File]::ReadAllText($file.FullName)
    $orig = $text
    $text = $text.Replace("11111111-2222-3333-4444-555555555555", $appId)
    $text = $text.Replace("C:\Program Files\AppName", $InstallDir)
    $text = $text.Replace("com.example.appname", $Identifier)
    $text = $text.Replace("appname", $slug)
    # \b + (?<!\$) so the literal placeholder "AppName" is replaced but the
    # PowerShell variable $AppName and the Inno directive "AppName=" are not.
    $text = $text -creplace '(?<!\$)\bAppName\b(?!=)', $Name
    $text = $text -replace '(?<![0-9])3000(?![0-9])', [string]$WebPort
    $text = $text -replace '(?<![0-9])8001(?![0-9])', [string]$ApiPort
    if ($text -ne $orig) {
        [System.IO.File]::WriteAllText($file.FullName, $text, $utf8)
        $stamped++
    }
}

# Rename the installer script to match the app name.
$oldIss = Join-Path $Dest "deployment\installer\AppName.iss"
if (Test-Path -LiteralPath $oldIss) {
    Rename-Item -LiteralPath $oldIss -NewName "$Name.iss"
}

Write-Host "Scaffolded '$Name' into $Dest"
Write-Host "  slug:       $slug"
Write-Host "  identifier: $Identifier"
Write-Host "  app id:     $appId"
Write-Host "  ports:      API $ApiPort, Web $WebPort"
Write-Host "  installDir: $InstallDir (services code location)"
Write-Host "  files stamped: $stamped"
Write-Host ""
Write-Host "Next steps:"
Write-Host "  1. Replace placeholder icons: python scripts\make-icons.py --source brand.png --out desktop\src-tauri\icons"
Write-Host "  2. Edit deployment\windows\install-services.ps1 (`$ApiExe/`$ApiArgs/`$WebExe/`$WebArgs)"
Write-Host "  3. Build the shell:  cd desktop\src-tauri; cargo build --release"
Write-Host "  4. Elevated:         powershell -ExecutionPolicy Bypass -File deployment\windows\install-services.ps1"
Write-Host "  5. Compile installer: ISCC.exe deployment\installer\$Name.iss   (output in dist\)"
Write-Host "  6. Verify:           powershell -ExecutionPolicy Bypass -File deployment\windows\verify.ps1"
