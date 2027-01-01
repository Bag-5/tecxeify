// Copies template/, docs/ and scripts/make-icons.py from the repo root into
// mcp/vendor/ so the published npm package is self-contained. Runs on
// `npm pack` / `npm publish` only; in-repo development resolves paths
// relative to the repo root instead.
import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const pkgRoot = join(here, "..");
const repoRoot = join(pkgRoot, "..");
const vendor = join(pkgRoot, "vendor");

if (!existsSync(join(repoRoot, "template"))) {
  // Already inside a packed tarball (no repo root) - nothing to vendor.
  process.exit(0);
}

rmSync(vendor, { recursive: true, force: true });
mkdirSync(vendor, { recursive: true });
cpSync(join(repoRoot, "template"), join(vendor, "template"), {
  recursive: true,
  filter: (src) =>
    !/(^|[\\/])(tools|target|gen|dist|node_modules|\.git)([\\/]|$)/.test(src),
});
cpSync(join(repoRoot, "docs"), join(vendor, "docs"), { recursive: true });
cpSync(join(repoRoot, "scripts", "make-icons.py"), join(vendor, "scripts", "make-icons.py"), {
  recursive: true,
});
// stderr, not stdout: `npm pack --json` consumers parse stdout as JSON.
console.error("vendored template/ + docs/ + scripts/make-icons.py into mcp/vendor/");
