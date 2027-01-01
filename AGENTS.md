# AGENTS.md — Turning a webapp into a desktop app (Tecxeify pattern)

Rules for any AI agent applying this pattern to a project. Follow these
exactly; each one exists because the alternative failed in practice.

## Stack decisions (non-negotiable defaults)

- **Desktop shell: Tauri 2.** Never Electron. Never launch Microsoft Edge /
  a browser window as the "app".
  - Tauri on Windows renders via WebView2 (`msedgewebview2.exe` processes).
    That is **not** the Edge browser. If the user dislikes Edge running,
    warn them before testing the desktop exe, and explain the difference.
    The shell is opt-in; the dashboard in the user's own browser is the
    lighter default.
- **Windows services: NSSM.** Get it from https://nssm.cc/release/nssm-2.24.zip
  (curl worked where PowerShell's `Invoke-WebRequest` aborted mid-download);
  copy `win64\nssm.exe` into `deployment/windows/tools/`.
  - Do **not** use WinSW (side-by-side config errors observed).
  - Do **not** register a plain console exe with `New-Service` (Windows
    times out waiting for it to respond to SCM; events 7000/7009).
  - Invoke native exes via `Start-Process -Wait -PassThru` — direct `& exe`
    can throw PowerShell console-encoding errors.
- **Scaffold with `new-app.ps1`** rather than hand-editing placeholders.
  `.\new-app.ps1 -Name MyApp -Dest <dir> [-ApiPort] [-WebPort] [-Identifier] [-InstallDir]`
  copies `template/` and stamps app name, slug, identifier, ports, install
  dir and a fresh Inno `AppId` GUID. It refuses to write into the repo itself
  or into a non-empty folder without `-Force`.

## Tauri shell recipe

- **Layout:** `desktop/frontend/` (bundled fallback page) and
  `desktop/src-tauri/` containing `Cargo.toml`, `build.rs`, `src/main.rs`,
  `tauri.conf.json`, `capabilities/default.json`, `icons/`. `Cargo.toml`
  **must** live inside `src-tauri/` — with it at `desktop/` Cargo cannot find
  `src/main.rs` and the build fails.
- `Cargo.toml`: `tauri = { version = "2", features = ["tray-icon"] }`, plus
  `tauri-plugin-single-instance` and `tauri-plugin-window-state`; release
  profile `strip = true`, `lto = true`, `codegen-units = 1`, `opt-level = "s"`.
- `src-tauri/src/main.rs`: single-instance plugin that focuses the existing
  window (second launch shouldn't open a second window); window-state
  plugin; tray with "Open dashboard" / "Quit" and **an explicit icon**
  (`app.default_window_icon()`) — without it the tray icon can be invisible
  on Windows and the menu is unreachable; a `show_dashboard` helper
  (show + unminimize + focus); `WindowEvent::CloseRequested` hides the window
  instead of destroying it, so "Open dashboard" still works after the user
  clicks X. Only the tray's "Quit" exits the process.
- `tauri.conf.json`: one window `main` (1440×900, min 1024×640, `"center": true`
  — not `"centered"`, which Tauri rejects, **no `url` field**),
  `frontendDist: "../frontend"`, bundle target `nsis`,
  icons `icons/32x32.png`, `128x128.png`, `128x128@2x.png`, `icon.ico`,
  `csp: null` while pointing at a local service.
- **Do not set `app.windows[].url`.** A window `url` bypasses `frontendDist`,
  so the fallback page would never load and a slow service start shows a
  Tauri error page. Instead the bundled `frontend/index.html` polls the web
  service and navigates when it answers.
- `frontend/index.html` polls the target URL (`http://127.0.0.1:<webport>/login`,
  matching `$WebPort` in `install-services.ps1`) every 2s. The page is served
  from `http://tauri.localhost`, so a plain `fetch` is cross-origin and is
  blocked without CORS headers — probe with
  `fetch(target, { mode: "no-cors", cache: "no-store" })` and treat a resolved
  promise as "reachable". Show a slow-start hint after ~30s.
- `capabilities/default.json` present; `build.rs` = `tauri_build::build()`.
- Icons: committed placeholders in `template/desktop/src-tauri/icons/`; replace
  with brand art via `python scripts/make-icons.py --source brand.png --out ...`
  (Pillow; PNG sizes 32/128/256 + multi-size `.ico`). The template must build
  out of the box, so never leave `icons/` without actual files.

## Services pattern (NSSM)

- `install-services.ps1` (elevated): config block at top (`$AppName`,
  `$ApiPort`, `$WebPort`, `$InstallDir`, `$ApiExe/$ApiArgs`, `$WebExe/$WebArgs`,
  health paths, optional `$AgentExe/$AgentArgs`). For each service —
  `nssm stop/remove` if present (failure allowed), `nssm install`, set
  DisplayName/Description/AppParameters/AppDirectory, stdout+stderr to
  **separate** files `%ProgramData%\<App>\logs\<svc>.out.log` /
  `.err.log` (NSSM warns against one shared file), rotate at 10 MB,
  `Start SERVICE_AUTO_START`, `AppExit Default Restart` with 10s delay, env
  extras via a **single** `AppEnvironmentExtra` call.
  - **Quote arguments yourself.** `Start-Process -ArgumentList` joins the
    array with spaces and does not quote elements, so `DisplayName` or
    `AppDirectory "C:\Program Files\..."` silently splits into extra args.
    Wrap any argument containing whitespace in `"..."`.
  - Check `$proc.ExitCode` from `-PassThru`; throw on unexpected failures.
  - Resolve bare exe names (`python`, `node`) to absolute paths with
    `Get-Command` before registering — services see the SYSTEM PATH, not the
    user's PATH.
  - After `Start-Service`, poll the health endpoints (`$ApiHealthPath` on the
    API port, `$WebHealthPath` on the web port); on timeout print service
    status + last log lines and fail loudly.
  - Agent/worker: only install/start when `-StartAgent` is passed **and**
    `$AgentExe` is configured; otherwise throw a clear error. Never
    auto-start an unenrolled agent.
- `verify.ps1`: independent check (services exist + Running, HTTP answers,
  logs dir present; optional agent reported only). Exit 0/1.
- `uninstall-services.ps1`: check `nssm.exe` exists first, stop + remove each
  service, report failures. **Never** delete `%ProgramData%\<App>` —
  config/logs/data survive uninstall.
- `.gitignore` generated `*.cmd` launchers, `tools/` and `dist/`. Commit only
  the `.ps1` scripts.

## Installer (Inno Setup 6)

- Compiler: `ISCC.exe` from Inno Setup 6.
- Script modeled on standard modern-wizard `.iss`: `AppId` comes from a
  `#define MyAppId "{{GUID}"` at the top (fresh GUID per app; `new-app.ps1`
  generates it), `PrivilegesRequired=lowest`, `x64compatible`,
  `SetupIconFile` + `UninstallDisplayIcon` set.
- Ships **only the desktop exe + `icon.ico`**. Secrets / `DATABASE_URL` are
  **never bundled**. Service installation stays a separate admin step.
- Source paths are relative to `deployment/installer/`:
  `..\..\desktop\src-tauri\target\release\<App>.exe` and
  `..\..\desktop\src-tauri\icons\icon.ico`; `OutputDir=..\..\dist` (project
  root `dist/`, gitignored).
- Wizard images must be BMP at exact sizes: banner 164×314, small 55×58
  (`WizardImageFile` / `WizardSmallImageFile`).
- Shortcuts optional via Tasks (desktop, startup).
- Output to `dist\<App>-Setup-<version>.exe`; test with silent install
  `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`, expect exit 0, then verify
  installed files + Start-menu shortcut, and that uninstall keeps data.
- Two install locations exist by design: the shell goes to `{autopf}\<App>`
  (per-user `%LOCALAPPDATA%\Programs\<App>` with `PrivilegesRequired=lowest`),
  the service code lives in `$InstallDir` (default `C:\Program Files\<App>`).

## Ports & env gotchas

- Check `Get-NetTCPConnection -State Listen` before picking ports. Common
  collisions: 8000 (other local APIs), 3000 (dev servers).
- Bind services to `127.0.0.1`, never `0.0.0.0`, unless the app explicitly
  needs LAN access.
- A port appears in three places: `$WebPort/$ApiPort` in
  `install-services.ps1` (+ `verify.ps1`), the poll target in
  `frontend/index.html`, and the `NEXT_PUBLIC_API_URL` env passed to the web
  service. `new-app.ps1` stamps them together — if you edit by hand, edit all.
- Frameworks like Next.js bake `NEXT_PUBLIC_*` env vars in at **build**
  time. After changing frontend env: **always rebuild** (`npm run build`),
  restart the web service, then grep the bundle for the port to confirm.

## Build performance

- Rust may not be on PATH in new shells — prefix with the cargo bin dir
  (`~/.cargo/bin`).
- First Tauri builds on a small machine are slow (debug ~14 min, release
  ~16 min). Run `cargo build` / `cargo build --release` in the background
  from `desktop/src-tauri/` and check output later; never block on it.

## Verification checklist (before calling packaging done)

1. `cargo build --release` succeeds in `desktop/src-tauri/`. Launch the exe
   once only if the user agrees (WebView2 note above).
2. `install-services.ps1` installs + starts; its health checks pass;
   `verify.ps1` exits 0.
3. Installer compiles; silent install returns 0; shortcut present.
4. Uninstall leaves `%ProgramData%\<App>` intact.
5. Frontend typecheck + production build green.
6. CI (`.github/workflows/ci.yml`) green: PSScriptAnalyzer, `cargo check` on
   the template, scaffolder smoke test.

## Hard rules

- Never bundle secrets, API keys, or `DATABASE_URL` in the installer or repo.
- Never auto-start an agent/worker that isn't enrolled.
- Never delete user data under `%ProgramData%` during uninstall.
- Ask the user before launching the desktop exe (WebView2) and before any
  push to a remote they didn't name.
