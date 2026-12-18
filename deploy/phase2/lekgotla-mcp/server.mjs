#!/usr/bin/env node
// Lekgotla as an MCP tool for OpenClaw: one tool, `lekgotla_design`, that runs a
// design + security audit through POST /project/design/stream and returns a short
// summary. Stdio transport, newline-delimited JSON-RPC, no dependencies (Node 18+).
//
// Environment:
//   LEKGOTLA_URL      e.g. http://lekgotla-api-1:8000 (Docker network, never public)
//   LEKGOTLA_TOKEN    service token from scripts/mint_service_token.py --subject openclaw
//   LEKGOTLA_TIMEOUT_MS  whole-run deadline, default 25 minutes
//   LEKGOTLA_SAVE_DIR    optional: folder for the full result as Markdown (the
//                        chat reply is a summary; diagrams need a Markdown viewer)
//   GITHUB_DESIGNS_TOKEN optional: fine-grained token for ONE repo, Contents: write
//   GITHUB_DESIGNS_REPO  owner/name of that repo (e.g. Kekekhaka/lekgotla-designs)
//   GITHUB_API_URL       default https://api.github.com (tests point it elsewhere)
//
// Logs go to stderr only; stdout carries protocol messages and nothing else.

import { createInterface } from "node:readline";
import { randomBytes } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";

const MAX_REQUIREMENTS_CHARS = 20000; // matches src/api/routes/project.py
const MIN_REQUIREMENTS_CHARS = 20;
const AUDIT_LINES = 40;
const ARCHITECTURE_CHARS = 6000;

const TOOL = {
  name: "lekgotla_design",
  description:
    "Design a software system from a written brief and audit it for security " +
    "(OWASP API Top 10, POPIA). Takes several minutes and costs a few US cents per run. " +
    "Send only invented or anonymised briefs: never client personal data.",
  inputSchema: {
    type: "object",
    properties: {
      requirements: {
        type: "string",
        minLength: MIN_REQUIREMENTS_CHARS,
        maxLength: MAX_REQUIREMENTS_CHARS,
        description: "The brief: what the system must do, who uses it, and any constraints.",
      },
    },
    required: ["requirements"],
    additionalProperties: false,
  },
};

// Only files this bridge saved: <date>-oc-<16 hex>.md, no paths.
const SAVED_NAME = /^\d{4}-\d{2}-\d{2}-oc-[0-9a-f]{16}\.md$/;
const REPO_NAME = /^[A-Za-z0-9-]{1,39}\/[A-Za-z0-9._-]{1,100}$/;

const PUBLISH_TOOL = {
  name: "lekgotla_publish",
  description:
    "Publish one saved Lekgotla design to the owner's private GitHub designs repo, " +
    "as designs/<file>. Only after the owner explicitly says yes to publishing that design. " +
    "Adds a new file only: it cannot change or delete anything.",
  inputSchema: {
    type: "object",
    properties: {
      file: {
        type: "string",
        pattern: SAVED_NAME.source,
        description: "The saved design's file name, as shown after the run (e.g. 2026-12-18-oc-1a2b3c4d5e6f7a8b.md).",
      },
    },
    required: ["file"],
    additionalProperties: false,
  },
};

const log = (...args) => console.error("[lekgotla-mcp]", ...args);

function send(message) {
  process.stdout.write(JSON.stringify(message) + "\n");
}

function reply(id, result) {
  send({ jsonrpc: "2.0", id, result });
}

function fail(id, code, message) {
  send({ jsonrpc: "2.0", id, error: { code, message } });
}

function toolText(text, isError = false) {
  return { content: [{ type: "text", text }], isError };
}

// Parse a text/event-stream body into [{event, data}] (data JSON-decoded).
export function parseSse(body) {
  const events = [];
  for (const block of body.split(/\r?\n\r?\n/)) {
    let event = "message";
    const data = [];
    for (const line of block.split(/\r?\n/)) {
      if (line.startsWith("event:")) event = line.slice(6).trim();
      else if (line.startsWith("data:")) data.push(line.slice(5).replace(/^ /, ""));
    }
    if (!data.length) continue;
    try {
      events.push({ event, data: JSON.parse(data.join("\n")) });
    } catch {
      // A malformed event is skipped, not fatal.
    }
  }
  return events;
}

