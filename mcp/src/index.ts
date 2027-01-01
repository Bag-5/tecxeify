#!/usr/bin/env node
/**
 * Tecxeify MCP server.
 *
 * Exposes the Tecxeify pattern (Tauri 2 shell + NSSM Windows services +
 * Inno Setup installer) to AI clients as typed tools:
 *
 *   scaffold_app        - copy template/ and stamp identity/ports/GUID
 *   validate_scaffold   - required files, placeholder scan, CSP asserts
 *   check_ports         - probe 127.0.0.1 for free ports
 *   get_doc             - fetch a docs page as text
 *
 * Safety: typed params only (no arbitrary shell), outputs must resolve
 * outside the tecxeify repo, non-empty destinations need explicit force.
 */
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";
import { randomUUID } from "node:crypto";
import { connect } from "node:net";
import {
  cpSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  realpathSync,
  renameSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve, sep } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

// ---------------------------------------------------------------------------
// Path resolution: env override -> repo layout (../../template) -> vendor
// ---------------------------------------------------------------------------
const here = dirname(fileURLToPath(import.meta.url)); // .../mcp/dist

function resolveRoot(): string {
  const env = process.env.TECXEIFY_ROOT;
  if (env && existsSync(join(env, "template"))) return resolve(env);
  const repoLayout = resolve(here, "..", "..");
  if (existsSync(join(repoLayout, "template"))) return repoLayout;
  const vendored = join(here, "..", "vendor");
  if (existsSync(join(vendored, "template"))) return vendored;
  return repoLayout;
}

const ROOT = resolveRoot();
const TEMPLATE = join(ROOT, "template");
const DOCS = join(ROOT, "docs");

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
// Canonicalize a path symlink-aware: realpath the nearest existing ancestor
// (resolves symlinks/junctions on every platform) and append the remainder.
export function canonicalize(p: string): string {
  let current = resolve(p);
  const tail: string[] = [];
  while (!existsSync(current)) {
    const parent = dirname(current);
    if (parent === current) break;
    tail.unshift(current.slice(parent.length + 1));
    current = parent;
  }
  let base: string;
  try {
    base = realpathSync.native(current);
  } catch {
    base = current;
  }
  return tail.length ? join(base, ...tail) : base;
}

// Never scaffold into the tecxeify repo itself. Comparison is done on
// canonicalized paths so a symlink/junction into the repo cannot bypass it.
export function assertOutsideRepo(destAbs: string): void {
  const rootAbs = canonicalize(ROOT);
  const normalizedDest = canonicalize(destAbs);
  if (
    normalizedDest === rootAbs ||
    normalizedDest.startsWith(rootAbs + sep)
  ) {
    throw new Error(
      `Refusing to write inside the tecxeify repo (${normalizedDest}). Pick a destination outside the repo.`,
    );
  }
  if (!existsSync(TEMPLATE)) {
    throw new Error(`template/ not found under ${ROOT}. Set TECXEIFY_ROOT to the tecxeify repo.`);
  }
}

const TEXT_EXTS = new Set([
  ".json", ".toml", ".rs", ".html", ".ps1", ".iss", ".md", ".txt", ".cfg", ".cmd", ".yml", ".yaml",
]);
const SKIP_DIRS = new Set(["tools", "target", "gen", "dist", "node_modules", ".git"]);

function walk(dir: string): string[] {
  const out: string[] = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    // Skip symlinks/junctions: never follow a link out of the walked tree.
    if (entry.isSymbolicLink()) continue;
    const full = join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walk(full));
    else out.push(full);
  }
  return out;
}

function copyTree(from: string, to: string): void {
  mkdirSync(to, { recursive: true });
  for (const entry of readdirSync(from, { withFileTypes: true })) {
    if (entry.isSymbolicLink()) continue;
    if (entry.isDirectory() && SKIP_DIRS.has(entry.name)) continue;
    const src = join(from, entry.name);
    const dst = join(to, entry.name);
    if (entry.isDirectory()) copyTree(src, dst);
    else cpSync(src, dst);
  }
}

function extOf(p: string): string {
  const i = p.lastIndexOf(".");
  return i >= 0 ? p.slice(i).toLowerCase() : "";
}

// ---------------------------------------------------------------------------
// scaffold_app (TypeScript port of new-app.ps1)
// ---------------------------------------------------------------------------
interface ScaffoldParams {
  name: string;
  dest: string;
  apiPort?: number;
  webPort?: number;
  identifier?: string;
  installDir?: string;
  force?: boolean;
}

