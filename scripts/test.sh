#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(CDPATH="" cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="$ROOT_DIR/docker-compose.yaml"
LEGACY_COMPOSE_FILE="$ROOT_DIR/compose.yaml"
PUBLIC_URI="https://penpot.home.handy-david.dev"
MCP_ENDPOINT="${PUBLIC_URI}/mcp/stream"
EXPECTED_AUTH_URI="${PUBLIC_URI}/api/mcp/oauth"
EXPECTED_BACKEND_URI="http://penpot-backend:6060/"

STATIC_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --static-only)
      STATIC_ONLY=true
      ;;
    --help|-h)
      echo "Usage: $0 [--static-only]"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown option '$arg'" >&2
      exit 1
      ;;
  esac
done

FAILURES=0

pass() {
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

check_static() {
  echo "== Static Compose checks =="

  if [[ -f "$COMPOSE_FILE" ]]; then
    pass "docker-compose.yaml exists"
  else
    fail "docker-compose.yaml is missing"
  fi

  if [[ ! -e "$LEGACY_COMPOSE_FILE" ]]; then
    pass "legacy compose.yaml is absent"
  else
    fail "legacy compose.yaml still exists (must be renamed to docker-compose.yaml)"
  fi

  if [[ ! -f "$COMPOSE_FILE" ]]; then
    return
  fi

  local config_json
  if ! config_json="$(
    env -u PENPOT_PUBLIC_URI -u PENPOT_FLAGS -u PENPOT_MCP_AUTH_URI -u PENPOT_VERSION \
      PENPOT_SECRET_KEY="${PENPOT_SECRET_KEY:-dummy-secret-for-config-check}" \
      PENPOT_DATABASE_PASSWORD="${PENPOT_DATABASE_PASSWORD:-dummy-db-pass-for-config-check}" \
      docker compose -f "$COMPOSE_FILE" config --format json 2>&1
  )"; then
    fail "docker compose -f docker-compose.yaml config failed: $config_json"
    return
  fi
  pass "docker compose config parses cleanly"

  local py_output
  if py_output="$(
    CONFIG_JSON="$config_json" \
    EXPECTED_PUBLIC_URI="$PUBLIC_URI" \
    EXPECTED_AUTH_URI="$EXPECTED_AUTH_URI" \
    EXPECTED_BACKEND_URI="$EXPECTED_BACKEND_URI" \
    python3 - <<'PY'
import json
import os
import sys

cfg = json.loads(os.environ["CONFIG_JSON"])
expected_public = os.environ["EXPECTED_PUBLIC_URI"]
expected_auth = os.environ["EXPECTED_AUTH_URI"]
expected_backend = os.environ["EXPECTED_BACKEND_URI"]

errors = []
services = cfg.get("services") or {}
expected_services = {
    "penpot-frontend",
    "penpot-backend",
    "penpot-admin-console",
    "penpot-mcp",
    "penpot-exporter",
    "penpot-postgres",
    "penpot-valkey",
}
actual_services = set(services.keys())
if "penpot-mailpit" in actual_services:
    errors.append("penpot-mailpit service must be removed")
if actual_services != expected_services:
    errors.append(
        f"service set mismatch: expected {sorted(expected_services)}, got {sorted(actual_services)}"
    )

for svc_name, svc in services.items():
    ports = svc.get("ports") or []
    if ports:
        errors.append(f"{svc_name} publishes host ports: {ports}")
    env = svc.get("environment") or {}
    smtp_keys = [k for k in env.keys() if k.startswith("PENPOT_SMTP_")]
    if smtp_keys:
        errors.append(f"{svc_name} defines SMTP vars: {sorted(smtp_keys)}")

networks = cfg.get("networks") or {}
if "penpot" not in networks:
    errors.append("top-level internal network 'penpot' is missing")
proxy_net = networks.get("proxy-network")
if not proxy_net or not proxy_net.get("external"):
    errors.append("top-level external network 'proxy-network' (external: true) is missing")

for svc_name, svc in services.items():
    svc_nets = set((svc.get("networks") or {}).keys())
    if svc_name == "penpot-frontend":
        if svc_nets != {"penpot", "proxy-network"}:
            errors.append(
                f"penpot-frontend networks must be ['penpot', 'proxy-network'], got {sorted(svc_nets)}"
            )
    else:
        if svc_nets != {"penpot"}:
            errors.append(
                f"{svc_name} networks must be ['penpot'] only, got {sorted(svc_nets)}"
            )

frontend = services.get("penpot-frontend") or {}
labels = frontend.get("labels") or {}
expected_labels = {
    "traefik.enable": "true",
    "traefik.docker.network": "proxy-network",
    "traefik.http.routers.penpot.rule": "Host(`penpot.home.handy-david.dev`)",
    "traefik.http.routers.penpot.entrypoints": "websecure",
    "traefik.http.routers.penpot.tls": "true",
    "traefik.http.services.penpot.loadbalancer.server.port": "8080",
}
for key, val in expected_labels.items():
    actual = str(labels.get(key, ""))
    if actual != val:
        errors.append(f"penpot-frontend label {key} expected {val!r}, got {actual!r}")

volumes = cfg.get("volumes") or {}
for vol in ("penpot_postgres", "penpot_assets"):
    if vol not in volumes:
        errors.append(f"top-level volume '{vol}' is missing")

required_flags = {
    "disable-registration",
    "disable-email-verification",
    "disable-smtp",
    "enable-login-with-password",
    "enable-prepl-server",
    "enable-mcp",
    "enable-access-tokens",
    "enable-admin-console",
}
forbidden_flags = {"enable-smtp", "disable-secure-session-cookies"}

for svc_name in ("penpot-frontend", "penpot-backend", "penpot-admin-console", "penpot-exporter"):
    env = (services.get(svc_name) or {}).get("environment") or {}
    pub_uri = env.get("PENPOT_PUBLIC_URI", "")
    if pub_uri != expected_public:
        errors.append(f"{svc_name} PENPOT_PUBLIC_URI expected {expected_public!r}, got {pub_uri!r}")
    flags = set(str(env.get("PENPOT_FLAGS", "")).split())
    missing = sorted(required_flags - flags)
    if missing:
        errors.append(f"{svc_name} PENPOT_FLAGS missing: {missing}")
    present_forbidden = sorted(forbidden_flags & flags)
    if present_forbidden:
        errors.append(f"{svc_name} PENPOT_FLAGS contains forbidden flags: {present_forbidden}")

mcp = services.get("penpot-mcp") or {}
mcp_env = mcp.get("environment") or {}
if mcp_env.get("PENPOT_MCP_AUTH_URI") != expected_auth:
    errors.append(
        f"penpot-mcp PENPOT_MCP_AUTH_URI expected {expected_auth!r}, got {mcp_env.get('PENPOT_MCP_AUTH_URI')!r}"
    )
if mcp_env.get("PENPOT_MCP_BACKEND_URI") != expected_backend:
    errors.append(
        f"penpot-mcp PENPOT_MCP_BACKEND_URI expected {expected_backend!r}, got {mcp_env.get('PENPOT_MCP_BACKEND_URI')!r}"
    )
mcp_deps = mcp.get("depends_on") or {}
if "penpot-backend" not in mcp_deps:
    errors.append("penpot-mcp must declare depends_on: penpot-backend")

if errors:
    for err in errors:
        print(err)
    sys.exit(1)
PY
  )"; then
    pass "services, networks, labels, volumes, flags, and MCP env vars match contract"
  else
    while IFS= read -r line; do
      [[ -n "$line" ]] && fail "$line"
    done <<< "$py_output"
  fi
}

