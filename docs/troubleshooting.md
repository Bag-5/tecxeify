# Troubleshooting

## "msedgewebview2.exe is running — is that Edge?"

No. Tauri's Windows webview is WebView2, a shared Chromium runtime used by
many apps (Teams, widgets, Office add-ins…). The processes are named
`msedgewebview2.exe` but it's not the Edge browser. Tell users this before
they test the desktop exe; the in-browser dashboard remains available.

## Port already in use

Check what's listening before choosing ports:

```powershell
Get-NetTCPConnection -State Listen | Sort-Object LocalPort
```

Common collisions: 8000 (other local APIs), 3000 (leftover dev servers).
Pick free ports and update them *everywhere*: `$ApiPort`/`$WebPort` in
`install-services.ps1` and `verify.ps1`, and the `target` URL in
`frontend/index.html`. Re-running `new-app.ps1` stamps all of them together.

## Changed `NEXT_PUBLIC_API_URL` but the app still calls the old port

`NEXT_PUBLIC_*` vars are baked into the JS bundle at build time. After
changing frontend env you must:

1. Rebuild the frontend (`npm run build`).
2. Restart the web service.
3. Verify: grep the build output for the port number.

## `cargo build` fails: "couldn't read src/main.rs"

`Cargo.toml` is in the wrong folder. It must sit in `desktop\src-tauri\`
next to `build.rs` and `src\`, not in `desktop\`. Run builds from
`desktop\src-tauri\`.

## `cargo build` fails: icon file not found

`tauri.conf.json` references `icons/32x32.png`, `128x128.png`,
`128x128@2x.png`, `icon.ico`. Generate them with
`python scripts\make-icons.py --out desktop\src-tauri\icons` (or from your
brand art with `--source`).

## Service won't start (events 7000/7009)

The exe isn't responding to the Service Control Manager — you registered a
plain console exe directly. Use NSSM instead (see `windows-services.md`).

## WinSW side-by-side error

Don't use WinSW for this pattern — observed config errors on the reference
machine. NSSM is the proven path.

## `nssm set` seems to ignore spaces / "unrecognized parameter"

`Start-Process -ArgumentList` does not quote arguments. Any value with a
space (`AppName API`, `C:\Program Files\AppName`, `-m uvicorn ...`) must be
wrapped in quotes — the template's `Invoke-Nssm` helper does this.

## Only one of several `AppEnvironmentExtra` variables took effect

Each `nssm set <svc> AppEnvironmentExtra K=V` **replaces** the whole
environment. Pass all pairs in a single call:
`nssm set <svc> AppEnvironmentExtra K1=V1 K2=V2`.

## Service starts then exits immediately

Run `verify.ps1` — it prints service status and the last lines of
`%ProgramData%\<App>\logs\<svc>.out.log` / `.err.log`. Typical causes: the
bare exe name isn't on the SYSTEM PATH (the install script resolves it to an
absolute path, so re-run it after installing the runtime), wrong
`AppDirectory`, or a crash in your entrypoint.

## Shell opens to a blank/error page

The web service probably isn't up yet. The window loads the bundled fallback
page (`frontend/index.html`), which polls the login URL every 2s and
redirects when it answers; after ~30s it shows a hint with the log path. If
it never redirects, run `verify.ps1` and check `%ProgramData%\<App>\logs\`.

If you see a Tauri/WebView error page instead of the "Starting…" page, check
that `tauri.conf.json` does **not** have an `app.windows[].url` entry — that
bypasses the fallback page.

## Fallback page never redirects even though the service is up

It probes with `fetch(target, { mode: "no-cors" })` because the page runs on
`http://tauri.localhost` and a normal cross-origin fetch needs CORS headers
your app probably doesn't send. If you replaced the page with your own
`fetch` + `res.ok` check, that's the bug — switch to `no-cors` (resolve =
reachable).

## Second launch opens a second window

The single-instance plugin isn't wired up. It must be registered before the
window is created, and on a second instance it should focus/unminimize the
existing window. If the user closed the window earlier, it should still exist
because `CloseRequested` hides it instead of destroying it.

## Tray icon missing / no tray menu

`TrayIconBuilder` needs an explicit icon on Windows:
`.icon(app.default_window_icon().unwrap().clone())`. Without it the tray can
be invisible and "Open dashboard"/"Quit" unreachable.

## PowerShell throws encoding errors calling nssm.exe

Call native exes with `Start-Process -Wait -PassThru` instead of `&`.

## First Tauri build takes forever

Normal on small machines (debug ~14 min, release ~16 min). Build in the
background and continue with installer/service work meanwhile. Also make
sure the cargo bin directory (`~/.cargo/bin`) is on PATH in the shell you're
building from.
