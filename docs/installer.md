# Inno Setup installer

Compiler: Inno Setup 6 — `ISCC.exe` (typically under
`%LOCALAPPDATA%\Programs\Inno Setup 6\`).

## Script essentials

- `AppId` comes from `#define MyAppId "{{GUID}"` at the top of the script —
  generate a fresh GUID per app (`new-app.ps1` does it; or run
  `[guid]::NewGuid()` in PowerShell). Never reuse the placeholder.
- Modern wizard, `PrivilegesRequired=lowest`, `x64compatible`.
- `SetupIconFile` and `UninstallDisplayIcon` point at `icon.ico`.
- Ships **only** the desktop exe + `icon.ico`. No secrets, no
  `DATABASE_URL`, no service registration — that's the separate elevated
  `install-services.ps1` step.
- Source paths are relative to `deployment\installer\`:
  `..\..\desktop\src-tauri\target\release\<App>.exe` and
  `..\..\desktop\src-tauri\icons\icon.ico`.
- Optional Tasks: desktop shortcut, startup shortcut.
- Output: `dist\<App>-Setup-<version>.exe` (`OutputDir=..\..\dist`, i.e. the
  project root's `dist\`; gitignored).

## Install locations

The installer runs with `PrivilegesRequired=lowest`, so `{autopf}` resolves
to the per-user programs folder (`%LOCALAPPDATA%\Programs\<App>`). The
service code configured by `$InstallDir` in `install-services.ps1` is a
separate location (`C:\Program Files\<App>` by default) that you populate
yourself. Logs/config/data live in `%ProgramData%\<App>` and survive
uninstall.

## Wizard images

Must be BMP at exact sizes:

- Banner (`WizardImageFile`): 164×314
- Small (`WizardSmallImageFile`): 55×58

Generate them from your brand artwork with Pillow (convert PNG → BMP at
those exact dimensions).

## Test procedure

1. Compile the `.iss` with `ISCC.exe`.
2. Silent install: `<App>-Setup-<version>.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` — expect exit code 0.
3. Verify installed files and Start-menu shortcut exist.
4. Uninstall; verify `%ProgramData%\<App>` data is intact.