check_runtime() {
  echo "== Runtime stack checks =="

  local ps_output
  if ! ps_output="$(docker compose -f "$COMPOSE_FILE" ps --format json 2>&1)"; then
    fail "docker compose ps failed: $ps_output"
    return
  fi

  local rt_output
  if rt_output="$(
    PS_OUTPUT="$ps_output" python3 - <<'PY'
import json
import os
import sys

raw = os.environ["PS_OUTPUT"].strip()
rows = []
if raw:
    if raw.startswith("["):
        rows = json.loads(raw)
    else:
        for line in raw.splitlines():
            line = line.strip()
            if line:
                rows.append(json.loads(line))

errors = []
expected = {
    "penpot-frontend",
    "penpot-backend",
    "penpot-admin-console",
    "penpot-mcp",
    "penpot-exporter",
    "penpot-postgres",
    "penpot-valkey",
}
by_service = {}
for row in rows:
    svc = row.get("Service") or ""
    name = row.get("Name") or ""
    if "mailpit" in svc.lower() or "mailpit" in name.lower():
        errors.append(f"unexpected mailpit container present: {name} ({svc})")
    by_service[svc] = row

for svc in sorted(expected):
    row = by_service.get(svc)
    if not row:
        errors.append(f"service {svc} is not running")
        continue
    state = (row.get("State") or "").lower()
    if state != "running":
        errors.append(f"service {svc} state is {state!r}, expected 'running'")
    if svc in ("penpot-postgres", "penpot-valkey"):
        health = (row.get("Health") or "").lower()
        if health != "healthy":
            errors.append(f"service {svc} health is {health!r}, expected 'healthy'")

if errors:
    for err in errors:
        print(err)
    sys.exit(1)
PY
  )"; then
    pass "all 7 services running (postgres/valkey healthy), zero mailpit containers"
  else
    while IFS= read -r line; do
      [[ -n "$line" ]] && fail "$line"
    done <<< "$rt_output"
  fi
}

