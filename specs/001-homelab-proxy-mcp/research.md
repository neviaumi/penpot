# Research: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

All technical unknowns for feature `001-homelab-proxy-mcp` have been resolved below. Zero `NEEDS CLARIFICATION` items remain.

## 1. Traefik Reverse Proxy Routing & Network Isolation

- **Decision**: Attach only `penpot-frontend` to both an internal `penpot` bridge network and the external `proxy-network`, remove all published host ports (`127.0.0.1:9001:8080`, `127.0.0.1:8025:8025`), and expose `penpot-frontend` through Traefik with:
  - `traefik.enable=true`
  - `traefik.docker.network=proxy-network`
  - `traefik.http.routers.penpot.rule=Host(\`penpot.home.handy-david.dev\`)`
  - `traefik.http.routers.penpot.entrypoints=websecure`
  - `traefik.http.routers.penpot.tls=true`
  - `traefik.http.services.penpot.loadbalancer.server.port=8080`
- **Rationale**:
  - Matches the homelab Traefik conventions verified in `local-ai/compose.yaml` and `storage/docker-compose.yml` (`websecure` entrypoint, `tls=true`, external `proxy-network`).
  - Explicitly setting `traefik.docker.network=proxy-network` prevents Traefik from picking the internal `penpot` bridge IP (a common source of HTTP 504 timeouts on multi-network containers).
  - Penpot 2.18's `penpotapp/frontend` container listens on port `8080` (already confirmed in the existing `compose.yaml` mapping `127.0.0.1:9001:8080`).
  - Traefik supports WebSockets (`wss://`) natively without extra middleware, preserving Penpot's real-time collaborative canvas traffic.
  - Keeping `penpot-backend`, `penpot-admin-console`, `penpot-mcp`, `penpot-exporter`, `penpot-postgres`, and `penpot-valkey` strictly on the internal `penpot` network ensures they cannot be reached from `proxy-network` or the host.
- **Alternatives considered**:
  - Keeping `127.0.0.1:9001:8080` alongside Traefik: Rejected per Clarification Q4 (Option A) because plain HTTP conflicts with secure session cookies and creates an unnecessary duplicate entry point.
  - Putting all containers on `proxy-network`: Rejected because it weakens isolation and risks DNS collisions (e.g., `postgres` vs the shared homelab PostgreSQL instance).

## 2. Public URI, Secure Cookies, SMTP Removal & Single-User Access Control

- **Decision**:
  - Set `PENPOT_PUBLIC_URI: ${PENPOT_PUBLIC_URI:-https://penpot.home.handy-david.dev}`.
  - Set `PENPOT_FLAGS: ${PENPOT_FLAGS:-disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console}`.
  - Remove `disable-secure-session-cookies` so Penpot enforces `Secure` session cookies over HTTPS.
  - Remove `enable-smtp`, all `PENPOT_SMTP_*` variables from `penpot-backend`, and the entire `penpot-mailpit` service from `docker-compose.yaml`.
  - Provision the single owner account via `docker compose exec penpot-backend python3 manage.py create-profile` using an email-formatted login identifier and a password of at least 8 characters.
- **Rationale**:
  - Removing `enable-smtp` and Mailpit eliminates an unnecessary container and port `8025`; Penpot handles disabled SMTP gracefully by printing email payloads to backend logs instead of failing startup.
  - Setting `disable-registration` alongside `disable-email-verification` fulfills Clarification Q2 (Option B) so nobody else on the homelab network can self-register without email verification.
  - `enable-prepl-server` is required for `manage.py create-profile` to communicate with the running backend.
  - `enable-access-tokens` and `enable-mcp` enable user access tokens and Penpot's built-in MCP integration endpoints.
  - Note: Existing `penpot_postgres` and `penpot_assets` volumes are preserved across redeploys; credentials are never hardcoded in git.
- **Alternatives considered**:
  - Keeping Mailpit for local email capture: Rejected because this is a single-user SMTP-free deployment where no email flows are needed.
  - Keeping open self-registration: Rejected per Clarification Q2 (Option B).
  - Hardcoding a default password in `docker-compose.yaml` or scripts: Rejected to keep credentials out of version control and allow passwords meeting Penpot's 8-character policy.

## 3. Penpot MCP Server (`penpotapp/mcp:2.18`) Authentication & Backend Wiring

- **Decision**:
  - Keep `penpot-mcp` on the internal `penpot` network (proxied through `penpot-frontend` at `/mcp/stream` when `enable-mcp` is set).
  - Configure `PENPOT_MCP_AUTH_URI: ${PENPOT_MCP_AUTH_URI:-https://penpot.home.handy-david.dev/api/mcp/oauth}` and `PENPOT_MCP_BACKEND_URI: http://penpot-backend:6060/` on `penpot-mcp`, with `depends_on: [penpot-backend]`.
  - Support both HTTPS OAuth sign-in (primary flow at `https://penpot.home.handy-david.dev/mcp/stream`) and personal MCP access keys (fallback at `https://penpot.home.handy-david.dev/mcp/stream?userToken=<KEY>` generated under **Your account → Integrations → MCP Server**).
