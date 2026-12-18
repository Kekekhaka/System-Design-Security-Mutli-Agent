#!/usr/bin/env bash
# Phase 2 on the Oracle VM: Firecrawl + OpenClaw (Telegram) wired to Lekgotla.
# Run from /opt/lekgotla/deploy/phase2 as the ubuntu user, one step at a time:
#
#   ./phase2.sh init                  secrets file, folders, Lekgotla token
#   ./phase2.sh onboard               OpenClaw onboarding, hardened settings, skills
#   ./phase2.sh up                    pull and start Firecrawl + OpenClaw
#   ./phase2.sh check                 exposure, Firecrawl scrape, OpenClaw doctor/audit
#   ./phase2.sh pair <CODE>           approve your first Telegram DM (makes you owner)
#   ./phase2.sh lock <TELEGRAM_ID>    only your Telegram account may use the bot
#   ./phase2.sh cron                  weekly lead run, Monday 07:00 SAST
#   ./phase2.sh token                 re-mint the Lekgotla token (it lasts 30 days)
#   ./phase2.sh settings              re-apply openclaw/settings.json to the running gateway
#   ./phase2.sh telegram              replace the Telegram bot token (checked with Telegram first)
#   ./phase2.sh github                set up publishing designs to one private GitHub repo
#   ./phase2.sh designs               list saved full Lekgotla designs (/opt/dikhaka/designs)
#   ./phase2.sh cli <args...>         any openclaw CLI command
#
# Secrets live in /opt/dikhaka/.env (mode 600), never in this repo and never on
# screen: values are written by python from environment variables, not argv.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE=/opt/dikhaka
ENV_FILE="$STATE/.env"
LEKGOTLA_DIR=/opt/lekgotla
LEKGOTLA_NETWORK=lekgotla_default
# The weekly lead job may only research: no Lekgotla, no messaging tool (delivery
# is handled by --announce).
LEAD_TOOLS="skills_read,web_search,web_fetch,firecrawl_search,firecrawl_scrape"
FIRECRAWL_SERVICES=(firecrawl-redis firecrawl-rabbitmq firecrawl-postgres firecrawl-playwright firecrawl-searxng firecrawl-api firecrawl-shim)

