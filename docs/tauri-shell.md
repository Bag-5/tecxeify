# Tauri 2 shell

Reference layout (see `template/desktop/`):

```
desktop/
├── Cargo.toml
├── build.rs
├── frontend/
│   └── index.html          # fallback poller page (frontendDist)
└── src-tauri/
    ├── tauri.conf.json
    ├── capabilities/default.json
    ├── icons/              # 32x32.png, 128x128.png, 128x128@2x.png, icon.ico
    └── src/main.rs
```

Key points:

- **Single instance:** second launch focuses the existing window instead of opening a duplicate.
- **Window state:** remembers size/position across launches.
- **Tray:** Open dashboard / Quit. `show_dashboard` = show + unminimize + focus.
- **Window:** 1440×900 default, 1024×640 minimum, centered, loads `http://127.0.0.1:<webport>`, `csp: null` (it's pointing at your own local service).
- **Fallback page:** `frontend/index.html` polls the login URL every 2 seconds and redirects when the service responds — so a fast shell launch before services are ready still lands on the app.

## Icons

Generate all sizes from one brand source image (1024×1024 PNG) with Pillow:
`32x32.png`, `128x128.png`, `128x128@2x.png` (256), and a multi-size
`icon.ico` (16, 24, 32, 48, 64, 128, 256).

## Build notes

- Rust's cargo bin may not be on PATH in fresh shells — add the cargo bin dir to PATH first.
- First builds are slow on small machines (debug ~14 min, release ~16 min). Run builds in the background.
- **WebView2:** Tauri renders through WebView2 (`msedgewebview2.exe`). This is not the Edge browser, but warn users who dislike Edge-like processes before they test the exe. The web dashboard in their own browser remains the light default.
