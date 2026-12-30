# Self-hosted Penpot

This repository runs self-hosted Penpot with Docker Compose (`docker-compose.yaml`), exposed exclusively over HTTPS through the homelab Traefik reverse proxy at **https://penpot.home.handy-david.dev**.

Outbound email (SMTP) and public self-registration are disabled for single-user homelab operation, and Penpot's built-in MCP server is wired for authenticated Antigravity integration.

## Prerequisites

- Docker Engine and the Docker Compose plugin
- Shared homelab Traefik reverse proxy running on the external `proxy-network` Docker bridge with trusted TLS certificates for `*.home.handy-david.dev`
- DNS / hosts resolution for `penpot.home.handy-david.dev`

## Lifecycle Commands

```sh
# Start the stack (auto-generates .env with umask 077 on first run)
./scripts/start.sh

# Provision the single owner account (email format, password >= 8 chars)
./scripts/create-owner.sh --email penpot@fakemail.com --fullname "Owner"

# Verify static config, service health, closed ports, HTTPS, and MCP auth
./scripts/test.sh

# Stop containers while preserving database and asset volumes
./scripts/stop.sh
```

Open **https://penpot.home.handy-david.dev** and sign in with the provisioned owner account (no email verification required). Database and uploaded assets are stored in the `penpot_postgres` and `penpot_assets` Docker volumes; retain `.env` and both volumes for restarts and backups.

Changing `PENPOT_DATABASE_PASSWORD` in `.env` does not change the password inside an existing PostgreSQL volume. Direct localhost ports are intentionally disabled — all traffic enters through Traefik over HTTPS.

## Connect Antigravity to Penpot MCP

Penpot's containerized MCP server (`penpotapp/mcp`) runs in multi-user mode and requires authentication. It exposes a Streamable HTTP endpoint at `https://penpot.home.handy-david.dev/mcp/stream` supporting both HTTPS OAuth (`/api/mcp/oauth`) and personal access keys.

1. **Enable MCP in Penpot**: Open **Your account → Integrations → MCP Server** and enable it.
2. **Link the shared secret-free plugin** (from `/home/david/my-apps/antigravity-plugins`):
   ```sh
   mkdir -p ~/.gemini/config/plugins
   ln -s /home/david/my-apps/antigravity-plugins/plugins/penpot ~/.gemini/config/plugins/penpot
   ```
3. **Store your MCP key in GCP Secret Manager**: The token is hosted as `penpot-mcp-user-token` in GCP project `playground-490100` (managed via `/home/david/my-apps/gcp-playground`). The `penpot` plugin's zero-dependency Stdio bridge (`scripts/mcp_bridge.py`) fetches it automatically via `gcloud` (or uses `PENPOT_MCP_USER_TOKEN` if exported locally).
   - Verify end-to-end (automatically fetches the secret via `gcloud`):
     ```sh
     ./scripts/test.sh
     ```
4. **Reload & connect live canvas**: Reload MCP servers in Antigravity (**Additional Options (...) → MCP Servers**). For canvas edits/exports, open your design file in Penpot, launch the **Penpot MCP Plugin**, and click **Connect to MCP server**.

## Reference

- Agent & architecture guidelines: [Agents.md](Agents.md)
- Official [Penpot Docker guide](https://help.penpot.app/technical-guide/getting-started/docker/) and [configuration reference](https://help.penpot.app/technical-guide/configuration/)
