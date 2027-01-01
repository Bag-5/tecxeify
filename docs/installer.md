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

## Automated E2E smoke test

`scripts/test-installer.ps1` (repo root) automates steps 2–4 against a
pre-built setup exe: silent install → assert exe/icon/uninstaller present →
write a marker under `%ProgramData%\<App>` → silent uninstall → assert the
exe is gone **and** the marker survived. It tests the installer only —
service registration remains the separate elevated step verified by
`deployment\windows\verify.ps1`.

```powershell
# Build the shell, then compile the installer, then:
powershell -ExecutionPolicy Bypass -File .\scripts\test-installer.ps1 `
    -SetupExe .\dist\<App>-Setup-<version>.exe -AppName <App>
```

Add `-KeepInstalled` to stop after the install stage. This needs elevation
only if your installer runs privileged; with the template's
`PrivilegesRequired=lowest` it runs as the current user. It is intentionally
**not** part of CI (requires a full shell build + Inno Setup); run it
locally or on a self-hosted Windows runner before a release.
