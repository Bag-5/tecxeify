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
| Agent (optional) | your worker entrypoint | installed/started only when `-StartAgent` is passed and `$AgentExe` is configured |

`install-services.ps1` (run elevated) for each service:

1. `nssm stop` / `nssm remove` if it already exists (idempotent re-installs; failures allowed).
2. `nssm install <name> <exe>`, then set DisplayName, Description,
   AppParameters, AppDirectory. Bare exe names (`python`, `node`) are resolved
   to absolute paths first, because services see the SYSTEM PATH, not the
   user's PATH.
3. Stdout and stderr go to **separate** files —
   `%ProgramData%\<App>\logs\<svc>.out.log` and `.err.log` — rotated at
   10 MB. NSSM recommends against pointing both at the same file.
4. `Start SERVICE_AUTO_START`; `AppExit Default Restart` with 10s delay.
5. Extra env vars via **one** `AppEnvironmentExtra` call
   (`nssm set <svc> AppEnvironmentExtra K1=V1 K2=V2`). Calling it once per
   variable replaces the whole value, so only the last one would survive.
6. After `Start-Service`, the script polls the health endpoints
   (`$ApiHealthPath` on the API port, `$WebHealthPath` on the web port) and
   prints service status + recent log lines if they don't answer.

### PowerShell ↔ NSSM pitfalls

- **Quote arguments yourself.** `Start-Process -ArgumentList @("set", $n, "AppDirectory", "C:\Program Files\App")`
  joins the array with spaces and does **not** quote elements — NSSM sees
  `C:\Program` and `Files\App` as separate args. The scripts wrap any arg
  containing whitespace in quotes.
- Use `Start-Process -Wait -PassThru` and check `.ExitCode`; calling
  `& nssm.exe` directly can throw console-encoding errors.
- `Start-Process -ArgumentList` on PowerShell 5.1 has the same joining
  behavior; the quoting helper works on both 5.1 and 7+.

## Verify

```powershell
powershell -ExecutionPolicy Bypass -File .\verify.ps1
```

Exit code 0 only when both required services are installed, Running and
answering HTTP. Checks `Get-Service`, `/health/live` on the API port and
`/login` on the web port, reports the optional agent without failing, and
dumps the last log lines on failure.

## Uninstall

`uninstall-services.ps1`: checks `nssm.exe` exists, stops + removes each
service, reports non-zero exits. **Never** deletes `%ProgramData%\<App>` —
config, logs, and data survive uninstall by design.

## Repo hygiene

`.gitignore` generated `*.cmd` launchers, `tools\` (the NSSM binary is
machine-specific) and `dist\`. Commit the `.ps1` scripts only.
