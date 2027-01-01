// Unit tests for tecxeify-mcp guards and validation logic.
// Run after build: npm run build && node --test test/
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, symlinkSync, writeFileSync, existsSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  scaffoldApp,
  validateScaffold,
  canonicalize,
  assertOutsideRepo,
  ROOT,
} from "../dist/index.js";

function tempDest() {
  return join(mkdtempSync(join(tmpdir(), "tecxeify-mcp-test-")), "app");
}

test("scaffold rejects invalid names", () => {
  assert.throws(() => scaffoldApp({ name: "bad/name", dest: tempDest() }), /unsafe characters/);
  assert.throws(() => scaffoldApp({ name: "bad;rm -rf", dest: tempDest() }), /unsafe characters/);
  assert.throws(() => scaffoldApp({ name: ".hidden", dest: tempDest() }), /unsafe characters/);
});

test("scaffold rejects conflicting / out-of-range ports", () => {
  assert.throws(
    () => scaffoldApp({ name: "Ok", dest: tempDest(), apiPort: 3000, webPort: 3000 }),
    /must differ/,
  );
  assert.throws(
    () => scaffoldApp({ name: "Ok", dest: tempDest(), apiPort: 70000 }),
    /Ports must be between/,
  );
});

test("scaffold refuses dest inside the tecxeify root", () => {
  assert.throws(() => scaffoldApp({ name: "Ok", dest: join(ROOT, "inside-test") }), /inside the tecxeify repo/);
});

test("scaffold refuses non-empty dest without force, allows with force", () => {
  const dest = tempDest();
  mkdirSync(dest, { recursive: true });
  writeFileSync(join(dest, "existing.txt"), "hi");
  assert.throws(() => scaffoldApp({ name: "Ok", dest }), /not empty/);
  const r = scaffoldApp({ name: "Ok", dest, force: true });
  assert.equal(r.name, "Ok");
  assert.ok(existsSync(join(dest, "desktop", "src-tauri", "tauri.conf.json")));
});

test("canonicalize resolves a junction into the repo (symlink-aware guard)", () => {
  const linkDir = mkdtempSync(join(tmpdir(), "tecxeify-link-"));
  const link = join(linkDir, "sneaky");
  try {
    symlinkSync(ROOT, link, "junction");
  } catch {
    // Junction creation can require privileges on some Windows setups; skip if unavailable.
    return;
  }
  const canon = canonicalize(link);
  assert.throws(() => assertOutsideRepo(join(link, "evil")), /inside the tecxeify repo/, canon);
});

test("scaffold happy path: stamped files validate clean", async () => {
  const dest = tempDest();
  const r = scaffoldApp({ name: "Nodeval", dest, apiPort: 8021, webPort: 3021, identifier: "com.example.nodeval" });
  assert.equal(r.slug, "nodeval");
  assert.match(r.appId, /^[0-9A-F]{8}-[0-9A-F-]{27,}$/);
  const v = validateScaffold(dest);
  assert.equal(v.ok, true, JSON.stringify(v.checks.filter((c) => !c.ok)));
});

test("validate_scaffold on a missing path reports failures, does not throw", () => {
  const v = validateScaffold(join(tmpdir(), "tecxeify-definitely-missing-xyz"));
  assert.equal(v.ok, false);
  assert.ok(v.checks.length > 0);
  assert.ok(v.checks.every((c) => !c.ok || c.name.startsWith("no unresolved")));
});

test("validate_scaffold flags unresolved placeholders", () => {
  const dest = tempDest();
  scaffoldApp({ name: "Leftover", dest, force: true });
  // Re-introduce a placeholder into a text file.
  const conf = join(dest, "desktop", "src-tauri", "tauri.conf.json");
  writeFileSync(conf, readFileSync(conf, "utf8").replace('"Leftover"', '"AppName"'));
  const v = validateScaffold(dest);
  const check = v.checks.find((c) => c.name === "no unresolved placeholders");
  assert.equal(check.ok, false);
});