say() { printf '\n== %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

dc() { docker compose --project-directory "$HERE" --env-file "$ENV_FILE" -f "$HERE/docker-compose.yml" "$@"; }
# Before the gateway exists: run the CLI inside a one-off gateway container.
oc_offline() { dc run -T --rm --no-deps --entrypoint node openclaw-gateway dist/index.js "$@"; }
# Once the gateway runs: the CLI container shares its network and PID namespaces.
oc() { dc run --rm openclaw-cli "$@"; }
# Same, without a TTY, for output that a script parses.
oc_plain() { dc run -T --rm openclaw-cli "$@"; }

env_get() { [ -f "$ENV_FILE" ] && grep -E "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2- || true; }

# env_set NAME: takes the value from $VALUE, so it never appears in argv or ps.
env_set() {
  NAME="$1" VALUE="${VALUE:?env_set needs VALUE}" ENV_FILE="$ENV_FILE" python3 - <<'PY'
import os
path, name, value = os.environ["ENV_FILE"], os.environ["NAME"], os.environ["VALUE"]
if "\n" in value:
    raise SystemExit(f"{name}: value must be a single line")
lines = []
if os.path.exists(path):
    with open(path) as fh:
        lines = [l for l in fh.read().splitlines() if not l.startswith(name + "=")]
lines.append(f"{name}={value}")
fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as fh:
    fh.write("\n".join(lines) + "\n")
PY
}

random_secret() { python3 -c "import secrets; print(secrets.token_urlsafe(48))"; }

ensure_secret() {
  if [ -z "$(env_get "$1")" ]; then VALUE="$(random_secret)" env_set "$1"; echo "  generated $1"; else echo "  kept $1"; fi
}

# Asks for the bot token (hidden), checks it with Telegram's getMe, then saves it.
# The token goes to python through the environment, never argv or the screen.
ask_telegram_token() {
  local tg
  read -rsp "  Paste the Telegram bot token from BotFather (hidden): " tg; echo
  tg="$(printf '%s' "$tg" | tr -d '[:space:]')"
  [[ "$tg" =~ ^[0-9]+:[A-Za-z0-9_-]{30,}$ ]] || die "that does not look like a bot token (123456789:AA...)"
  TG="$tg" python3 - <<'PY' || die "Telegram rejected that token: copy it again from BotFather (/mybots > your bot > API Token)"
import json, os, urllib.error, urllib.request
try:
    with urllib.request.urlopen(f"https://api.telegram.org/bot{os.environ['TG']}/getMe", timeout=15) as r:
        bot = json.load(r)["result"]
except urllib.error.HTTPError as exc:
    raise SystemExit(f"  Telegram said HTTP {exc.code}")
print(f"  Telegram accepted the token for @{bot['username']}")
PY
  VALUE="$tg" env_set TELEGRAM_BOT_TOKEN; unset tg
  echo "  saved TELEGRAM_BOT_TOKEN"
}

# SearXNG (Firecrawl's search backend): its secret and settings file. Safe to
# re-run; ./phase2.sh up calls it so existing installs pick it up.
prepare_searxng() {
  umask 077
  touch "$ENV_FILE"; chmod 600 "$ENV_FILE"
  ensure_secret SEARXNG_SECRET
  sudo install -D -m 644 "$HERE/searxng/settings.yml" "$STATE/searxng/config/settings.yml"
  echo "  searxng settings in $STATE/searxng/config"
}

# Asks for the designs repo and a fine-grained token (hidden), checks with GitHub
# that the repo exists, is private and is writable, then saves both.
ask_github_token() {
  local repo tok
  read -rp "  GitHub repo for designs [Kekekhaka/lekgotla-designs]: " repo
  repo="${repo:-Kekekhaka/lekgotla-designs}"
  [[ "$repo" =~ ^[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}$ ]] || die "the repo must look like owner/name"
  read -rsp "  Paste the fine-grained GitHub token (hidden): " tok; echo
  tok="$(printf '%s' "$tok" | tr -d '[:space:]')"
  [[ "$tok" =~ ^github_pat_[A-Za-z0-9_]{20,}$ ]] || die "expected a fine-grained token (github_pat_...), not a classic one"
  GH="$tok" REPO="$repo" python3 - <<'PY' || die "GitHub check failed: nothing was saved"
import json, os, urllib.error, urllib.request
req = urllib.request.Request(
    f"https://api.github.com/repos/{os.environ['REPO']}",
    headers={"Authorization": "Bearer " + os.environ["GH"], "Accept": "application/vnd.github+json",
             "User-Agent": "phase2-setup"})
try:
    with urllib.request.urlopen(req, timeout=15) as r:
        info = json.load(r)
except urllib.error.HTTPError as exc:
    raise SystemExit(f"  GitHub said HTTP {exc.code}: does the repo exist, and was the token made for it?")
if not info.get("private"):
    raise SystemExit("  that repo is public: designs must go to a private repo")
if not (info.get("permissions") or {}).get("push"):
    raise SystemExit("  this account cannot write to that repo")
print(f"  GitHub accepted the token for {info['full_name']} (private)")
PY
  VALUE="$repo" env_set GITHUB_DESIGNS_REPO
  VALUE="$tok" env_set GITHUB_DESIGNS_TOKEN; unset tok
  echo "  saved GITHUB_DESIGNS_REPO and GITHUB_DESIGNS_TOKEN"
}

mint_lekgotla_token() {
  say "Minting a 30-day Lekgotla service token for OpenClaw"
  local token
  token="$(docker compose --project-directory "$LEKGOTLA_DIR" exec -T api \
    python scripts/mint_service_token.py --subject openclaw --days 30)"
  [ -n "$token" ] || die "token minting printed nothing"
  VALUE="$token" env_set LEKGOTLA_TOKEN
  echo "  saved LEKGOTLA_TOKEN (note the token_id above to revoke it later)"
}

cmd_init() {
  say "Checking Lekgotla"
  [ -f "$LEKGOTLA_DIR/.env" ] || die "$LEKGOTLA_DIR/.env not found: finish Phase 1 first"
  docker network inspect "$LEKGOTLA_NETWORK" >/dev/null 2>&1 || die "network $LEKGOTLA_NETWORK missing: is Lekgotla running?"
  docker compose --project-directory "$LEKGOTLA_DIR" ps --status running --services | grep -qx api \
    || die "Lekgotla api is not running (cd $LEKGOTLA_DIR && docker compose up -d)"

  say "Folders"
  sudo mkdir -p "$STATE/openclaw/config" "$STATE/openclaw/workspace/skills" "$STATE/openclaw/secrets"
  sudo chown "$(id -u):$(id -g)" "$STATE"
  sudo chmod 700 "$STATE"
  # OpenClaw runs as node (UID 1000) inside the container.
  sudo chown -R 1000:1000 "$STATE/openclaw"
  sudo chmod 700 "$STATE/openclaw/config" "$STATE/openclaw/secrets"

  say "Secrets in $ENV_FILE"
  umask 077
  touch "$ENV_FILE"; chmod 600 "$ENV_FILE"
  ensure_secret OPENCLAW_GATEWAY_TOKEN
  ensure_secret FC_POSTGRES_PASSWORD
  ensure_secret FIRECRAWL_API_KEY
  prepare_searxng
  # Same OpenRouter key as Lekgotla (owner's choice): copied, never printed.
  VALUE="$(grep -E '^OPENROUTER_API_KEY=' "$LEKGOTLA_DIR/.env" | tail -1 | cut -d= -f2-)"
  [[ "$VALUE" == sk-or-v1-* ]] || die "no OpenRouter key in $LEKGOTLA_DIR/.env"
  VALUE="$VALUE" env_set OPENROUTER_API_KEY; unset VALUE
  echo "  copied OPENROUTER_API_KEY from Lekgotla"
  if [ -z "$(env_get TELEGRAM_BOT_TOKEN)" ]; then ask_telegram_token; else echo "  kept TELEGRAM_BOT_TOKEN"; fi
  [ -n "$(env_get LEKGOTLA_TOKEN)" ] || mint_lekgotla_token

  say "Done. Next: ./phase2.sh onboard"
}

cmd_onboard() {
  [ -f "$ENV_FILE" ] || die "run ./phase2.sh init first"
  say "Pulling images (first time: a few minutes)"
  dc pull openclaw-gateway "${FIRECRAWL_SERVICES[@]}"

  say "OpenClaw onboarding (OpenRouter key and gateway token come from env refs)"
  oc_offline onboard --non-interactive --accept-risk --skip-health \
    --mode local \
    --auth-choice openrouter-api-key \
    --secret-input-mode ref \
    --gateway-auth token \
    --gateway-token-ref-env OPENCLAW_GATEWAY_TOKEN \
    --skip-channels \
    --no-install-daemon

  say "Firecrawl plugin"
  oc_offline plugins install @openclaw/firecrawl-plugin

  say "Hardened settings (tools, model, Telegram policy, Lekgotla MCP)"
  oc_offline config set --batch-json "$(cat "$HERE/openclaw/settings.json")"

  say "Telegram channel (token stays in env, not in openclaw.json)"
  oc_offline channels add --channel telegram --use-env

  say "Skills"
  sudo cp -r "$HERE/openclaw/skills/." "$STATE/openclaw/workspace/skills/"
  sudo chown -R 1000:1000 "$STATE/openclaw/workspace/skills"
  ls "$STATE/openclaw/workspace/skills"

  say "Done. Next: ./phase2.sh up"
}

cmd_up() {
  say "SearXNG settings"
  prepare_searxng
  # Full Lekgotla designs land here (OpenClaw runs as UID 1000 = ubuntu).
  sudo install -d -o 1000 -g 1000 -m 750 "$STATE/designs"
  say "Starting Firecrawl and OpenClaw"
  dc up -d "${FIRECRAWL_SERVICES[@]}" openclaw-gateway
  say "Waiting for health (up to 3 minutes)"
  for _ in $(seq 1 36); do
    if curl -fsS -m 3 http://127.0.0.1:18789/healthz >/dev/null 2>&1; then break; fi
    sleep 5
  done
  dc ps
  say "Next: ./phase2.sh check"
}

cmd_check() {
  local failed=0
  say "1. Nothing new is public (only SSH on 22)"
  python3 "$LEKGOTLA_DIR/scripts/smoke_test.py" 2>&1 | grep -E "public|passed" || failed=1

  say "2. Firecrawl scrapes a page"
  FIRECRAWL_API_KEY="$(env_get FIRECRAWL_API_KEY)" python3 - <<'PY' || failed=1
import json, os, urllib.request
req = urllib.request.Request(
    "http://127.0.0.1:3002/v2/scrape",
    data=json.dumps({"url": "https://example.com", "formats": ["markdown"]}).encode(),
    headers={"Content-Type": "application/json",
             "Authorization": "Bearer " + os.environ["FIRECRAWL_API_KEY"]},
)
try:
    with urllib.request.urlopen(req, timeout=90) as resp:
        body = json.load(resp)
except Exception as exc:
    raise SystemExit(f"FAIL  firecrawl scrape: {exc}")
md = (body.get("data") or {}).get("markdown") or ""
ok = bool(body.get("success")) and len(md.strip()) >= 100
print(("PASS" if ok else "FAIL") + f"  firecrawl scrape: success={body.get('success')} markdown_chars={len(md)}")
raise SystemExit(0 if ok else 1)
PY

  say "2b. Search, and an OpenClaw-style scrape, through the shim"
  FIRECRAWL_API_KEY="$(env_get FIRECRAWL_API_KEY)" python3 - <<'PY' || failed=1
import json, os, urllib.error, urllib.request

def post(path, payload):
    req = urllib.request.Request(
        "http://127.0.0.1:3003" + path, data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json",
                 "Authorization": "Bearer " + os.environ["FIRECRAWL_API_KEY"]})
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            return json.load(resp)
    except urllib.error.HTTPError as exc:
        return {"success": False, "error": f"HTTP {exc.code}: {exc.read()[:300].decode(errors='replace')}"}
    except Exception as exc:
        return {"success": False, "error": str(exc)}

ok = True
found = post("/v2/search", {"query": "Power BI developer Johannesburg", "limit": 5})
web = (found.get("data") or {}).get("web") or []
good = bool(found.get("success")) and len(web) > 0
ok = ok and good
print(("PASS" if good else "FAIL") + f"  search: results={len(web)} {found.get('error') or ''}")

# The body OpenClaw's plugin sends, cloud-only fields included.
page = post("/v2/scrape", {"url": "https://example.com", "formats": ["markdown"], "onlyMainContent": True,
                           "timeout": 60000, "maxAge": 172800000, "proxy": "auto", "storeInCache": True})
md = (page.get("data") or {}).get("markdown") or ""
good = bool(page.get("success")) and len(md.strip()) >= 100
ok = ok and good
print(("PASS" if good else "FAIL") + f"  scrape via shim: markdown_chars={len(md)} {page.get('error') or ''}")
raise SystemExit(0 if ok else 1)
PY

  say "3. OpenClaw gateway health"
  curl -fsS -m 5 http://127.0.0.1:18789/healthz && echo || failed=1

  say "4. OpenClaw doctor (read-only lint, no repairs)"
  # Exit 1 means findings, not a broken install. Expected and accepted: "Gateway
  # bound to lan": it must listen on 0.0.0.0 inside the container, while the
  # host publishes it on 127.0.0.1 only and it needs the gateway token.
  oc doctor --lint || echo "WARN  doctor --lint has findings: read them above (bind lan is expected)"
  say "5. OpenClaw security audit"
  oc security audit || failed=1
  say "6. Lekgotla MCP tool (saved config; test it live from Telegram)"
  oc mcp status --verbose || failed=1
  say "7. Telegram channel"
  oc channels status --probe || failed=1

  [ "$failed" = 0 ] && say "All checks ran without errors. Read the audit output above." \
    || say "Some checks failed: send the output above."
}

cmd_pair() {
  [ -n "${1:-}" ] || die "usage: ./phase2.sh pair <CODE>  (send your bot any message first; ./phase2.sh cli pairing list telegram shows the code)"
  oc pairing approve telegram "$1" --owner
}

cmd_lock() {
  [[ "${1:-}" =~ ^[0-9]{5,15}$ ]] || die "usage: ./phase2.sh lock <your numeric Telegram user ID>"
  VALUE="$1" env_set TELEGRAM_OWNER_ID
  oc config set --batch-json "[{\"path\":\"channels.telegram.allowFrom\",\"value\":[\"$1\"]},{\"path\":\"channels.telegram.dmPolicy\",\"value\":\"allowlist\"}]"
  say "Only Telegram user $1 can use the bot now."
}

cmd_cron() {
  local owner; owner="$(env_get TELEGRAM_OWNER_ID)"
  [ -n "$owner" ] || die "run ./phase2.sh lock <TELEGRAM_ID> first"
  # Replace, never duplicate: drop any earlier "Weekly leads" job first.
  local id
  for id in $(oc_plain cron list --all 2>/dev/null | tr -d '\r' \
      | grep -E '^[0-9a-f]{8}-[0-9a-f-]{27} .*Weekly leads' | awk '{print $1}'); do
    echo "  replacing old Weekly leads job $id"
    oc_plain cron remove "$id" >/dev/null
  done
  oc cron create "0 7 * * 1" \
    "Use the lead-finder skill and report this week's leads." \
    --name "Weekly leads" \
    --tz Africa/Johannesburg \
    --session isolated \
    --timeout-seconds 900 \
    --tools "$LEAD_TOOLS" \
    --announce --channel telegram --to "$owner"
  oc cron list
}

cmd_token() {
  mint_lekgotla_token
  dc up -d openclaw-gateway
  say "Gateway restarted with the new token. Revoke the old one by adding its token_id to REVOKED_TOKEN_IDS in $LEKGOTLA_DIR/.env if needed."
}

case "${1:-}" in
  init) cmd_init ;;
  onboard) cmd_onboard ;;
  up) cmd_up ;;
  check) cmd_check ;;
  pair) shift; cmd_pair "$@" ;;
  lock) shift; cmd_lock "$@" ;;
  cron) cmd_cron ;;
  token) cmd_token ;;
  settings) oc config set --batch-json "$(cat "$HERE/openclaw/settings.json")"; say "Settings applied." ;;
  telegram) ask_telegram_token; dc up -d openclaw-gateway; say "Gateway restarted with the new bot token." ;;
  github) ask_github_token; dc up -d openclaw-gateway; say "Gateway restarted: the bot can publish a design after you approve it." ;;
  designs) ls -lt "$STATE/designs" 2>/dev/null | head -20 ;;
  cli) shift; oc "$@" ;;
  logs) shift; dc logs --tail 100 "${@:-openclaw-gateway}" ;;
  *) sed -n '2,19p' "$0"; exit 1 ;;
esac
