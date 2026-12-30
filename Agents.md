# Project Agent Guidelines (`penpot`)

Self-hosted Penpot 2.18 design workspace for the homelab (`/home/david/my-apps/penpot`), exposed over HTTPS via the shared Traefik reverse proxy with SMTP disabled, single-user access control, and Antigravity MCP integration.

---

## 1. Role & Purpose

- **Purpose**: Self-hosted Penpot design tool accessible at `https://penpot.home.handy-david.dev` with built-in multi-user MCP server (`penpotapp/mcp`) exposed at `https://penpot.home.handy-david.dev/mcp/stream`.
- **Location**: `/home/david/my-apps/penpot`.

---

## 2. Docker & Network Architecture

- **Compose File**: `docker-compose.yaml` orchestrates 7 upstream services:
  - `penpot-frontend` (`penpotapp/frontend:2.18`): Attached to both internal `penpot` bridge and external `proxy-network`. Exposes web UI, API, admin console proxy, and `/mcp/stream` proxy via Traefik (`websecure`, `tls=true`, `traefik.docker.network=proxy-network`, `loadbalancer.server.port=8080`). No host ports published.
  - `penpot-backend` (`penpotapp/backend:2.18`): Internal `penpot` network only. Runs core API, `manage.py` prepl server (`enable-prepl-server`), and MCP OAuth/token backend.
  - `penpot-admin-console` (`penpotapp/admin-console:2.18`): Internal `penpot` network only.
  - `penpot-mcp` (`penpotapp/mcp:2.18`): Internal `penpot` network only, `depends_on: [penpot-backend]`, configured with `PENPOT_MCP_AUTH_URI=https://penpot.home.handy-david.dev/api/mcp/oauth` and `PENPOT_MCP_BACKEND_URI=http://penpot-backend:6060/`.
  - `penpot-exporter` (`penpotapp/exporter:2.18`): Internal `penpot` network only.
  - `penpot-postgres` (`postgres:15`): Dedicated PostgreSQL volume (`penpot_postgres`), internal `penpot` network only.
  - `penpot-valkey` (`valkey/valkey:8.1`): Session/WebSocket pub-sub cache, internal `penpot` network only.
- **Removed Services & Exposure**:
  - No local email-capture container, no `PENPOT_SMTP_*` variables, and no `enable-smtp` flag (`disable-smtp` is set).
  - No published host ports (`9001` and `8025` are closed).
- **Persistent Volumes**: `penpot_postgres` and `penpot_assets` (retained on `./scripts/stop.sh`).
- **Default Flags (`PENPOT_FLAGS`)**: `disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console` (`disable-secure-session-cookies` is omitted so `Secure` cookies are enforced over HTTPS).

---

## 3. Lifecycle Scripts (`scripts/`)

- **`./scripts/start.sh [--dev|--prod]`**: Defaults to `--dev`; verifies Docker/Compose and external `proxy-network`; bootstraps `.env` with `umask 077` if absent (never overwrites existing `.env`); runs `docker compose -f docker-compose.yaml up -d --remove-orphans`; waits for `https://penpot.home.handy-david.dev/` readiness with 8-retry exponential backoff capped at 60s.
- **`./scripts/stop.sh`**: Runs `docker compose -f docker-compose.yaml down` without `-v` (preserves volumes).
- **`./scripts/create-owner.sh --email <email> --fullname <name>`**: Validates email format and >= 8-char password (from `PENPOT_OWNER_PASSWORD` or hidden interactive prompt) and invokes `manage.py create-profile` inside `penpot-backend`. Never hardcode or commit passwords.
- **`./scripts/test.sh [--static-only]`**: Runs static `docker-compose.yaml` contract checks, runtime container health/isolation checks, closed localhost port checks (`9001`, `8025`), HTTPS TLS/latency (< 3s) and config checks, unauthenticated `/mcp/stream` rejection check, and optional `PENPOT_MCP_USER_TOKEN` smoke test.

---

## 4. Antigravity MCP Integration

- **Endpoint**: `https://penpot.home.handy-david.dev/mcp/stream` (Streamable HTTP — no `mcp-remote` or legacy SSE bridge required).
- **Authentication Required**: `penpotapp/mcp` runs natively in multi-user mode with no auth-disable toggle. In Penpot 2.18.7, static documentation tools (`high_level_overview`, `penpot_api_info`) work over `/mcp/stream` without a token, while workspace/canvas tools (`execute_code`, `export_shape`) require a personal `userToken` (`Error: No userToken found in session context`). `PENPOT_MCP_AUTH_URI` is pre-wired for HTTPS OAuth (`/api/mcp/oauth`), though live 2.18.7 returns `404` on `/api/mcp/oauth` — use the personal `userToken` fallback for authenticated canvas access.
- **Shared Plugin + GCP Secret Manager Bridge (Secret-Free)**:
  - Maintained at `/home/david/my-apps/antigravity-plugins/plugins/penpot/` (`plugin.json`, `mcp_config.json`, `scripts/mcp_bridge.py`), symlinked to `~/.gemini/config/plugins/penpot`.
  - Antigravity does **not** expand arbitrary shell variables inside `mcp_config.json` URLs, so `mcp_config.json` invokes `${PLUGIN_ROOT}/scripts/mcp_bridge.py`, which reads `PENPOT_MCP_USER_TOKEN` if set or fetches `penpot-mcp-user-token` from GCP Secret Manager (`playground-490100`, managed in `/home/david/my-apps/gcp-playground`) via `gcloud` and forwards Stdio ↔ Streamable HTTP with 8-retry / 60s exponential backoff.
  - Do **not** create a standalone `.agents/mcp_config.json` — Antigravity does not auto-load it.
- **Live Canvas Bridge**: Tools that inspect or modify an active design file require opening that file in Penpot, launching the **Penpot MCP Plugin**, and clicking **Connect to MCP server**.
