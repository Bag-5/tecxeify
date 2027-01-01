// Zero-dependency Node web server used to validate the Tecxeify template on
// a non-Next.js stack. Serves GET /login (what verify.ps1 probes) plus a
// minimal page that fetches the API, proving API URL wiring works.
"use strict";
const http = require("http");

const portArg = process.argv.indexOf("--port");
const port = portArg >= 0 ? Number(process.argv[portArg + 1]) : Number(process.env.WEB_PORT || 3000);
const apiPortArg = process.argv.indexOf("--api-port");
const apiPort = apiPortArg >= 0 ? Number(process.argv[apiPortArg + 1]) : Number(process.env.API_PORT || 8001);

const server = http.createServer((req, res) => {
  if (req.url === "/login") {
    res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
    res.end(`<!doctype html><title>Node-only validation</title>
<h1>Tecxeify node-only validation app</h1>
<p>API base: <code>http://127.0.0.1:${apiPort}</code></p>
<script>
fetch("http://127.0.0.1:${apiPort}/health/live").then(r=>r.text()).then(t=>{
  document.body.insertAdjacentHTML("beforeend", "<pre>" + t + "</pre>");
});
</script>`);
    return;
  }
  res.writeHead(404, { "Content-Type": "text/plain" });
  res.end("not found");
});
server.listen(port, "127.0.0.1", () => console.log(`web listening on http://127.0.0.1:${port}`));
