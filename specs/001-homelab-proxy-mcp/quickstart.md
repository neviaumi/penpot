# Quickstart Validation Guide: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

Follow these steps to deploy and verify the self-hosted Penpot stack behind `https://penpot.home.handy-david.dev`, confirm SMTP-free single-user operation, and connect Antigravity to Penpot's MCP server.

## Prerequisites
- Docker Engine and Docker Compose plugin installed.
- Shared homelab Traefik reverse proxy running on the external `proxy-network` Docker bridge with trusted TLS certificates for `*.home.handy-david.dev`.
- Local DNS/hosts resolves `penpot.home.handy-david.dev` to the homelab host.

## 1. Start the Stack
```sh
./scripts/start.sh
```
- Creates `.env` with `umask 077` if absent, verifies `proxy-network`, removes any orphaned `penpot-mailpit` container, and waits for `https://penpot.home.handy-david.dev` over trusted HTTPS (see [contracts/scripts-and-plugin-cli.md](./contracts/scripts-and-plugin-cli.md)).

## 2. Provision the Single Owner Account
```sh
./scripts/create-owner.sh --email penpot@fakemail.com --fullname "Owner"
```
- Enter a password of at least 8 characters when prompted (never committed to git).
- Verify login works immediately at `https://penpot.home.handy-david.dev` without email verification and that self-registration is unavailable.

## 3. Run Automated Verification
```sh
./scripts/test.sh
```
- Verifies all contracts in [contracts/http-and-mcp-endpoints.md](./contracts/http-and-mcp-endpoints.md): static Compose rules, 7 running services with zero `penpot-mailpit`, closed localhost ports (`9001`, `8025`), trusted HTTPS `200 OK` (< 3s), and unauthenticated `/mcp/stream` rejection.

## 4. Enable & Connect Antigravity MCP
1. In Penpot (`https://penpot.home.handy-david.dev`), open **Your account → Integrations → MCP Server** and enable it.
2. Symlink the secret-free reusable plugin (if not already linked):
   ```sh
   mkdir -p ~/.gemini/config/plugins
   ln -s /home/david/my-apps/antigravity-plugins/plugins/penpot ~/.gemini/config/plugins/penpot
   ```
3. In Antigravity, open **Additional Options (...) → MCP Servers** and verify `penpot` connects via HTTPS OAuth (`/api/mcp/oauth`).
   - **Fallback**: If interactive OAuth is not available, copy your MCP key from Penpot settings and add the Streamable HTTP URL with `?userToken=<YOUR_MCP_KEY>` in `~/.gemini/config/mcp_config.json` (never committed).
   - Optionally verify token auth from the CLI:
     ```sh
     PENPOT_MCP_USER_TOKEN=<YOUR_MCP_KEY> ./scripts/test.sh
     ```
4. For live canvas inspection/editing tools, open a design file in Penpot, launch the **Penpot MCP Plugin**, and click **Connect to MCP server**.

## 5. Stop the Stack (Optional)
```sh
./scripts/stop.sh
```
- Stops containers cleanly while preserving `penpot_postgres` and `penpot_assets` volumes.