export function summarise(final) {
  const audit = String(final.security_audit || "").split("\n");
  const shown = audit.slice(0, AUDIT_LINES).join("\n");
  const more = audit.length > AUDIT_LINES ? `\n… (${audit.length - AUDIT_LINES} more audit lines)` : "";
  const arch = String(final.final_architecture || "");
  const archShown = arch.length > ARCHITECTURE_CHARS ? arch.slice(0, ARCHITECTURE_CHARS) + "\n… (truncated)" : arch;
  return [
    `Approved: ${final.approved ? "yes" : "no"}`,
    `Checked against the brief: ${final.verified_against_brief ? "yes" : "no"}`,
    `Revisions: ${final.total_revisions ?? "?"} (best round: ${final.selected_round ?? "?"})`,
    final.stop_reason ? `Stopped because: ${final.stop_reason}` : null,
    "",
    "## Security audit",
    shown + more,
    "",
    "## Architecture",
    archShown,
  ]
    .filter((line) => line !== null)
    .join("\n");
}

// The whole result, untruncated: audit, architecture (with its Mermaid
// diagrams) and API spec. Returns a line for the summary, or "" when saving is
// off. A failed save never fails the run: the design was already paid for.
export function fullReport(final, sessionId, when = new Date()) {
  return [
    `# Lekgotla design ${sessionId}`,
    "",
    `- Date: ${when.toISOString()}`,
    `- Approved: ${final.approved ? "yes" : "no"}`,
    `- Checked against the brief: ${final.verified_against_brief ? "yes" : "no"}`,
    `- Revisions: ${final.total_revisions ?? "?"} (best round: ${final.selected_round ?? "?"})`,
    final.stop_reason ? `- Stopped because: ${final.stop_reason}` : null,
    "",
    "## Security audit",
    "",
    String(final.security_audit || "(none)"),
    "",
    "## Architecture",
    "",
    String(final.final_architecture || "(none)"),
    "",
    "## API spec",
    "",
    String(final.api_spec || "(none)"),
    "",
  ]
    .filter((line) => line !== null)
    .join("\n");
}

async function saveReport(final, sessionId) {
  const dir = process.env.LEKGOTLA_SAVE_DIR;
  if (!dir) return "";
  const when = new Date();
  const name = `${when.toISOString().slice(0, 10)}-${sessionId}.md`;
  try {
    await writeFile(join(dir, name), fullReport(final, sessionId, when), { mode: 0o640, flag: "wx" });
    return `\n\nFull design (untruncated, with diagrams) saved on the VM as designs/${name}`;
  } catch (err) {
    log("could not save the full design:", err?.code || err?.message);
    return `\n\n(The full design could not be saved: ${err?.code || "error"}.)`;
  }
}

export async function publishDesign(args) {
  const file = typeof args?.file === "string" ? args.file.trim() : "";
  if (!SAVED_NAME.test(file)) return toolText("file must be a saved design name like 2026-12-18-oc-1a2b3c4d5e6f7a8b.md", true);
  const dir = process.env.LEKGOTLA_SAVE_DIR;
  const token = process.env.GITHUB_DESIGNS_TOKEN || "";
  const repo = process.env.GITHUB_DESIGNS_REPO || "";
  if (!dir) return toolText("Saving designs is off (LEKGOTLA_SAVE_DIR is not set)", true);
  if (!token || token === "unset" || !REPO_NAME.test(repo)) {
    return toolText("GitHub publishing is not set up: run ./phase2.sh github on the server", true);
  }
  let content;
  try {
    content = await readFile(join(dir, file));
  } catch (err) {
    return toolText(`No saved design called ${file} (${err?.code || "read error"})`, true);
  }
  const api = (process.env.GITHUB_API_URL || "https://api.github.com").replace(/\/+$/, "");
  let response;
  try {
    // No "sha": GitHub only creates. An existing file is refused (422), never overwritten.
    response = await fetch(`${api}/repos/${repo}/contents/designs/${file}`, {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "Content-Type": "application/json",
        "User-Agent": "lekgotla-mcp",
      },
      body: JSON.stringify({ message: `Add design ${file}`, content: content.toString("base64") }),
      signal: AbortSignal.timeout(30000),
    });
  } catch (err) {
    return toolText(`GitHub could not be reached: ${err?.name === "TimeoutError" ? "timed out" : err?.message}`, true);
  }
  if (response.status === 201) {
    const body = await response.json().catch(() => ({}));
    return toolText(`Published: ${body?.content?.html_url || `${repo}/designs/${file}`}`);
  }
  if (response.status === 422) return toolText(`${file} is already in ${repo}: nothing changed`, true);
  if (response.status === 401) return toolText("GitHub refused the token (expired or revoked): run ./phase2.sh github", true);
  if (response.status === 403 || response.status === 404) {
    return toolText(`GitHub said ${response.status}: the token cannot write to ${repo} (check the repo exists and the token has Contents: write on it)`, true);
  }
  return toolText(`GitHub returned HTTP ${response.status}`, true);
}

