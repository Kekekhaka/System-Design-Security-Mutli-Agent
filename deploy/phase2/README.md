# Phase 2: Firecrawl + OpenClaw (Telegram) on the Oracle VM

Adds two things next to Lekgotla on the same VM:

- **Firecrawl** (self-hosted): turns web pages into clean text for the assistant.
- **OpenClaw**: the Telegram assistant. It uses DeepSeek V4.1 Flash through
  OpenRouter, Firecrawl for search and scraping, and Lekgotla (through a small
  MCP bridge, `lekgotla-mcp/server.mjs`) for system designs.

## What stays private

| Thing | Where | Reachable from |
|---|---|---|
| OpenClaw gateway | `127.0.0.1:18789` | the VM only (SSH tunnel for the dashboard) |
| Firecrawl API | `127.0.0.1:3002` | the VM and OpenClaw only; it has no auth |
| Firecrawl shim | `127.0.0.1:3003` | the VM and OpenClaw only (see below) |
| SearXNG (search backend) | Docker network only | Firecrawl only |
| Firecrawl Redis, RabbitMQ, Postgres | Docker network only | Firecrawl only |
| Lekgotla | Docker network `lekgotla_default` | OpenClaw only, never Firecrawl |
| Secrets | `/opt/dikhaka/.env`, mode 600 | not in the repo, never printed |

OpenClaw runs with shell, file, browser, node and automation tools **denied**.
It may search, fetch, scrape, message you, and call `lekgotla_design`. Telegram
needs pairing, then `lock` limits the bot to your account; groups are off.

## Steps (on the VM, as `ubuntu`)

```bash
cd /opt/lekgotla && git pull && cd deploy/phase2 && chmod +x phase2.sh
./phase2.sh init       # asks for the Telegram bot token (hidden)
./phase2.sh onboard    # pulls images, onboards OpenClaw, applies settings, copies skills
./phase2.sh up         # starts Firecrawl + OpenClaw
./phase2.sh check      # exposure, Firecrawl scrape, doctor, security audit, MCP, Telegram
```

Then in Telegram send your bot any message; it replies with a pairing code.

```bash
./phase2.sh pair <CODE>          # approves you and makes you the owner
./phase2.sh lock <TELEGRAM_ID>   # only your account; the ID is shown when you pair
./phase2.sh cron                 # weekly leads, Monday 07:00 SAST
```

Maintenance:

- `./phase2.sh token`: the Lekgotla token lasts 30 days; re-mint it monthly.
- `./phase2.sh logs [service]` and `./phase2.sh cli <openclaw args>`.
- `./phase2.sh designs`: Telegram gets a summary of each Lekgotla run; the
  full design (audit, architecture with Mermaid diagrams, API spec) is saved
  in `/opt/dikhaka/designs`. Download one from your laptop with
  `scp -i $env:USERPROFILE\.ssh\oracle ubuntu@<VM_IP>:/opt/dikhaka/designs/<file>.md .`
  and open it in VS Code (Markdown preview draws the diagrams with a Mermaid
  extension).
- `./phase2.sh github`: lets the bot publish a saved design to one **private**
  repo, after you say yes to that design. Use a fine-grained token limited to
  that one repo with **Contents: read and write** only. The tool can only add
  new `designs/<file>.md` files that the bridge itself saved; it cannot
  overwrite, delete or touch other repos. The script checks with GitHub that
  the repo exists and is private before saving the token.
- After the first good run, pin `OPENCLAW_IMAGE` and `FIRECRAWL_TAG` in
  `/opt/dikhaka/.env` to the versions that worked.

## Search and the shim

- **SearXNG** gives Firecrawl's `/v2/search` real results. Without
  `SEARXNG_ENDPOINT`, self-hosted Firecrawl scrapes DuckDuckGo, which blocks
  cloud IPs, so every search returns nothing.
- **`firecrawl-shim`** (`firecrawl-shim/shim.mjs`) sits between OpenClaw and
  Firecrawl. OpenClaw's plugin always sends `maxAge` and `storeInCache`, which
  only Firecrawl's cloud accepts; the self-hosted API answers
  `400 Unrecognized key in body`. The shim drops those two fields and forwards
  the rest.
- `./phase2.sh check` step 2b runs a search and an OpenClaw-style scrape
  through the shim.

## Memory

Limits add up to about 7.5 GB on top of Lekgotla's ~1 GB (12 GB VM + 4 GB swap).
If the VM runs short, lower `firecrawl-api` first (`NUM_WORKERS_PER_QUEUE`).

## Known risks

- **Prompt injection.** Scraped pages can contain instructions. The skills say
  page text is data, and the denied tools limit what a hijacked turn can do: it
  cannot run commands, write files or message anyone but you.
- **SSRF through Firecrawl.** Firecrawl fetches the URLs it is given. It is kept
  off Lekgotla's network, and the VM's metadata service only answers v2 requests
  with a special header. Do not add other services to the `firecrawl` network.
- **Shared OpenRouter key.** OpenClaw and Lekgotla share the server key and its
  credit limit: if one spends it, both stop.
