# Architecture

Three independent pieces. Each can be tested without the others.

| Piece | Job | Failure mode it solves |
|---|---|---|
| Tauri 2 shell | Native window + tray that loads the local web UI | "It's just another browser tab" |
| NSSM services | Run API/web processes as Windows services | "It dies when I close the terminal" / "I have to start it manually" |
| Inno Setup installer | Installs the shell like normal software | "How do users install this?" |

## Data flow

1. User launches the desktop app (or it starts with Windows).
2. NSSM services are already running: API on `127.0.0.1:<apiport>`, web frontend on `127.0.0.1:<webport>`.
3. The Tauri window loads `http://127.0.0.1:<webport>`. A bundled fallback page polls the login URL every 2s until the web service answers, covering slow service starts.
4. The tray menu offers "Open dashboard" (bring window forward / open in browser) and "Quit" (closes the window; services keep running by design — stop them via the uninstaller or Services console).

## Why services instead of spawning processes from Tauri

- Auto-start at boot, before any user logs in if wanted.
- Automatic restart after crash (NSSM `AppExit Default Restart`, 10s delay).
- Standard Windows tooling: Event Viewer, Services console, `Get-Service`.
- Log rotation built into NSSM (10 MB) instead of hand-rolled file handling.

## What deliberately is *not* in the installer

Secrets, database URLs, API keys, and the NSSM service registration itself.
The installer ships the shell; an elevated `install-services.ps1` registers
services. This keeps credentials out of a redistributable `.exe` and lets
admins review exactly what gets installed.