function scaffoldApp(p: ScaffoldParams) {
  const name = p.name;
  const apiPort = p.apiPort ?? 8001;
  const webPort = p.webPort ?? 3000;
  if (!/^[A-Za-z0-9][A-Za-z0-9 ._-]*$/.test(name)) {
    throw new Error(`Name '${name}' contains unsafe characters. Use letters, digits, spaces, '.', '_' or '-'.`);
  }
  if (apiPort < 1 || apiPort > 65535 || webPort < 1 || webPort > 65535) {
    throw new Error("Ports must be between 1 and 65535.");
  }
  if (apiPort === webPort) throw new Error("ApiPort and WebPort must differ.");

  const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
  if (!slug) throw new Error(`Could not derive a slug from '${name}'.`);
  const identifier = p.identifier ?? `com.example.${slug}`;
  if (!/^[A-Za-z0-9][A-Za-z0-9.-]*$/.test(identifier)) {
    throw new Error(`Identifier '${identifier}' must look like a reverse-DNS id.`);
  }
  const installDir = p.installDir ?? `C:\\Program Files\\${name}`;
  const dest = resolve(p.dest);
  assertOutsideRepo(dest);

  if (existsSync(dest) && !p.force) {
    const existing = readdirSync(dest);
    if (existing.length > 0) {
      throw new Error("Destination is not empty. Pass force=true to overwrite files in it.");
    }
  }

  const appId = randomUUID().toUpperCase();
  copyTree(join(TEMPLATE, "desktop"), join(dest, "desktop"));
  copyTree(join(TEMPLATE, "deployment"), join(dest, "deployment"));

  // Carry the icon generator along (same as new-app.ps1).
  const makeIconsSrc = join(ROOT, "scripts", "make-icons.py");
  const makeIconsVendor = join(ROOT, "vendor", "scripts", "make-icons.py");
  const makeIcons = existsSync(makeIconsSrc) ? makeIconsSrc : makeIconsVendor;
  if (existsSync(makeIcons)) {
    mkdirSync(join(dest, "scripts"), { recursive: true });
    cpSync(makeIcons, join(dest, "scripts", "make-icons.py"));
  }

  let stamped = 0;
  for (const file of walk(dest)) {
    if (!TEXT_EXTS.has(extOf(file))) continue;
    const orig = readFileSync(file, "utf8");
    let text = orig;
    text = text.split("11111111-2222-3333-4444-555555555555").join(appId);
    text = text.split("C:\\Program Files\\AppName").join(installDir);
    text = text.split("com.example.appname").join(identifier);
    text = text.split("appname").join(slug);
    // \b + (?<!\$) so $AppName (PS variable) and AppName= (Inno directive) survive.
    text = text.replace(/(?<!\$)\bAppName\b(?!=)/g, name);
    text = text.replace(/(?<![0-9])3000(?![0-9])/g, String(webPort));
    text = text.replace(/(?<![0-9])8001(?![0-9])/g, String(apiPort));
    if (text !== orig) {
      writeFileSync(file, text, "utf8");
      stamped++;
    }
  }

  const oldIss = join(dest, "deployment", "installer", "AppName.iss");
  if (existsSync(oldIss)) {
    renameSync(oldIss, join(dest, "deployment", "installer", `${name}.iss`));
  }

  return { name, slug, identifier, appId, dest, apiPort, webPort, installDir, filesStamped: stamped };
}

// ---------------------------------------------------------------------------
// validate_scaffold
// ---------------------------------------------------------------------------
const REQUIRED_FILES = [
  "desktop\\src-tauri\\Cargo.toml",
  "desktop\\src-tauri\\build.rs",
  "desktop\\src-tauri\\src\\main.rs",
  "desktop\\src-tauri\\tauri.conf.json",
  "desktop\\src-tauri\\icons\\icon.ico",
  "desktop\\src-tauri\\icons\\32x32.png",
  "desktop\\src-tauri\\icons\\128x128.png",
  "desktop\\src-tauri\\icons\\128x128@2x.png",
  "desktop\\frontend\\index.html",
  "deployment\\windows\\install-services.ps1",
  "deployment\\windows\\uninstall-services.ps1",
  "deployment\\windows\\verify.ps1",
];