check_closed_ports() {
  echo "== Closed localhost port checks =="
  local port
  for port in 9001 8025; do
    if python3 - "$port" <<'PY'
import socket
import sys

port = int(sys.argv[1])
try:
    with socket.create_connection(("127.0.0.1", port), timeout=1.0):
        sys.exit(1)
except OSError:
    sys.exit(0)
PY
    then
      pass "127.0.0.1:${port} refuses connections"
    else
      fail "127.0.0.1:${port} is still accepting connections"
    fi
  done
}

fetch_with_backoff() {
  local url="$1"
  local attempt=1
  local max_attempts=8
  local waits=(1 2 4 8 16 32 60 60)
  local body_file="$2"
  local meta_out=""

  while (( attempt <= max_attempts )); do
    if meta_out="$(
      curl -sS -L --max-time 10 -o "$body_file" -w '%{http_code} %{time_total}' "$url" 2>/dev/null
    )"; then
      local code="${meta_out%% *}"
      if [[ "$code" == "200" ]]; then
        printf '%s' "$meta_out"
        return 0
      fi
    fi

    if (( attempt == max_attempts )); then
      echo "ERROR: Network error reaching ${url} after ${max_attempts} attempts (last response: ${meta_out:-connection failed})." >&2
      return 1
    fi

    local wait_s="${waits[$((attempt - 1))]}"
    echo "Waiting ${wait_s}s before retry $((attempt + 1))/${max_attempts} for ${url}..." >&2
    sleep "$wait_s"
    attempt=$((attempt + 1))
  done
}

