# Tecxeify

**Turn your webapp into a real Windows desktop app.**

Tecxeify is a copy-paste starter pattern for shipping a local web service as an installable Windows program.

<a href="https://github.com/Bag-5/tecxeify">
<img src="https://img.shields.io/github/stars/Bag-5/tecxeify?style=social" alt="Star">
<img src="https://img.shields.io/github/forks/Bag-5/tecxeify?style=social" alt="Fork">
</a>

<a href="https://github.com/Bag-5/tecxeify/actions">
<img src="https://img.shields.io/github/actions/workflow/status/Bag-5/tecxeify/ci.yml?branch=main" alt="CI">
</a>

<a href="https://github.com/Bag-5/tecxeify/blob/main/LICENSE">
<img src="https://img.shields.io/github/license/Bag-5/tecxeify?color=blue" alt="License">
</a>

---

## 📦 The recipe at a glance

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

## 📐 Architecture

<details>
<summary>Click to view architecture diagram</summary>

```mermaid
flowchart TB
    subgraph UI["Tauri UI"]
        T[Tauri window + tray]
    end
    subgraph SVCS["NSSM Services"]
        API[API service]
        Web[Web service]
    end
    T --> API
    T --> Web
    API -.-> Web
    style UI fill:#bbf,stroke:#333,stroke-width:2px,color:#000
    style API fill:#fbb,stroke:#333,stroke-width:2px,color:#000
    style Web fill:#bfb,stroke:#333,stroke-width:2px,color:#000
```

</details>

---

## ✅ When to use this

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

## ⚡ Quickstart

