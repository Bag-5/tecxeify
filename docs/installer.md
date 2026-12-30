# Inno Setup installer

Compiler: Inno Setup 6 — `ISCC.exe` (typically under
`%LOCALAPPDATA%\Programs\Inno Setup 6\`).

## Script essentials

- Fresh `AppId` GUID per app (generate a new one — never reuse).
- Modern wizard, `PrivilegesRequired=lowest`, `x64compatible`.
- Ships **only** the desktop exe + `icon.ico`. No secrets, no
  `DATABASE_URL`, no service registration — that's the separate elevated
  `install-services.ps1` step.
- Optional Tasks: desktop shortcut, startup shortcut.
- Output: `Downloads\<App>-Setup-<version>.exe`.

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
