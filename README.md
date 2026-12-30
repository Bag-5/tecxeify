# Tecxeify

**Turn your webapp into a real Windows desktop app.**

Tecxeify is a copy-paste starter pattern for shipping a local web service as an installable Windows program.

- **Tauri 2 shell** — a small native window + tray that loads your local web service
- **NSSM Windows services** — your API/web processes run as proper Windows services (auto-start, restart on crash, log rotation)
- **Inno Setup installer** — a normal Windows installer with shortcuts and an uninstaller that preserves user data

It also ships an [`AGENTS.md`](./AGENTS.md) with the rules an AI coding agent should follow when applying this pattern, so you (or your agent) don't relearn the hard lessons the expensive way.

---

## The recipe at a glance

```text
+---------------------------------------------------------------+
|                      Windows desktop                            |
|                                                               |
|  +----------------+      +-------------------+      +----------+
|  | Tauri shell    |------>| Web service        |------>| API      |
|  | (window+tray)  | load | (e.g. Next.js     | call | service  |
|  | 127.0.0.1:3000 |      | 127.0.0.1:3000)    |      | (uvicorn)|
|  +----------------+      +-------------------+      +----------+
|        ^                        ^                        ^
|        |                        |                        |
|        +------ NSSM services (auto-start, restart, logs) ------+
+---------------------------------------------------------------+
```

| Piece | Job | Failure mode it solves |
|---|---|---|
| Tauri 2 shell | Native window + tray that loads the local web UI | "It's just another browser tab" |
| NSSM services | Run API/web processes as Windows services | "It dies when I close the terminal" / "I have to start it manually" |
| Inno Setup installer | Installs the shell like normal software | "How do users install this?" |

> **Key rule:** secrets, database URLs, API keys, and the NSSM service registration are **never** in the installer. The installer ships the shell; an elevated `install-services.ps1` registers services. This keeps credentials out of a redistributable `.exe` and lets admins review exactly what gets installed.

---

## When to use this

<details>
<summary>Use when…</summary>

- Your webapp runs on the user's own machine (localhost) and you want it to feel like installed software: Start Menu entry, desktop shortcut, icon, tray menu.
- You need background processes (an API server, a worker/agent) that start with Windows and come back after a crash.
- You don't want Electron's weight, and you don't want to force users into a browser.

</details>

<details>
<summary>Don't use when…</summary>

Your app is purely hosted (Vercel/Netlify/etc.) with no local processes. Then you don't need services or an installer at all.

</details>

---

## Quickstart

<details>
<summary>Click to expand the 7 steps</summary>

1. Copy `template/` into your project (or adapt from `docs/`).
2. In `template/desktop/`:
   - Set your app name, bundle identifier, and window URL in `src-tauri/tauri.conf.json`.
   - Replace the icons in `src-tauri/icons/` (see the template's icons README).
3. In `template/deployment/windows/install-services.ps1`: set `$AppName`, service names, executable paths (e.g. your Python/Node entrypoints), ports, and any environment variables.
4. In `template/deployment/installer/AppName.iss`: set `AppId` (generate a new GUID), version, and output path.
5. Build the Tauri app (`cargo build --release` in `template/desktop/` — first build is slow, run it in the background).
6. Install services (elevated PowerShell): `template/deployment/windows/install-services.ps1`.
7. Compile the installer with Inno Setup 6 (`ISCC.exe`), then test a silent install.
</details>

See [`docs/`](./docs/) for the full walkthrough and troubleshooting.

## Repo layout

```text
tecxeify/
├── README.md
├── AGENTS.md               # rules for AI agents applying this pattern
├── LICENSE
├── docs/
│   ├── architecture.md
│   ├── tauri-shell.md
│   ├── windows-services.md
│   ├── installer.md
│   └── troubleshooting.md
└── template/
    ├── desktop/            # Tauri 2 shell (src-tauri/ + fallback frontend)
    └── deployment/
        ├── windows/        # NSSM install/uninstall scripts
        └── installer/      # Inno Setup script
```

## License

MIT — see [LICENSE](./LICENSE).