- **Rationale**:
  - Official `penpotapp/mcp` runs natively in multi-user mode with no built-in option to disable authentication; it requires authenticated user context to associate incoming AI client sessions with the owner's Penpot account and browser MCP plugin session.
  - `PENPOT_MCP_AUTH_URI` meets Penpot's requirement of an HTTPS URL ending in `/api/mcp/oauth` with no credentials, query parameters, or fragments.
  - Matches Clarification Q3 (Option A): OAuth works cleanly when supported by the client, while `?userToken=...` provides an immediate token-based fallback with no server reconfiguration.
- **Alternatives considered**:
  - Disabling authentication on `penpotapp/mcp`: Not supported by the official container image.
  - Running `npx -y @penpot/mcp@latest` locally instead of the container: Rejected because the self-hosted `docker-compose.yaml` already ships `penpotapp/mcp:2.18` and routes it cleanly over HTTPS through `penpot-frontend`.

## 4. Antigravity MCP Client Integration & Reusable Plugin Strategy

- **Decision**:
  - Create a secret-free reusable plugin in `/home/david/my-apps/antigravity-plugins/plugins/penpot/` containing:
    - `plugin.json` (metadata manifest)
    - `mcp_config.json` using top-level key `"mcpServers"` and Streamable HTTP `"url": "https://penpot.home.handy-david.dev/mcp/stream"`
  - Symlink it into `~/.gemini/config/plugins/penpot` so it is active across all Antigravity workspaces.
  - Update `antigravity-plugins/README.md` and `antigravity-plugins/changelog.md` per the workspace rule in `antigravity-plugins/Agents.md`.
  - Document the machine-local fallback in `~/.gemini/config/mcp_config.json` using `?userToken=<YOUR_MCP_KEY>` (never committed to git) if interactive browser OAuth is unavailable in the active Antigravity runtime.
  - Document the required live-canvas bridge step (open a design file in Penpot, launch the Penpot MCP Plugin, click **Connect to MCP server**) for canvas inspection/editing tools.
- **Rationale**:
  - Per Antigravity's official MCP guide (`agy-customizations/docs/mcp_servers.md`), Antigravity natively supports Streamable HTTP remote endpoints via `"url"` (no `mcp-remote` or legacy SSE bridge needed) and uses `"mcpServers"` as the top-level JSON key.
  - Note pitfall: `antigravity-plugins/Agents.md` contains a typo (`"mservers"`) in its example snippet; the plugin MUST use `"mcpServers"`.
  - Antigravity does **not** auto-load a standalone `.agents/mcp_config.json`; packaging the secret-free URL in `antigravity-plugins/plugins/penpot/` fulfills the user's request cleanly and follows Constitution Principle II.
- **Alternatives considered**:
  - Standalone `.agents/mcp_config.json`: Not supported by Antigravity discovery rules.
  - Committing a `?userToken=...` URL inside `antigravity-plugins`: Rejected because personal credentials must stay out of version control.

## 5. Lifecycle Scripts & Red-Fix-Green Verification

- **Decision**:
  - Add standalone POSIX executable scripts under `scripts/`:
    - `scripts/start.sh` (defaults to `--dev`, supports `--prod`, bootstraps `.env` with `umask 077` if missing, verifies `proxy-network` exists, runs `docker compose up -d --remove-orphans`, polls `https://penpot.home.handy-david.dev` with exponential backoff up to 8 retries capped at 60s).
    - `scripts/stop.sh` (`docker compose down` without `-v`).
    - `scripts/create-owner.sh` (validates email format and password >= 8 chars, runs `manage.py create-profile` inside `penpot-backend`).
    - `scripts/test.sh` (verifies static Compose configuration, container health & network isolation, closed localhost ports `9001` & `8025`, zero `penpot-mailpit`, HTTPS app reachability & secure cookie/TLS check, registration-disabled check, unauthenticated MCP rejection, and optional authenticated MCP `initialize`/`tools/list` smoke test when `PENPOT_MCP_USER_TOKEN` is supplied).
- **Rationale**:
  - Satisfies Constitution Principles IV (script-driven lifecycle), VII (8-retry exponential backoff capped at 60s with explicit user-facing network error message), and VIII (Red-Fix-Green TDD with real running services and zero mocks).
  - Using `--remove-orphans` on `docker compose up -d` ensures any previously started `penpot-mailpit` container is cleaned up automatically when removed from `docker-compose.yaml`.
- **Alternatives considered**:
  - Wrapping checks in a Python/Node test runner: Unnecessary extra dependency when standard POSIX shell + `docker compose` + `curl` + `python3` (stdlib) already exist on the host.
