#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(CDPATH="" cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="$ROOT_DIR/docker-compose.yaml"

EMAIL=""
FULLNAME=""

while (( $# > 0 )); do
  case "$1" in
    --email)
      if (( $# < 2 )); then
        echo "ERROR: --email requires a value." >&2
        exit 1
      fi
      EMAIL="$2"
      shift 2
      ;;
    --fullname)
      if (( $# < 2 )); then
        echo "ERROR: --fullname requires a value." >&2
        exit 1
      fi
      FULLNAME="$2"
      shift 2
      ;;
    --help|-h)
      echo "Usage: $0 --email <email> --fullname <name>"
      echo "Reads password from PENPOT_OWNER_PASSWORD or prompts interactively (minimum 8 characters)."
      exit 0
      ;;
    *)
      echo "ERROR: Unknown option '$1'. Usage: $0 --email <email> --fullname <name>" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$EMAIL" || -z "$FULLNAME" ]]; then
  echo "ERROR: Both --email and --fullname are required." >&2
  exit 1
fi

if ! [[ "$EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then
  echo "ERROR: Invalid email format '$EMAIL'." >&2
  exit 1
fi

PASSWORD="${PENPOT_OWNER_PASSWORD:-}"
if [[ -z "$PASSWORD" ]]; then
  if [[ ! -t 0 ]]; then
    echo "ERROR: No interactive terminal and PENPOT_OWNER_PASSWORD is not set." >&2
    exit 1
  fi
  printf 'Enter owner password (min 8 chars): ' >&2
  read -r -s PASSWORD
  printf '\n' >&2
fi

if (( ${#PASSWORD} < 8 )); then
  echo "ERROR: Password must be at least 8 characters long." >&2
  exit 1
fi

if [[ ! -f "$COMPOSE_FILE" ]]; then
  echo "ERROR: Missing $COMPOSE_FILE." >&2
  exit 1
fi

docker compose -f "$COMPOSE_FILE" exec -T penpot-backend \
  python3 manage.py create-profile -e "$EMAIL" -p "$PASSWORD" -n "$FULLNAME"
