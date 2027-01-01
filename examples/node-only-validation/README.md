# Validation example: Node-only stack

Proves the Tecxeify template works on a stack that is **not** the original
Python (uvicorn) + Next.js pairing. Both services here are zero-dependency
Node `http` servers — no `npm install`, nothing to build.

## What this validates

- `new-app.ps1` stamping (name, slug, identifier, ports, AppId, install dir)
- `install-services.ps1` with `$ApiExe = $WebExe = "node"` (resolved to an
  absolute path, registered via NSSM, health-polled)
- `verify.ps1` against real node services on non-default ports
- The restrictive CSP default in `tauri.conf.json` (localhost-only origins,
  ports stamped by the scaffolder)

## Run it

```powershell
# 1. Scaffold into a fresh folder OUTSIDE the tecxeify repo
.\new-app.ps1 -Name "Nodeval" -Dest C:\src\nodeval -ApiPort 8021 -WebPort 3021

# 2. Copy the two servers into the install dir used by the scaffolded installer
Copy-Item examples\node-only-validation\api.js,examples\node-only-validation\web.js -Destination "C:\Program Files\Nodeval"

# 3. In C:\src\nodeval\deployment\windows\install-services.ps1, set:
#      $ApiExe = "node";  $ApiArgs = "api.js --port $ApiPort"
#      $WebExe = "node";  $WebArgs = "web.js --port $WebPort --api-port $ApiPort"
#    ($InstallDir is already stamped to C:\Program Files\Nodeval)

# 4. Elevated: install + health-check both services
powershell -ExecutionPolicy Bypass -File C:\src\nodeval\deployment\windows\install-services.ps1

# 5. Re-verify anytime (no elevation needed)
powershell -ExecutionPolicy Bypass -File C:\src\nodeval\deployment\windows\verify.ps1 -AppName Nodeval -ApiPort 8021 -WebPort 3021
```

## Quick check without services (no elevation, no NSSM)

```powershell
node examples\node-only-validation\api.js --port 8021 &
node examples\node-only-validation\web.js --port 3021 --api-port 8021 &
Invoke-WebRequest http://127.0.0.1:8021/health/live   # {"status":"ok",...}
Invoke-WebRequest http://127.0.0.1:3021/login          # 200 HTML
```

## Status

Scaffold stamping + direct node runs verified against the template.
Full NSSM service install + Inno installer E2E: use
`scripts/test-installer.ps1` (see `docs/installer.md`) — that step needs
elevation and a compiled setup exe, so it is documented/run locally
rather than in CI.