check_https_and_mcp() {
  echo "== HTTPS & MCP endpoint checks =="
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  local meta
  if meta="$(fetch_with_backoff "${PUBLIC_URI}/" "$tmp_dir/index.html")"; then
    local code="${meta%% *}"
    local elapsed="${meta#* }"
    pass "${PUBLIC_URI}/ returned HTTP ${code} in ${elapsed}s with valid TLS"
    if python3 - "$elapsed" <<'PY'
import sys
sys.exit(0 if float(sys.argv[1]) < 3.0 else 1)
PY
    then
      pass "${PUBLIC_URI}/ responded in under 3 seconds (${elapsed}s)"
    else
      fail "${PUBLIC_URI}/ exceeded 3 second target (${elapsed}s)"
    fi
  else
    fail "${PUBLIC_URI}/ is unreachable over trusted HTTPS"
    return
  fi

  local cfg_code
  cfg_code="$(curl -sS --max-time 10 -o "$tmp_dir/config.js" -w '%{http_code}' "${PUBLIC_URI}/js/config.js" 2>/dev/null || echo "000")"
  if [[ "$cfg_code" == "200" ]]; then
    if grep -q "disable-registration" "$tmp_dir/config.js"; then
      pass "frontend config exposes disable-registration"
    else
      fail "frontend /js/config.js does not include disable-registration"
    fi
    if grep -q "https://penpot.home.handy-david.dev" "$tmp_dir/config.js"; then
      pass "frontend config uses https://penpot.home.handy-david.dev"
    else
      fail "frontend /js/config.js does not reference https://penpot.home.handy-david.dev"
    fi
  else
    fail "failed to fetch ${PUBLIC_URI}/js/config.js (HTTP ${cfg_code})"
  fi

  local init_payload='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"penpot-test","version":"1.0.0"}}}'
  local unauth_code
  unauth_code="$(
    curl -sS --max-time 10 -D "$tmp_dir/mcp_unauth_headers.txt" -o "$tmp_dir/mcp_unauth.txt" -w '%{http_code}' \
      -X POST "$MCP_ENDPOINT" \
      -H 'Content-Type: application/json' \
      -H 'Accept: application/json, text/event-stream' \
      -d "$init_payload" 2>/dev/null || echo "000"
  )"
  if [[ "$unauth_code" == "401" || "$unauth_code" == "403" ]]; then
    if grep -qiE '"tools"|"serverInfo"' "$tmp_dir/mcp_unauth.txt"; then
      fail "unauthenticated MCP response leaked tools/serverInfo"
    else
      pass "unauthenticated POST /mcp/stream rejected with HTTP ${unauth_code}"
    fi
  elif [[ "$unauth_code" == "200" ]]; then
    if grep -qiE 'unauthorized|auth|token|invalid' "$tmp_dir/mcp_unauth.txt" && ! grep -qiE '"tools"|"serverInfo"' "$tmp_dir/mcp_unauth.txt"; then
      pass "unauthenticated POST /mcp/stream rejected with auth error body"
    else
      local unauth_session_id
      unauth_session_id="$(awk 'BEGIN{IGNORECASE=1} /^mcp-session-id:/ {gsub(/\r/,"",$2); print $2; exit}' "$tmp_dir/mcp_unauth_headers.txt")"
      local exec_payload='{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"execute_code","arguments":{"code":"return 1;"}}}'
      local exec_code
      exec_code="$(
        curl -sS --max-time 10 -o "$tmp_dir/mcp_unauth_exec.txt" -w '%{http_code}' \
          -X POST "$MCP_ENDPOINT" \
          -H 'Content-Type: application/json' \
          -H 'Accept: application/json, text/event-stream' \
          ${unauth_session_id:+-H "Mcp-Session-Id: ${unauth_session_id}"} \
          -d "$exec_payload" 2>/dev/null || echo "000"
      )"
      if [[ "$exec_code" == "401" || "$exec_code" == "403" ]] || grep -qiE 'No userToken found|requires authentication|unauthorized' "$tmp_dir/mcp_unauth_exec.txt"; then
        pass "unauthenticated MCP execute_code rejected cleanly (HTTP ${exec_code}, requires userToken)"
      else
        fail "unauthenticated MCP execute_code was not rejected (HTTP ${exec_code})"
      fi
    fi
  else
    fail "unauthenticated POST /mcp/stream expected 401/403 or auth-enforcing session, got HTTP ${unauth_code}"
  fi

  local mcp_token="${PENPOT_MCP_USER_TOKEN:-}"
  if [[ -z "$mcp_token" ]] && command -v gcloud >/dev/null 2>&1; then
    local gcp_project="${GCP_PROJECT:-playground-490100}"
    local secret_name="${PENPOT_MCP_SECRET_NAME:-penpot-mcp-user-token}"
    local s_attempt=1
    local s_max=8
    local s_waits=(1 2 4 8 16 32 60 60)
    while (( s_attempt <= s_max )); do
      if mcp_token="$(gcloud secrets versions access latest --secret="$secret_name" --project="$gcp_project" 2>/dev/null)"; then
        break
      fi
      if (( s_attempt == s_max )); then
        fail "network error fetching '${secret_name}' from GCP Secret Manager (${gcp_project}) after ${s_max} attempts"
        return
      fi
      sleep "${s_waits[$((s_attempt - 1))]}"
      s_attempt=$((s_attempt + 1))
    done
  fi

  if [[ -n "$mcp_token" ]]; then
    echo "== Authenticated MCP smoke check =="
    local auth_url="${MCP_ENDPOINT}?userToken=${mcp_token}"
    local auth_code
    auth_code="$(
      curl -sS --max-time 15 -D "$tmp_dir/mcp_headers.txt" -o "$tmp_dir/mcp_init.txt" -w '%{http_code}' \
        -X POST "$auth_url" \
        -H 'Content-Type: application/json' \
        -H 'Accept: application/json, text/event-stream' \
        -d "$init_payload" 2>/dev/null || echo "000"
    )"
    if [[ "$auth_code" != "200" ]]; then
      fail "authenticated MCP initialize returned HTTP ${auth_code}"
      return
    fi

    local session_id
    session_id="$(awk 'BEGIN{IGNORECASE=1} /^mcp-session-id:/ {gsub(/\r/,"",$2); print $2; exit}' "$tmp_dir/mcp_headers.txt")"
    local tools_payload='{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
    local tools_code
    if [[ -n "$session_id" ]]; then
      tools_code="$(
        curl -sS --max-time 15 -o "$tmp_dir/mcp_tools.txt" -w '%{http_code}' \
          -X POST "$auth_url" \
          -H 'Content-Type: application/json' \
          -H 'Accept: application/json, text/event-stream' \
          -H "Mcp-Session-Id: ${session_id}" \
          -d "$tools_payload" 2>/dev/null || echo "000"
      )"
    else
      tools_code="$(
        curl -sS --max-time 15 -o "$tmp_dir/mcp_tools.txt" -w '%{http_code}' \
          -X POST "$auth_url" \
          -H 'Content-Type: application/json' \
          -H 'Accept: application/json, text/event-stream' \
          -d "$tools_payload" 2>/dev/null || echo "000"
      )"
    fi
    if [[ "$tools_code" == "200" ]] && grep -q '"tools"' "$tmp_dir/mcp_tools.txt"; then
      pass "authenticated MCP initialize + tools/list succeeded"
    else
      fail "authenticated MCP tools/list failed (HTTP ${tools_code})"
    fi
  else
    echo "INFO: PENPOT_MCP_USER_TOKEN not set; skipping authenticated MCP smoke check"
  fi
}

check_static
if [[ "$STATIC_ONLY" == "false" ]]; then
  check_runtime
  check_closed_ports
  check_https_and_mcp
fi

if (( FAILURES > 0 )); then
  printf '\n%d check(s) failed.\n' "$FAILURES" >&2
  exit 1
fi

printf '\nAll checks passed.\n'
