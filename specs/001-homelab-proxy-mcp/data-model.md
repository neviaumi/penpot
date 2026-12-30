# Data & Configuration Model: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

This feature introduces no custom database tables or schema changes. Instead, it defines four operational configuration and runtime entities governing the Penpot deployment, owner account, and Antigravity MCP integration.

## 1. `ComposeStack`
Represents the containerized Penpot runtime orchestrated by `docker-compose.yaml` (renamed from `compose.yaml`).

| Service | Image | Networks | Host Ports | Role |
|---------|-------|----------|------------|------|
| `penpot-frontend` | `penpotapp/frontend:${PENPOT_VERSION:-2.18}` | `penpot`, `proxy-network` | None | Web UI, asset/API reverse proxy, `/mcp/stream` proxy; Traefik target (`8080`) |
| `penpot-backend` | `penpotapp/backend:${PENPOT_VERSION:-2.18}` | `penpot` | None | Core API, auth, `manage.py` prepl server, MCP OAuth/token backend |
| `penpot-admin-console` | `penpotapp/admin-console:${PENPOT_VERSION:-2.18}` | `penpot` | None | Admin console UI proxied internally via `penpot-frontend` |
| `penpot-mcp` | `penpotapp/mcp:${PENPOT_VERSION:-2.18}` | `penpot` | None | Multi-user MCP Streamable HTTP server with OAuth & `userToken` support |
| `penpot-exporter` | `penpotapp/exporter:${PENPOT_VERSION:-2.18}` | `penpot` | None | Design export renderer backed by Valkey |
| `penpot-postgres` | `postgres:15` | `penpot` | None | Dedicated Penpot relational database (`penpot_postgres` volume) |
| `penpot-valkey` | `valkey/valkey:8.1` | `penpot` | None | Dedicated session/WebSocket pub-sub cache |

- **Removed Service**: `penpot-mailpit` (SMTP capture service and port `8025` removed completely).
- **Networks**:
  - `penpot`: internal Docker bridge isolating all backend/data services.
  - `proxy-network`: external shared Docker bridge attached **only** to `penpot-frontend`.
- **Persistent Volumes**: `penpot_postgres`, `penpot_assets` (retained on `stop.sh`).
- **Validation Rules**:
  - Zero published `ports:` entries across all services.
  - `penpot-frontend` carries `traefik.docker.network=proxy-network` and `loadbalancer.server.port=8080`.
  - `penpot-postgres` and `penpot-valkey` remain healthy; zero `penpot-mailpit` containers exist.

## 2. `EnvironmentConfig`
Local runtime configuration stored in `.env` (gitignored, created with `umask 077`).

| Variable | Required | Default | Purpose |
|----------|----------|---------|---------|
| `PENPOT_SECRET_KEY` | Yes | Generated (`token_urlsafe(64)`) | Cryptographic signing key for sessions and tokens |
| `PENPOT_DATABASE_PASSWORD` | Yes | Generated (`token_urlsafe(32)`) | Password for `penpot-postgres` |
| `PENPOT_VERSION` | No | `2.18` | Image tag for Penpot services |
| `PENPOT_PUBLIC_URI` | No | `https://penpot.home.handy-david.dev` | Canonical HTTPS base URL |
| `PENPOT_FLAGS` | No | `disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console` | Runtime feature flags |
| `PENPOT_MCP_AUTH_URI` | No | `https://penpot.home.handy-david.dev/api/mcp/oauth` | Public HTTPS OAuth authorization URI for `penpot-mcp` |
| `PENPOT_MCP_BACKEND_URI` | No | `http://penpot-backend:6060/` | Internal backend URI used by `penpot-mcp` |

- **Validation Rules**:
  - `.env` MUST NOT be tracked in git.
  - `PENPOT_PUBLIC_URI` and `PENPOT_MCP_AUTH_URI` MUST use `https://` with no query string, credentials, or fragment.
  - `PENPOT_FLAGS` MUST NOT include `enable-smtp` or `disable-secure-session-cookies`.
  - `PENPOT_SMTP_*` variables MUST be absent from `docker-compose.yaml`.

## 3. `OwnerProfile`
The single manually provisioned Penpot user profile for this homelab instance.

| Field | Format / Constraint | Source |
|-------|---------------------|--------|
| `email` | Valid email address (e.g., `penpot@fakemail.com`) | CLI argument (`--email`) |
| `fullname` | Non-empty display name | CLI argument (`--fullname`) |
| `password` | Minimum 8 characters | Interactive hidden prompt or `PENPOT_OWNER_PASSWORD` (never committed) |

- **State Transitions**:
  `absent` → (provisioned via `scripts/create-owner.sh` → `manage.py create-profile`) → `active` (email verification bypassed) → `authenticated` (browser login at `https://penpot.home.handy-david.dev`) → `mcp_enabled` (enabled under **Your account → Integrations → MCP Server**).

## 4. `McpConnectionProfile`
Client connection definition used by Antigravity to reach Penpot's MCP server.

| Field | Value / Constraint | Storage Location |
|-------|--------------------|------------------|
| `serverName` | `penpot` | `mcp_config.json` (`mcpServers.penpot`) |
| `transport` | Streamable HTTP (`url` field; no legacy SSE bridge) | `mcp_config.json` |
| `endpoint` | `https://penpot.home.handy-david.dev/mcp/stream` | Shared plugin (`antigravity-plugins/plugins/penpot/mcp_config.json`) |
| `authMode` | `oauth` (primary) or `userToken` (`?userToken=<KEY>` fallback) | OAuth in shared plugin; `userToken` strictly in local `~/.gemini/config/mcp_config.json` |
| `canvasBridge` | Active browser tab running Penpot MCP Plugin (`Connected`) | Runtime state inside Penpot web UI |

- **Validation Rules**:
  - Top-level JSON key MUST be `"mcpServers"`.
  - Shared plugin MUST contain zero secrets or personal tokens.
  - Unauthenticated requests to `endpoint` MUST be rejected without exposing user or design data.
