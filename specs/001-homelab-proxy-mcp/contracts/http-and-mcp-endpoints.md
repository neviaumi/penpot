# Contract: HTTP & MCP External Endpoints

All external access to this Penpot deployment flows exclusively through the shared Traefik HTTPS gateway at `https://penpot.home.handy-david.dev`.

## 1. Web Application (`https://penpot.home.handy-david.dev`)

- **Request**: `GET https://penpot.home.handy-david.dev/`
- **Expected Response**:
  - Valid TLS certificate trusted by the host/browser (no `-k` / insecure override required).
  - HTTP `200 OK` (or redirect resolving to `200 OK` on `https://penpot.home.handy-david.dev`), completing within 3 seconds under normal homelab conditions.
  - Response HTML/configuration reflects `https://penpot.home.handy-david.dev` as the public URI (no `http://localhost:9001` references or mixed content).
  - Public self-registration is disabled (`disable-registration` active; registration UI/action is unavailable).
  - Authenticated login responses issue cookies with the `Secure` attribute.
  - Real-time canvas WebSockets upgrade cleanly over `wss://penpot.home.handy-david.dev/ws/notifications`.

## 2. MCP Streamable HTTP Endpoint (`https://penpot.home.handy-david.dev/mcp/stream`)

- **Unauthenticated Request (Negative Contract)**:
  - `POST https://penpot.home.handy-david.dev/mcp/stream` with MCP `initialize` payload and no `Authorization` header or `userToken` query parameter (or with an invalid token).
  - Expected Response: HTTP `401 Unauthorized` or `403 Forbidden` (or JSON-RPC auth error) with zero user data, design metadata, or internal stack traces leaked.
- **Authenticated Request (OAuth Primary Flow)**:
  - Client connects to `https://penpot.home.handy-david.dev/mcp/stream`.
  - Penpot directs OAuth authorization through `https://penpot.home.handy-david.dev/api/mcp/oauth`.
  - After user consent, MCP `initialize` and `tools/list` return the available Penpot MCP toolset.
- **Authenticated Request (Personal Key Fallback)**:
  - `POST https://penpot.home.handy-david.dev/mcp/stream?userToken=<USER_MCP_KEY>` with valid `Accept: application/json, text/event-stream` and `Content-Type: application/json` headers.
  - Expected Response: HTTP `200 OK` with MCP `initialize` response and subsequent `tools/list` tool definitions.
  - Actions operating on a live design canvas require an open Penpot design file with the Penpot MCP Plugin connected; otherwise the tool returns a clear user-facing message indicating no plugin session is connected.

## 3. MCP OAuth Authorization Endpoint (`https://penpot.home.handy-david.dev/api/mcp/oauth`)

- Configured via `PENPOT_MCP_AUTH_URI=https://penpot.home.handy-david.dev/api/mcp/oauth`.
- Served over HTTPS with no embedded credentials, query parameters, or fragments.

## 4. Closed Host Ports & Internal Network Isolation (Negative Contract)

- `http://127.0.0.1:9001/` MUST refuse connections (no host port binding on `penpot-frontend`).
- `http://127.0.0.1:8025/` MUST refuse connections (`penpot-mailpit` removed).
- `penpot-backend`, `penpot-admin-console`, `penpot-mcp`, `penpot-exporter`, `penpot-postgres`, and `penpot-valkey` MUST NOT attach to `proxy-network` or publish host ports.
