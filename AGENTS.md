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
  - Invoke native exes via `Start-Process -Wait` — direct `& exe` can throw
    PowerShell console-encoding errors.

## Tauri shell recipe

- `Cargo.toml`: `tauri = { version = "2", features = ["tray-icon"] }`, plus
  `tauri-plugin-single-instance` and `tauri-plugin-window-state`.
- `src-tauri/src/main.rs`: single-instance plugin that focuses the existing
  window (second launch shouldn't open a second window); window-state
  plugin; tray with "Open dashboard" / "Quit"; a `show_dashboard` helper
  (show + unminimize + focus).
- `tauri.conf.json`: one window `main` (1440×900, min 1024×640, centered,
  `url: http://127.0.0.1:<webport>`), `frontendDist: ./frontend`, bundle
  target `nsis`, icons `icons/32x32.png`, `128x128.png`,
  `128x128@2x.png`, `icon.ico`, `csp: null` while pointing at a local service.
- `capabilities/default.json` present; `build.rs` = `tauri_build::build()`.
- `frontend/index.html` fallback page polls the local service (e.g.
  `http://127.0.0.1:<webport>/login`) every 2s and redirects when it's up.
  This covers the race where the shell opens before services finish starting.
- Icons: generate PNG sizes + `.ico` (16…256) from the brand source with Pillow.

## Services pattern (NSSM)

- `install-services.ps1` (elevated): for each service — `nssm stop/remove`
  if present, `nssm install`, set DisplayName/Description/AppParameters/
  AppDirectory, stdout+stderr to `%ProgramData%\<App>\logs\<svc>.log`,
  rotate at 10 MB, `Start SERVICE_AUTO_START`, `AppExit Default Restart`
  with 10s delay, env extras via `AppEnvironmentExtra`.
- Suggested services: API (bind `127.0.0.1` only), Web (bind `127.0.0.1`
  only, env pointing at the API URL), Agent/worker **only started when
  enrolled** — gate it behind a `-StartAgent` switch, never auto-start an
  unenrolled agent.
- `uninstall-services.ps1`: stop + `nssm remove <name> confirm`. **Never**
  delete `%ProgramData%\<App>` — config/logs/data survive uninstall.
- `.gitignore` the generated `*.cmd` launchers and `tools/` (machine-specific
  / binary). Commit only the `.ps1` scripts.
- Verify after install: `Get-Service <App>*`, probe API health endpoint,
  probe dashboard login page.

## Installer (Inno Setup 6)

- Compiler: `ISCC.exe` from Inno Setup 6.
- Script modeled on standard modern-wizard `.iss`: fresh `AppId` GUID,
  `PrivilegesRequired=lowest`, `x64compatible`.
- Ships **only the desktop exe + `icon.ico`**. Secrets / `DATABASE_URL` are
  **never bundled**. Service installation stays a separate admin step.
- Wizard images must be BMP at exact sizes: banner 164×314, small 55×58
  (`WizardImageFile` / `WizardSmallImageFile`).
- Shortcuts optional via Tasks (desktop, startup).
- Output to `Downloads\<App>-Setup-<version>.exe`; test with silent install
  `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`, expect exit 0, then verify
  installed files + Start-menu shortcut, and that uninstall keeps data.

## Ports & env gotchas

- Check `Get-NetTCPConnection -State Listen` before picking ports. Common
  collisions: 8000 (other local APIs), 3000 (dev servers).
- Bind services to `127.0.0.1`, never `0.0.0.0`, unless the app explicitly
  needs LAN access.
- Frameworks like Next.js bake `NEXT_PUBLIC_*` env vars in at **build**
  time. After changing frontend env: **always rebuild** (`npm run build`),
  restart the web service, then grep the bundle for the port to confirm.

## Build performance

- Rust may not be on PATH in new shells — prefix with the cargo bin dir.
- First Tauri builds on a small machine are slow (debug ~14 min, release
  ~16 min). Run `cargo build` / `cargo build --release` in the background
  and check output later; never block on it.

## Verification checklist (before calling packaging done)

1. `cargo build --release` succeeds. Launch the exe once only if the user agrees (WebView2 note above).
2. Services install + start; health endpoints return 200.
3. Installer compiles; silent install returns 0; shortcut present.
4. Uninstall leaves `%ProgramData%\<App>` intact.
5. Frontend typecheck + production build green.

## Hard rules

- Never bundle secrets, API keys, or `DATABASE_URL` in the installer or repo.
- Never auto-start an agent/worker that isn't enrolled.
- Never delete user data under `%ProgramData%` during uninstall.
- Ask the user before launching the desktop exe (WebView2) and before any
  push to a remote they didn't name.
