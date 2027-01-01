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
3. The Tauri window loads the **bundled fallback page** (`frontend/index.html`, via `frontendDist`) — the window has no `url` in `tauri.conf.json`, so the shell never depends on the service being up at launch time.
4. The fallback page polls `http://127.0.0.1:<webport>/login` every 2s with `fetch(..., { mode: "no-cors" })`. It is served from `http://tauri.localhost`, so a normal cross-origin fetch would be blocked without CORS headers; `no-cors` only tells us whether the service is reachable. On the first response the page navigates to the login URL. After ~30s it shows a hint pointing at `%ProgramData%\<App>\logs`.
5. Closing the window hides it to the tray (the window is not destroyed). The tray menu offers "Open dashboard" (show + unminimize + focus the same window) and "Quit" (exits the desktop process; services keep running by design — stop them via `uninstall-services.ps1` or the Services console).

## Why services instead of spawning processes from Tauri

- Auto-start at boot, before any user logs in if wanted.
- Automatic restart after crash (NSSM `AppExit Default Restart`, 10s delay).
- Standard Windows tooling: Event Viewer, Services console, `Get-Service`.
- Log rotation built into NSSM (10 MB) instead of hand-rolled file handling.

## Where things live on disk

| What | Where |
|---|---|
| Desktop shell (Inno installer, `PrivilegesRequired=lowest`) | `%LOCALAPPDATA%\Programs\<App>` (or `{autopf}\<App>` when installed elevated) |
| Service code (`$InstallDir` in `install-services.ps1`) | `C:\Program Files\<App>` by default — a separate location, populated by you before running the script |
| Logs, config, data | `%ProgramData%\<App>\logs\` — never deleted by uninstall |

## What deliberately is *not* in the installer

Secrets, database URLs, API keys, and the NSSM service registration itself.
The installer ships the shell; an elevated `install-services.ps1` registers
services. This keeps credentials out of a redistributable `.exe` and lets
admins review exactly what gets installed.
