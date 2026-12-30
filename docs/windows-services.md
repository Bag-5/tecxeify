# Windows services with NSSM

## Why NSSM

- **Not WinSW:** the copied binary failed with a side-by-side config error on the reference machine.
- **Not `New-Service` + console exe:** Windows times out waiting for a console app to answer SCM control requests (events 7000/7009). NSSM wraps any exe correctly.

## Getting NSSM

```powershell
curl.exe -L --fail -o nssm.zip https://nssm.cc/release/nssm-2.24.zip
# extract; copy win64\nssm.exe into deployment\windows\tools\
```

(`curl.exe` worked where PowerShell `Invoke-WebRequest` aborted mid-download.)

## Service pattern

| Service | Example command | Bind |
|---|---|---|
| API | `python -m uvicorn app.main:app --host 127.0.0.1 --port 8001` | `127.0.0.1:8001` |
| Web | `node ... next start` (env `NEXT_PUBLIC_API_URL=http://127.0.0.1:8001`) | `127.0.0.1:3000` |
| Agent (optional) | your worker entrypoint | started only when enrolled (`-StartAgent`) |

`install-services.ps1` (run elevated) for each service:

1. `nssm stop` / `nssm remove` if it already exists (idempotent re-installs).
2. `nssm install <name> <exe>`, then set DisplayName, Description,
   AppParameters, AppDirectory.
3. Stdout + stderr → `%ProgramData%\<App>\logs\<svc>.log`, rotate at 10 MB.
4. `Start SERVICE_AUTO_START`; `AppExit Default Restart` with 10s delay.
5. Extra env vars via `AppEnvironmentExtra`.

Invoke native exes from PowerShell via `Start-Process -Wait` — calling
`& exe` directly can throw console-encoding errors.

## Uninstall

`uninstall-services.ps1`: stop + `nssm remove <name> confirm` for each
service. **Never** deletes `%ProgramData%\<App>` — config, logs, and data
survive uninstall by design.

## Verify

```powershell
Get-Service <App>*
Invoke-WebRequest http://127.0.0.1:<apiport>/health/live
Invoke-WebRequest http://127.0.0.1:<webport>/login
```

## Repo hygiene

`.gitignore` generated `*.cmd` launchers and `tools\` (the NSSM binary is
machine-specific). Commit the `.ps1` scripts only.
