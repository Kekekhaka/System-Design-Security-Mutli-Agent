// Firecrawl shim: sits between OpenClaw and self-hosted Firecrawl.
//
// OpenClaw's Firecrawl plugin always sends `maxAge` and `storeInCache` on
// /v2/scrape. Those are Firecrawl-cloud fields: the open-source API validates
// with a strict schema and answers 400 "Unrecognized key in body". This proxy
// removes them (top level and inside scrapeOptions) and forwards everything
// else unchanged. Zero dependencies; Node 18+.
//
// Env: UPSTREAM (default http://firecrawl-api:3002), PORT (default 3003).

import http from "node:http";

const UPSTREAM = new URL(process.env.UPSTREAM || "http://firecrawl-api:3002");
const PORT = Number(process.env.PORT || 3003);
const MAX_BODY = 1024 * 1024;
const CLOUD_ONLY_KEYS = ["maxAge", "storeInCache"];

function stripCloudOnly(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) return { body, removed: [] };
  const removed = [];
  const clean = { ...body };
  for (const key of CLOUD_ONLY_KEYS) {
    if (key in clean) { delete clean[key]; removed.push(key); }
  }
  if (clean.scrapeOptions && typeof clean.scrapeOptions === "object") {
    clean.scrapeOptions = { ...clean.scrapeOptions };
    for (const key of CLOUD_ONLY_KEYS) {
      if (key in clean.scrapeOptions) { delete clean.scrapeOptions[key]; removed.push(`scrapeOptions.${key}`); }
    }
  }
  return { body: clean, removed };
}

// payload: the rewritten JSON body, or undefined to stream the request through as-is.
function forward(req, res, payload) {
  const headers = { ...req.headers, host: UPSTREAM.host };
  if (payload !== undefined) {
    delete headers["transfer-encoding"];
    headers["content-length"] = Buffer.byteLength(payload);
  }
  const upstream = http.request(
    { protocol: UPSTREAM.protocol, hostname: UPSTREAM.hostname, port: UPSTREAM.port,
      path: req.url, method: req.method, headers },
    (up) => { res.writeHead(up.statusCode || 502, up.headers); up.pipe(res); },
  );
  upstream.on("error", (err) => {
    if (!res.headersSent) res.writeHead(502, { "content-type": "application/json" });
    res.end(JSON.stringify({ success: false, error: `shim: upstream unreachable (${err.code || err.message})` }));
  });
  if (payload === undefined) req.pipe(upstream);
  else upstream.end(payload);
}

const server = http.createServer((req, res) => {
  if (req.method === "GET" && req.url === "/healthz") {
    res.writeHead(200, { "content-type": "text/plain" });
    return res.end("ok");
  }
  if (req.method !== "POST" || !(req.headers["content-type"] || "").includes("application/json")) {
    return forward(req, res, undefined);
  }
  const chunks = [];
  let size = 0;
  req.on("data", (c) => {
    size += c.length;
    if (size > MAX_BODY) {
      res.writeHead(413, { "content-type": "application/json" });
      res.end(JSON.stringify({ success: false, error: "shim: request body too large" }));
      req.destroy();
      return;
    }
    chunks.push(c);
  });
  req.on("end", () => {
    if (res.writableEnded) return;
    const raw = Buffer.concat(chunks).toString("utf8");
    let payload = raw;
    try {
      const { body, removed } = stripCloudOnly(JSON.parse(raw));
      payload = JSON.stringify(body);
      if (removed.length) console.log(`${req.url}: removed ${removed.join(", ")}`);
    } catch {
      // Not JSON after all: let Firecrawl report the error.
    }
    forward(req, res, payload);
  });
});

server.listen(PORT, process.env.HOST || "0.0.0.0", () =>
  console.log(`firecrawl shim on :${server.address().port} -> ${UPSTREAM.origin}`));