Prerequisites: Windows 10/11, Rust (MSVC toolchain), Node/Python for your own web service, [NSSM](https://nssm.cc/release/nssm-2.24.zip) (`win64\nssm.exe` → `deployment\windows\tools\`), [Inno Setup 6](https://jrsoftware.org/isdl.php), and Python + Pillow only if you regenerate icons.

<details>
<summary>Click to expand the 6 steps</summary>

1. **Scaffold your app** — copies `template/` and stamps the app name, slug, identifier, ports, install dir and a fresh Inno `AppId` GUID everywhere:
   ```powershell
   .\new-app.ps1 -Name InvoiceDesk -Dest C:\src\invoicedesk
   # optional: -ApiPort 8011 -WebPort 3011 -Identifier com.acme.invoicedesk -InstallDir "C:\Program Files\InvoiceDesk"
   ```
2. **Replace the placeholder icons** with your brand art:
   ```powershell
   python scripts\make-icons.py --source brand-1024.png --out C:\src\invoicedesk\desktop\src-tauri\icons
   ```
3. **Configure the services** — in `deployment\windows\install-services.ps1` set `$ApiExe`, `$ApiArgs`, `$WebExe`, `$WebArgs` (and `$InstallDir` if your code lives elsewhere).
4. **Build the shell** — in `desktop\src-tauri\` run `cargo build --release` (first build is slow; run it in the background).
5. **Install services** (elevated PowerShell) and let the script verify health for you:
   ```powershell
   powershell -ExecutionPolicy Bypass -File deployment\windows\install-services.ps1
   powershell -ExecutionPolicy Bypass -File deployment\windows\verify.ps1   # re-check anytime
   ```
6. **Compile the installer** with `ISCC.exe deployment\installer\InvoiceDesk.iss` (output lands in `dist\`), then test a silent install:
   `dist\InvoiceDesk-Setup-0.1.0.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` — expect exit code 0.

</details>

See [`docs/`](./docs/) for the full walkthrough and troubleshooting.

## Validation status

What's actually been proven, honestly:

- **Proven on real apps:** the pattern ships in production apps (Python API + Next.js web) — silent install verified, services healthy, uninstall preserves data.
- **Generic template:** scaffolded fresh with `new-app.ps1`, PSScriptAnalyzer clean, `cargo check --locked` green in CI, placeholder icons included.
- **Different-stack example:** [`examples/node-only-validation/`](./examples/node-only-validation/) — zero-dependency Node services on non-default ports; scaffold stamping, restrictive localhost-only CSP, and direct service runs verified. Full NSSM + installer E2E for that example is manual via [`scripts/test-installer.ps1`](./scripts/test-installer.ps1).
- **Not yet:** a second full production adoption by someone else, and automated installer E2E in CI. Both are tracked as the path to "production-ready starter" — see the example README for details.

## 🤖 Use it from an AI agent (MCP)

[`mcp/`](./mcp/README.md) ships **tecxeify-mcp**, a small MCP server so AI
clients can scaffold and validate apps with typed tools instead of
improvising:

```bash
claude mcp add tecxeify -- npx -y tecxeify-mcp
```

Tools: `scaffold_app`, `validate_scaffold`, `check_ports`, `get_doc`
(+ docs as `tecxeify://docs/...` resources). See [`mcp/README.md`](./mcp/README.md)
for OpenCode / generic client config.

## 📁 Repo layout

```text
tecxeify/
├── README.md
├── AGENTS.md               # rules for AI agents applying this pattern
├── new-app.ps1             # scaffolder: copy template/ + stamp names/ports/GUID
├── mcp/                    # tecxeify-mcp: MCP server (scaffold/validate/docs tools)
├── LICENSE
├── scripts/
│   ├── make-icons.py       # PNG/ICO generator from a square brand image (Pillow)
│   └── test-installer.ps1  # installer E2E smoke test (install -> uninstall -> data preserved)
├── examples/
│   └── node-only-validation/   # zero-dep Node example on non-default ports
├── .github/workflows/
│   └── ci.yml              # PSScriptAnalyzer + cargo check + scaffolder smoke test
├── docs/
│   ├── architecture.md
│   ├── tauri-shell.md
│   ├── windows-services.md
│   ├── installer.md
│   └── troubleshooting.md
└── template/
    ├── desktop/            # Tauri 2 shell
    │   ├── frontend/       #   fallback "starting…" page (polls, then redirects)
    │   └── src-tauri/      #   Cargo.toml, build.rs, tauri.conf.json, src/main.rs, icons/
    └── deployment/
        ├── windows/        #   install-services.ps1, uninstall-services.ps1, verify.ps1
        └── installer/      #   Inno Setup script
```

## 📍 Where things get installed

| What | Where |
|---|---|
| Desktop shell (Inno installer, `PrivilegesRequired=lowest`) | `%LOCALAPPDATA%\Programs\<App>` (or `{autopf}\<App>` if installed elevated) |
| Service code (`$InstallDir` in `install-services.ps1`) | `C:\Program Files\<App>` by default |
| Logs, config, data | `%ProgramData%\<App>\logs\` — preserved by uninstall |
| Installer output | `dist\<App>-Setup-<version>.exe` |

## ⚠️ Known limitations

- **Windows only.** No macOS/Linux packaging scripts.
- **No auto-update and no code signing.** Users will see a SmartScreen prompt until you sign the exe/installer; updates mean shipping a new installer.
- **Services are a separate elevated step.** The installer intentionally does not register services or ship secrets.
- **WebView2 runtime required.** Preinstalled on Windows 11 and most Windows 10 machines; the Tauri bootstrap can install it otherwise.
- **Not a sandbox.** The web UI and the local API trust each other on `127.0.0.1`; don't bind the services to `0.0.0.0`.

## 🎫 License

MIT — see [LICENSE](./LICENSE).

<!--
  __    __  ______   _______  __   __  _______  __    _  __   __  _______ 
 |  \  |  \|   _  \ |   ____||  |_|  ||   ____||  |  | ||  |_|  ||   ____|
 |   \ |   ||  |_)  ||  __|   |       ||  |__   |  |  | ||       |||  __|
 |    \|   ||      / | |___   |       ||   __|  |  |  | ||       ||| |___ 
 |  . `   ||     \  |   __|  | ||_|| ||  |____ |  |  | || ||_|| ||   __|
 |  |\   ||  .   \  | |____  |     |_||   ____||  |__| || |_| || | |____ 
 |__| \__||__| |__||______|  |_____| |_|     |_______||_| |_||_||______|
-->