async function runDesign(args) {
  const requirements = typeof args?.requirements === "string" ? args.requirements.trim() : "";
  if (requirements.length < MIN_REQUIREMENTS_CHARS || requirements.length > MAX_REQUIREMENTS_CHARS) {
    return toolText(
      `requirements must be ${MIN_REQUIREMENTS_CHARS}-${MAX_REQUIREMENTS_CHARS} characters`,
      true,
    );
  }
  const base = (process.env.LEKGOTLA_URL || "").replace(/\/+$/, "");
  const token = process.env.LEKGOTLA_TOKEN || "";
  if (!base || !token) return toolText("LEKGOTLA_URL or LEKGOTLA_TOKEN is not set on the gateway", true);

  const timeoutMs = Number(process.env.LEKGOTLA_TIMEOUT_MS) || 25 * 60 * 1000;
  const sessionId = "oc-" + randomBytes(8).toString("hex");
  let response;
  try {
    response = await fetch(`${base}/project/design/stream`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ requirements, session_id: sessionId }),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch (err) {
    return toolText(`Lekgotla could not be reached: ${err.name === "TimeoutError" ? "timed out" : err.message}`, true);
  }
  if (response.status === 401) return toolText("Lekgotla refused the token (expired or revoked): re-mint it", true);
  if (!response.ok) return toolText(`Lekgotla returned HTTP ${response.status}`, true);

  let body;
  try {
    body = await response.text();
  } catch (err) {
    return toolText(`The design stream broke off: ${err.name === "TimeoutError" ? "timed out" : err.message}`, true);
  }
  const events = parseSse(body);
  const error = events.find((e) => e.event === "error");
  const final = events.find((e) => e.event === "final");
  if (final) {
    const saved = await saveReport(final.data, sessionId);
    return toolText(summarise(final.data) + saved);
  }
  return toolText(`Lekgotla ended without a result: ${error?.data?.message || "no final event"}`, true);
}

async function handle(message) {
  const { id, method, params } = message;
  const isRequest = id !== undefined && id !== null;
  switch (method) {
    case "initialize":
      return reply(id, {
        protocolVersion: params?.protocolVersion || "2025-06-18",
        capabilities: { tools: {} },
        serverInfo: { name: "lekgotla", version: "1.0.0" },
        instructions:
          "Call lekgotla_design only after the owner confirms: each run takes minutes and costs money. " +
          "Never put client personal data in the brief. " +
          "Call lekgotla_publish only after the owner says yes to publishing that specific design.",
      });
    case "ping":
      return reply(id, {});
    case "tools/list":
      return reply(id, { tools: [TOOL, PUBLISH_TOOL] });
    case "tools/call":
      if (params?.name === TOOL.name) return reply(id, await runDesign(params.arguments));
      if (params?.name === PUBLISH_TOOL.name) return reply(id, await publishDesign(params.arguments));
      return fail(id, -32602, `unknown tool: ${params?.name}`);
    default:
      if (isRequest) return fail(id, -32601, `method not found: ${method}`);
  }
}

function main() {
  const pending = new Set();
  const rl = createInterface({ input: process.stdin });
  rl.on("line", (line) => {
    if (!line.trim()) return;
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      return fail(null, -32700, "parse error");
    }
    const work = handle(message)
      .catch((err) => {
        log("handler failed:", err?.message);
        if (message.id !== undefined) fail(message.id, -32603, "internal error");
      })
      .finally(() => pending.delete(work));
    pending.add(work);
  });
  // Finish calls already in flight (a design takes minutes) before exiting.
  rl.on("close", () => Promise.allSettled([...pending]).then(() => process.exit(0)));
}

if (import.meta.url === `file://${process.argv[1]}` || process.argv[1]?.endsWith("server.mjs")) main();
