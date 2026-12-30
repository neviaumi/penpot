SPEC: [../spec.md]

# Task: Create Antigravity Penpot MCP Plugin & Verify Live Integration

## Goal
Create the secret-free reusable `penpot` plugin in `/home/david/my-apps/antigravity-plugins/plugins/penpot/`, symlink it into `~/.gemini/config/plugins/penpot`, document the plugin change in `antigravity-plugins`, and verify Antigravity connects to `https://penpot.home.handy-david.dev/mcp/stream`, discovers Penpot's MCP tools, and executes at least one read/inspection action.

## Acceptance Criteria
- [X] `/home/david/my-apps/antigravity-plugins/plugins/penpot/plugin.json` and `mcp_config.json` exist with zero secrets, using top-level key `"mcpServers"` (NOT `"mservers"`), matching `McpConnectionProfile.serverName`, `McpConnectionProfile.transport`, `McpConnectionProfile.endpoint`, `McpConnectionProfile.authMode`, and `McpConnectionProfile.canvasBridge` per [data-model.md](../data-model.md) and [contracts/scripts-and-plugin-cli.md](../contracts/scripts-and-plugin-cli.md).
- [X] `/home/david/my-apps/antigravity-plugins/README.md` and `/home/david/my-apps/antigravity-plugins/changelog.md` are updated (per mandatory rule in `antigravity-plugins/Agents.md`).
- [X] `~/.gemini/config/plugins/penpot` is symlinked to `/home/david/my-apps/antigravity-plugins/plugins/penpot`.
- [X] MCP is enabled in Penpot (**Your account → Integrations → MCP Server**), Antigravity discovers Penpot's MCP tools via HTTPS OAuth (primary) or machine-local `~/.gemini/config/mcp_config.json` `?userToken=<KEY>` fallback (never committed), and at least one read/inspection MCP action succeeds against the running instance.
- [X] Zero personal MCP tokens or credentials exist in either repository (`penpot` or `antigravity-plugins`).

## Out of Scope
- Modifying `docker-compose.yaml` or `scripts/` (covered in Tasks 01–02).
- Writing custom MCP tools beyond Penpot's built-in `penpotapp/mcp` server.
- Editing `/home/david/my-apps/penpot/Agents.md` or `README.md` (covered in Task 05).

## Implementation Plan
- [X] 1. Red (precondition): Confirm `/home/david/my-apps/antigravity-plugins/plugins/penpot` and `~/.gemini/config/plugins/penpot` do not yet exist
- [X] 2. Fix/Implement: Create plugin files in `/home/david/my-apps/antigravity-plugins/plugins/penpot/`
  - Write `plugin.json` (`$schema`, `"name": "penpot"`, `"description"`).
  - Write `mcp_config.json` with `"mcpServers": { "penpot": { "url": "https://penpot.home.handy-david.dev/mcp/stream" } }`.
- [X] 3. Fix/Implement: Update `/home/david/my-apps/antigravity-plugins/README.md` and `/home/david/my-apps/antigravity-plugins/changelog.md`
  - Add the `penpot` plugin entry in `README.md` and record the addition under today's date in `changelog.md` (required by `antigravity-plugins/Agents.md`).
- [X] 4. Fix/Implement: Symlink the plugin into `~/.gemini/config/plugins/penpot`
  - `mkdir -p ~/.gemini/config/plugins && ln -s /home/david/my-apps/antigravity-plugins/plugins/penpot ~/.gemini/config/plugins/penpot`.
- [X] 5. Green: Verify JSON validity, symlink target, zero secrets, and live Antigravity MCP connection
  - Validate both JSON files via `python3 -m json.tool`.
  - Guide/perform enabling MCP in Penpot UI (**Your account → Integrations → MCP Server**), authenticate via HTTPS OAuth (or configure non-committed `~/.gemini/config/mcp_config.json` `?userToken=<KEY>` fallback if interactive OAuth is unsupported), verify tool discovery + one read/inspection action, and note the live-canvas Penpot MCP Plugin step (`McpConnectionProfile.canvasBridge`) if canvas tools require an open design file.
  - Optionally run `PENPOT_MCP_USER_TOKEN=<KEY> ./scripts/test.sh` to verify the authenticated Streamable HTTP contract end-to-end.

## Test Plan
- [X] `python3 -m json.tool /home/david/my-apps/antigravity-plugins/plugins/penpot/plugin.json` exits `0`.
- [X] `python3 -m json.tool /home/david/my-apps/antigravity-plugins/plugins/penpot/mcp_config.json` exits `0` and contains top-level `"mcpServers"`.
- [X] `readlink -f ~/.gemini/config/plugins/penpot` prints `/home/david/my-apps/antigravity-plugins/plugins/penpot`.
- [X] Grep confirms zero `userToken=` values committed in `/home/david/my-apps/antigravity-plugins/plugins/penpot/`.
- [X] Live Antigravity MCP tool discovery and one read/inspection call succeed against `https://penpot.home.handy-david.dev/mcp/stream`.

## Explore
- `antigravity-plugins/Agents.md` contains a typo (`"mservers"`) in its example snippet; the real Antigravity schema in `agy-customizations/docs/mcp_servers.md` requires `"mcpServers"`.
- `antigravity-plugins/Agents.md` enforces an automatic `changelog.md` update rule whenever plugins are added, updated, or deleted.
- Antigravity natively supports Streamable HTTP remote servers via `"url"` — no `mcp-remote` or SSE bridge is required.
- Standalone `.agents/mcp_config.json` is NOT auto-loaded by Antigravity; global plugin symlink or `~/.gemini/config/mcp_config.json` is required.
