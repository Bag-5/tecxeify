# tecxeify-mcp

MCP server for the [Tecxeify](https://github.com/Bag-5/tecxeify) pattern —
turn a webapp into a real Windows desktop app (Tauri 2 shell + NSSM services +
Inno Setup installer). Lets AI clients scaffold and validate apps with typed
tools instead of improvising from docs.

## Tools

| Tool | Description |
|---|---|
| `scaffold_app` | Copy `template/` and stamp name/slug/identifier/ports/AppId/install dir (TS port of `new-app.ps1`; refuses to write into the tecxeify repo or a non-empty dest without `force`) |
| `validate_scaffold` | Required files, unresolved-placeholder scan, installer present, restrictive localhost-only CSP |
| `check_ports` | Probe ports on `127.0.0.1`: free vs busy |
| `get_doc` | Fetch a docs page (`architecture`, `tauri-shell`, `windows-services`, `installer`, `troubleshooting`, `readme`, `agents`) |

Docs are also exposed as resources: `tecxeify://docs/<page>`.

## Add it to your AI client

### Claude Code

```bash
claude mcp add tecxeify -- npx -y tecxeify-mcp
```

### OpenCode (`opencode.json`)

```json
{
  "mcp": {
    "tecxeify": {
      "type": "local",
      "command": ["npx", "-y", "tecxeify-mcp"],
      "enabled": true
    }
  }
}
```

### Generic MCP client (stdio JSON)

```json
{
  "mcpServers": {
    "tecxeify": {
      "command": "npx",
      "args": ["-y", "tecxeify-mcp"]
    }
  }
}
```

## Run from this repo instead

```powershell
cd mcp
npm install
npm run build
node dist/index.js
```

Point `TECXEIFY_ROOT` at a tecxeify checkout if the server can't find
`template/` relative to itself.

## Develop

```powershell
npm run build
node scripts/smoke.mjs   # client round-trip: scaffold -> validate -> ports -> doc
```

`npm pack`/`npm publish` runs `scripts/prepare-vendor.mjs`, which copies
`template/`, `docs/` and `scripts/make-icons.py` into `vendor/` so the
published package is self-contained.
