# Tecxeify

**Turn your webapp into a real Windows desktop app.**

Tecxeify is a copy-paste starter pattern for shipping a local web service as an
installable Windows program:

- **Tauri 2 shell** — a small native window + tray that loads your local web service
- **NSSM Windows services** — your API/web processes run as proper Windows services (auto-start, restart on crash, log rotation)
- **Inno Setup installer** — a normal Windows installer with shortcuts and an uninstaller that preserves user data

It also ships an [`AGENTS.md`](./AGENTS.md) with the rules an AI coding agent
should follow when applying this pattern, so you (or your agent) don't relearn
the hard lessons the expensive way.

## When to use this

Use Tecxeify when:

- Your webapp runs on the user's own machine (localhost) and you want it to feel like installed software: Start Menu entry, desktop shortcut, icon, tray menu.
- You need background processes (an API server, a worker/agent) that start with Windows and come back after a crash.
- You don't want Electron's weight, and you don't want to force users into a browser.

Don't use it when your app is purely hosted (Vercel/Netlify/etc.) with no local
processes. Then you don't need services or an installer at all.

## Quickstart

1. Copy `template/` into your project (or adapt from `docs/`).
2. In `template/desktop/`: set your app name, bundle identifier, and window URL in `src-tauri/tauri.conf.json`. Replace the icons in `src-tauri/icons/`.
3. In `template/deployment/windows/install-services.ps1`: set `$AppName`, service names, executable paths (e.g. your Python/Node entrypoints), ports, and any environment variables.
4. In `template/deployment/installer/AppName.iss`: set `AppId` (generate a new GUID), version, and output path.
5. Build the Tauri app (`cargo build --release` in `desktop/` — first build is slow, run it in the background).
6. Install services (elevated PowerShell): `deployment/windows/install-services.ps1`.
7. Compile the installer with Inno Setup 6 (`ISCC.exe`), then test a silent install.

See [`docs/`](./docs/) for the full walkthrough and troubleshooting.

## Architecture

```
┌──────────────────────────── Windows desktop ────────────────────────────┐
│                                                                          │
│   ┌─────────────┐      ┌──────────────────┐      ┌───────────────────┐  │
│   │ Tauri shell │─────▶│ Web service      │─────▶│ API service       │  │
│   │ (window+tray│ load │ (e.g. Next.js    │ call │ (e.g. uvicorn/    │  │
│   │  127.0.0.1:3000)   │  127.0.0.1:3000) │      │  Node, :8001)     │  │
│   └─────────────┘      └──────────────────┘      └───────────────────┘  │
│          ▲                     ▲                        ▲                │
│          └──── NSSM services (auto-start, restart, logs in %ProgramData%)│
└──────────────────────────────────────────────────────────────────────────┘
```

- The Tauri shell is *only* a window. All your app logic stays in the web/API services you already have.
- Services are installed by an elevated script, run headless, and log to `%ProgramData%\<App>\logs\`.
- The Inno installer ships only the desktop exe + icon. **Secrets are never bundled** — service install stays a separate admin step.

## Repo layout

```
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
