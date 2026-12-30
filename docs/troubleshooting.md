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
Pick free ports and update them *everywhere* (service scripts, Tauri window
URL, frontend env).

## Changed `NEXT_PUBLIC_API_URL` but the app still calls the old port

`NEXT_PUBLIC_*` vars are baked into the JS bundle at build time. After
changing frontend env you must:

1. Rebuild the frontend (`npm run build`).
2. Restart the web service.
3. Verify: grep the build output for the port number.

## Service won't start (events 7000/7009)

The exe isn't responding to the Service Control Manager — you registered a
plain console exe directly. Use NSSM instead (see `windows-services.md`).

## WinSW side-by-side error

Don't use WinSW for this pattern — observed config errors on the reference
machine. NSSM is the proven path.

## Shell opens to a blank/error page

The web service probably isn't up yet. The bundled fallback page polls the
login URL every 2s and redirects when it responds. If it never redirects,
check the service: `Get-Service <App>*` and the logs in
`%ProgramData%\<App>\logs\`.

## Second launch opens a second window

The single-instance plugin isn't wired up. It must be registered before the
window is created, and on a second instance it should focus/unminimize the
existing window.

## PowerShell throws encoding errors calling nssm.exe

Call native exes with `Start-Process -Wait` instead of `&`.

## First Tauri build takes forever

Normal on small machines (debug ~14 min, release ~16 min). Build in the
background and continue with installer/service work meanwhile. Also make
sure the cargo bin directory is on PATH in the shell you're building from.