function validateScaffold(root: string) {
  const base = resolve(root);
  const checks: Array<{ name: string; ok: boolean; detail?: string }> = [];
  const add = (name: string, ok: boolean, detail?: string) =>
    checks.push(detail ? { name, ok, detail } : { name, ok });

  for (const rel of REQUIRED_FILES) {
    add(`exists: ${rel}`, existsSync(join(base, rel)));
  }
  const issFiles = existsSync(join(base, "deployment", "installer"))
    ? readdirSync(join(base, "deployment", "installer")).filter((f) => f.endsWith(".iss"))
    : [];
  add("installer script present", issFiles.length === 1, issFiles.join(", ") || "none found");

  // Placeholder scan over text files.
  const leftovers: string[] = [];
  if (existsSync(base)) {
    for (const file of walk(base)) {
      if (!TEXT_EXTS.has(extOf(file))) continue;
      const text = readFileSync(file, "utf8");
      // Lowercase slug placeholder anywhere, or the display-name placeholder
      // (but not the legit $AppName PS variable or Inno AppName= directive).
      if (/\bappname\b/.test(text) || /(?<!\$)\bAppName\b(?!=)/.test(text) || text.includes("11111111-2222")) {
        leftovers.push(file.slice(base.length + 1));
      }
    }
  }
  add("no unresolved placeholders", leftovers.length === 0, leftovers.slice(0, 5).join("; ") || undefined);

  // Tauri config: parseable, no window url, restrictive localhost CSP.
  const confPath = join(base, "desktop", "src-tauri", "tauri.conf.json");
  if (existsSync(confPath)) {
    try {
      const cfg = JSON.parse(readFileSync(confPath, "utf8")) as Record<string, unknown>;
      const app = (cfg.app ?? {}) as Record<string, unknown>;
      const windows = (app.windows ?? []) as Array<Record<string, unknown>>;
      add("tauri.conf.json has no window url", !(windows[0] && "url" in windows[0]));
      const csp = ((app.security ?? {}) as Record<string, unknown>).csp;
      add(
        "CSP restrictive (non-empty, localhost-only)",
        typeof csp === "string" && csp.length > 0 && csp.includes("127.0.0.1") && !csp.includes("https://"),
        typeof csp === "string" ? undefined : "csp missing or null",
      );
    } catch (e) {
      add("tauri.conf.json parses", false, String(e));
    }
  }

  const passed = checks.filter((c) => c.ok).length;
  return { path: base, passed, total: checks.length, ok: passed === checks.length, checks };
}

// ---------------------------------------------------------------------------
// check_ports
// ---------------------------------------------------------------------------
function probePort(port: number, host = "127.0.0.1", timeoutMs = 300): Promise<boolean> {
  // resolves true if something is listening (port busy)
  return new Promise((res) => {
    const sock = connect({ port, host });
    const done = (busy: boolean) => {
      sock.destroy();
      res(busy);
    };
    sock.setTimeout(timeoutMs);
    sock.once("connect", () => done(true));
    sock.once("timeout", () => done(false));
    sock.once("error", () => done(false));
  });
}

// ---------------------------------------------------------------------------
// Docs
// ---------------------------------------------------------------------------
const DOC_PAGES: Record<string, string> = {
  architecture: join(DOCS, "architecture.md"),
  "tauri-shell": join(DOCS, "tauri-shell.md"),
  "windows-services": join(DOCS, "windows-services.md"),
  installer: join(DOCS, "installer.md"),
  troubleshooting: join(DOCS, "troubleshooting.md"),
  readme: join(ROOT, "README.md"),
  agents: join(ROOT, "AGENTS.md"),
};

function textResult(text: string) {
  return { content: [{ type: "text" as const, text }] };
}

// Failures must be marked isError so clients can distinguish a failed tool
// call from a successful text response.
function errorResult(tool: string, e: unknown) {
  const msg = e instanceof Error ? e.message : String(e);
  return {
    content: [{ type: "text" as const, text: `${tool} failed: ${msg}` }],
    isError: true,
  };
}

// ---------------------------------------------------------------------------
// Server
// ---------------------------------------------------------------------------
const server = new McpServer({ name: "tecxeify-mcp", version: "0.1.0" });

