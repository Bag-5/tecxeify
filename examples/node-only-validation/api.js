// Zero-dependency Node API used to validate the Tecxeify template on a
// non-Python stack. Serves GET /health/live -> 200 {"status":"ok"}.
"use strict";
const http = require("http");

const portArg = process.argv.indexOf("--port");
const port = portArg >= 0 ? Number(process.argv[portArg + 1]) : Number(process.env.API_PORT || 8001);

const server = http.createServer((req, res) => {
  if (req.url === "/health/live") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ status: "ok", service: "api", port }));
    return;
  }
  res.writeHead(404, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ error: "not found" }));
});
server.listen(port, "127.0.0.1", () => console.log(`api listening on http://127.0.0.1:${port}`));
