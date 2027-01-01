// Smoke test: connect to the built server over stdio, list tools, scaffold
// a "Nodeval" app into a temp dir, validate it, and probe ports + docs.
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const serverEntry = join(here, "..", "dist", "index.js");
const dest = join(mkdtempSync(join(tmpdir(), "tecxeify-mcp-smoke-")), "Nodeval");

const transport = new StdioClientTransport({ command: process.execPath, args: [serverEntry] });
const client = new Client({ name: "tecxeify-smoke", version: "0.1.0" }, { capabilities: {} });
await client.connect(transport);

const text = (r) => r.content?.map((c) => c.text ?? "").join("\n") ?? "";

try {
  const tools = await client.listTools();
  console.log("TOOLS:", tools.tools.map((t) => t.name).join(", "));
  for (const expected of ["scaffold_app", "validate_scaffold", "check_ports", "get_doc"]) {
    if (!tools.tools.some((t) => t.name === expected)) throw new Error(`missing tool ${expected}`);
  }

  const scaffold = await client.callTool({
    name: "scaffold_app",
    arguments: { name: "Nodeval", dest, apiPort: 8021, webPort: 3021, identifier: "com.example.nodeval" },
  });
  console.log("\nSCAFFOLD:\n" + text(scaffold));

  const validate = await client.callTool({ name: "validate_scaffold", arguments: { path: dest } });
  const vtext = text(validate);
  console.log("\nVALIDATE:\n" + vtext);
  if (!vtext.startsWith("VALID")) throw new Error("validate_scaffold did not return VALID");

  const ports = await client.callTool({ name: "check_ports", arguments: { ports: [8021, 3021] } });
  console.log("\nPORTS:\n" + text(ports));

  const doc = await client.callTool({ name: "get_doc", arguments: { page: "installer" } });
  const dtext = text(doc);
  console.log(`\nDOC installer: ${dtext.length} chars, starts: ${dtext.slice(0, 60).replace(/\n/g, " ")}...`);
  if (dtext.length < 500) throw new Error("get_doc returned suspiciously short content");

  // Failures must come back as MCP errors (isError), not plain text.
  const bad = await client.callTool({
    name: "scaffold_app",
    arguments: { name: "bad/name", dest },
  });
  console.log(`\nERROR PATH isError=${bad.isError}: ${text(bad).slice(0, 80)}`);
  if (bad.isError !== true) throw new Error("invalid scaffold_app call did not return isError=true");

  const resources = await client.listResources();
  console.log("\nRESOURCES:", resources.resources.map((r) => r.uri).join(", "));

  console.log("\nSMOKE TEST PASSED");
} finally {
  await client.close();
  rmSync(dirname(dest), { recursive: true, force: true });
}
