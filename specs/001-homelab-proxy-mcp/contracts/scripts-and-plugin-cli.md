# Contract: Lifecycle Scripts & Antigravity Plugin Interfaces

## 1. Repository Lifecycle Scripts (`scripts/`)

All scripts are executable POSIX shell scripts (`chmod +x`) invoked from any working directory (resolving the repo root relative to script path).

### `./scripts/start.sh [--dev|--prod]`
- **Mode default**: `--dev` (`MODE=${1:---dev}`), accepts `--prod`.
- **Behavior**:
  1. Verifies Docker and the Docker Compose plugin are available.
  2. Verifies the external Docker network `proxy-network` exists; fails with a clear message if missing.
  3. If `.env` does not exist, generates it with `umask 077` containing unique random `PENPOT_SECRET_KEY` and `PENPOT_DATABASE_PASSWORD` values (never overwrites an existing `.env`).
  4. Runs `docker compose -f docker-compose.yaml up -d --remove-orphans` (removing any orphaned `penpot-mailpit` container).
  5. Waits for `https://penpot.home.handy-david.dev` readiness using exponential backoff (maximum 8 retry attempts, wait cap 60 seconds). If still unreachable, prints a clear user-facing network error message and exits non-zero.
- **Exit codes**: `0` on healthy startup; non-zero on missing prerequisites, Compose error, or exhausted readiness retries.

### `./scripts/stop.sh`
- **Behavior**: Runs `docker compose -f docker-compose.yaml down` (preserves `penpot_postgres` and `penpot_assets` volumes; never passes `-v`).
- **Exit codes**: `0` on clean stop; non-zero on Docker error.

### `./scripts/create-owner.sh --email <email> --fullname <name>`
- **Inputs**:
  - `--email <email>`: Required; validated to match basic email format (`local@domain.tld`).
  - `--fullname <name>`: Required; non-empty display name.
  - Password: Read from `PENPOT_OWNER_PASSWORD` if exported, otherwise prompted interactively without echo. Validated to be at least 8 characters.
- **Behavior**: Invokes `docker compose -f docker-compose.yaml exec` on `penpot-backend` to run `python3 manage.py create-profile` without logging or committing the password.
- **Exit codes**: `0` on created profile; non-zero on invalid input or backend error.

### `./scripts/test.sh`
- **Behavior**: Executes live, non-mocked verification checks:
  1. **Static Compose Check**: Asserts `docker-compose.yaml` exists and legacy `compose.yaml` is absent; `docker compose -f docker-compose.yaml config` succeeds; asserts zero `ports:` published, zero `penpot-mailpit` service, zero `PENPOT_SMTP_*` vars, `disable-registration` + `disable-email-verification` + `enable-mcp` + `enable-access-tokens` + `enable-prepl-server` present, `disable-secure-session-cookies` absent, `enable-smtp` absent, `PENPOT_PUBLIC_URI=https://penpot.home.handy-david.dev`, `PENPOT_MCP_AUTH_URI=https://penpot.home.handy-david.dev/api/mcp/oauth`, `PENPOT_MCP_BACKEND_URI=http://penpot-backend:6060/`, and only `penpot-frontend` joined to `proxy-network`.
  2. **Runtime Stack Check**: Required 7 services running (`penpot-postgres` and `penpot-valkey` healthy), zero `penpot-mailpit` containers running.
  3. **Negative Port Check**: `127.0.0.1:9001` and `127.0.0.1:8025` refuse TCP connections.
  4. **HTTPS App Check**: `curl` (with normal TLS verification, retrying up to 8 times with 60s exponential backoff cap) confirms `https://penpot.home.handy-david.dev/` returns `200` within 3 seconds.
  5. **Unauthenticated MCP Rejection Check**: `POST https://penpot.home.handy-david.dev/mcp/stream` without credentials returns an auth rejection (`401`/`403` or explicit auth error) without leaking data.
  6. **Optional Authenticated MCP Smoke Check**: When `PENPOT_MCP_USER_TOKEN` is set in the caller's environment, sends MCP `initialize` + `tools/list` to `https://penpot.home.handy-david.dev/mcp/stream?userToken=...` and asserts a valid tool list is returned.
- **Exit codes**: `0` when all executed assertions pass; non-zero listing the first/all failing checks.

## 2. Antigravity Plugin Interface (`/home/david/my-apps/antigravity-plugins/plugins/penpot/`)

- **`plugin.json`**:
  ```json
  {
    "$schema": "https://antigravity.google/schemas/v1/plugin.json",
    "name": "penpot",
    "description": "Connects Antigravity to the self-hosted Penpot MCP server over HTTPS."
  }
  ```
- **`mcp_config.json`** (secret-free Streamable HTTP config using `"mcpServers"`):
  ```json
  {
    "mcpServers": {
      "penpot": {
        "url": "https://penpot.home.handy-david.dev/mcp/stream"
      }
    }
  }
  ```
- **Installation**: Symlinked to `~/.gemini/config/plugins/penpot`.
- **Fallback (machine-local only, never committed)**: If the active Antigravity runtime does not complete interactive browser OAuth against `/api/mcp/oauth`, configure `"url": "https://penpot.home.handy-david.dev/mcp/stream?userToken=<YOUR_MCP_KEY>"` in `~/.gemini/config/mcp_config.json` and disable the `penpot` plugin in Antigravity config to avoid duplicate server entries.
