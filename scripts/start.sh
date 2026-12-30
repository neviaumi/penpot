#!/usr/bin/env bash
set -euo pipefail

MODE="${1:---dev}"
case "$MODE" in
  --dev|--prod)
    ;;
  --help|-h)
    echo "Usage: $0 [--dev|--prod]"
    exit 0
    ;;
  *)
    echo "ERROR: Unknown mode '$MODE'. Use --dev or --prod." >&2
    exit 1
    ;;
esac

if (( $# > 1 )); then
  echo "ERROR: Unexpected extra arguments. Usage: $0 [--dev|--prod]" >&2
  exit 1
fi

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(CDPATH="" cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="$ROOT_DIR/docker-compose.yaml"
ENV_FILE="$ROOT_DIR/.env"
PUBLIC_URI="https://penpot.home.handy-david.dev"

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: docker is not installed or not in PATH." >&2
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "ERROR: Docker Compose plugin is not available." >&2
  exit 1
fi

if [[ ! -f "$COMPOSE_FILE" ]]; then
  echo "ERROR: Missing $COMPOSE_FILE." >&2
  exit 1
fi

if ! docker network inspect proxy-network >/dev/null 2>&1; then
  echo "ERROR: External Docker network 'proxy-network' does not exist. Start the shared reverse-proxy stack first." >&2
  exit 1
fi

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Generating $ENV_FILE with unique credentials..."
  (
    umask 077
    python3 - <<'PY' > "$ENV_FILE"
import secrets
print("PENPOT_SECRET_KEY=" + secrets.token_urlsafe(64))
print("PENPOT_DATABASE_PASSWORD=" + secrets.token_urlsafe(32))
PY
  )
fi

echo "Starting Penpot stack in ${MODE} mode..."
docker compose -f "$COMPOSE_FILE" up -d --remove-orphans

echo "Waiting for ${PUBLIC_URI}/ to become reachable over HTTPS..."
attempt=1
max_attempts=8
waits=(1 2 4 8 16 32 60 60)

while (( attempt <= max_attempts )); do
  http_code="$(curl -sS -L --max-time 10 -o /dev/null -w '%{http_code}' "${PUBLIC_URI}/" 2>/dev/null || echo "000")"
  if [[ "$http_code" == "200" ]]; then
    echo "Penpot is ready at ${PUBLIC_URI}."
    exit 0
  fi

  if (( attempt == max_attempts )); then
    echo "ERROR: Network error — failed to reach ${PUBLIC_URI}/ after ${max_attempts} attempts (last HTTP status: ${http_code}). Check Traefik, DNS, and container logs." >&2
    exit 1
  fi

  wait_s="${waits[$((attempt - 1))]}"
  echo "Attempt ${attempt}/${max_attempts} returned HTTP ${http_code}; retrying in ${wait_s}s..."
  sleep "$wait_s"
  attempt=$((attempt + 1))
done