server.registerTool(
  "scaffold_app",
  {
    title: "Scaffold a new desktop app",
    description:
      "Copy the Tecxeify template into dest and stamp app identity: name, slug, reverse-DNS identifier, API/web ports, install dir, and a fresh Inno AppId GUID. Mirrors new-app.ps1 (refuses to scaffold into the tecxeify repo or a non-empty folder without force=true).",
    inputSchema: z.object({
      name: z.string().min(1).describe("App display name, e.g. 'InvoiceDesk'"),
      dest: z.string().min(1).describe("Destination folder outside the tecxeify repo"),
      apiPort: z.number().int().min(1).max(65535).optional().describe("API service port (default 8001)"),
      webPort: z.number().int().min(1).max(65535).optional().describe("Web service port (default 3000)"),
      identifier: z.string().optional().describe("Reverse-DNS id (default com.example.<slug>)"),
      installDir: z.string().optional().describe("Where service code lives (default C:\\Program Files\\<Name>)"),
      force: z.boolean().optional().describe("Overwrite files if dest is not empty (default false)"),
    }),
  },
  async (args) => {
    try {
      const r = scaffoldApp(args);
      return textResult(
        `Scaffolded '${r.name}' into ${r.dest}\n` +
          `  slug: ${r.slug}\n  identifier: ${r.identifier}\n  appId: ${r.appId}\n` +
          `  ports: API ${r.apiPort}, Web ${r.webPort}\n  installDir: ${r.installDir}\n  filesStamped: ${r.filesStamped}\n\n` +
          `Next: edit deployment\\windows\\install-services.ps1 (exe/args), ` +
          `build with cargo build --release in desktop\\src-tauri, ` +
          `then run validate_scaffold.`,
      );
    } catch (e) {
      return errorResult("scaffold_app", e);
    }
  },
);

server.registerTool(
  "validate_scaffold",
  {
    title: "Validate a scaffolded app",
    description:
      "Checks a scaffolded project: required template files present, no unresolved placeholders, installer script present, tauri.conf.json parses with no window url and a restrictive localhost-only CSP.",
    inputSchema: z.object({
      path: z.string().min(1).describe("Folder containing desktop\\ and deployment\\ (a scaffolded app root)"),
    }),
  },
  async ({ path }) => {
    try {
      const r = validateScaffold(path);
      const lines = r.checks.map((c) => `${c.ok ? "OK  " : "FAIL"} ${c.name}${c.detail ? ` — ${c.detail}` : ""}`);
      return textResult(`${r.ok ? "VALID" : "INVALID"} (${r.passed}/${r.total} checks passed) for ${r.path}\n` + lines.join("\n"));
    } catch (e) {
      return errorResult("validate_scaffold", e);
    }
  },
);

server.registerTool(
  "check_ports",
  {
    title: "Check localhost ports",
    description: "Probes each port on 127.0.0.1 and reports whether it is free (nothing listening) or busy.",
    inputSchema: z.object({
      ports: z.array(z.number().int().min(1).max(65535)).min(1).describe("Ports to probe on 127.0.0.1"),
    }),
  },
  async ({ ports }) => {
    const results = await Promise.all(
      ports.map(async (port) => ({ port, free: !(await probePort(port)) })),
    );
    return textResult(results.map((r) => `${r.port}: ${r.free ? "free" : "BUSY"}`).join("\n"));
  },
);

server.registerTool(
  "get_doc",
  {
    title: "Get a Tecxeify doc page",
    description:
      "Returns a Tecxeify doc as markdown text. Pages: architecture, tauri-shell, windows-services, installer, troubleshooting, readme, agents.",
    inputSchema: z.object({
      page: z.enum(["architecture", "tauri-shell", "windows-services", "installer", "troubleshooting", "readme", "agents"]),
    }),
  },
  async ({ page }) => {
    try {
      const file = DOC_PAGES[page];
      if (!file || !existsSync(file)) return errorResult("get_doc", new Error(`Doc page '${page}' not found.`));
      return textResult(readFileSync(file, "utf8"));
    } catch (e) {
      return errorResult("get_doc", e);
    }
  },
);

for (const [page, file] of Object.entries(DOC_PAGES)) {
  server.registerResource(
    `doc-${page}`,
    `tecxeify://docs/${page}`,
    { title: `Tecxeify doc: ${page}`, mimeType: "text/markdown" },
    async (uri) => ({
      contents: existsSync(file)
        ? [{ uri: uri.href, text: readFileSync(file, "utf8"), mimeType: "text/markdown" }]
        : [],
    }),
  );
}

// ---------------------------------------------------------------------------
// Exports for tests (importing this module must not start the server).
// ---------------------------------------------------------------------------
export { scaffoldApp, validateScaffold, probePort, ROOT, TEMPLATE, DOCS };
export type { ScaffoldParams };

// ---------------------------------------------------------------------------
async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
  console.error("tecxeify-mcp running on stdio");
}

const isEntrypoint =
  process.argv[1] != null && import.meta.url === pathToFileURL(process.argv[1]).href;
if (isEntrypoint) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
