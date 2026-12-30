SPEC: [../spec.md]

# Task: Author `Agents.md` and Update `README.md`

## Goal
Create project-level agent guidance (`Agents.md`) and update user-facing documentation (`README.md`) to accurately reflect `docker-compose.yaml`, `https://penpot.home.handy-david.dev`, SMTP-free single-user operation, lifecycle scripts, and secret-free Antigravity MCP setup instructions.

## Acceptance Criteria
- [X] `/home/david/my-apps/penpot/Agents.md` exists and documents architecture (`docker-compose.yaml`, 7 services, Traefik/`proxy-network` isolation, no Mailpit/SMTP), `scripts/` lifecycle entrypoints (`start.sh`, `stop.sh`, `create-owner.sh`, `test.sh`), single-user provisioning, and Antigravity MCP connection (shared `penpot` plugin in `antigravity-plugins` + local `~/.gemini/config/mcp_config.json` `?userToken=...` fallback + live canvas Penpot MCP Plugin bridge).
- [X] `/home/david/my-apps/penpot/README.md` replaces all `compose.yaml`, `http://localhost:9001`, Mailpit/`http://localhost:8025`, and SMTP references with `docker-compose.yaml`, `https://penpot.home.handy-david.dev`, lifecycle/owner scripts, and Antigravity MCP connection steps.
- [X] Neither `Agents.md` nor `README.md` contains any real secrets, passwords, or personal MCP access tokens, and neither references standalone `.agents/mcp_config.json` as supported.

## Out of Scope
- Modifying `docker-compose.yaml`, `scripts/`, or `/home/david/my-apps/antigravity-plugins/`.
- Re-documenting public internet deployment or external SMTP relays beyond a brief pointer to Penpot's official configuration docs.

## Implementation Plan
- [X] 1. Red (precondition): Confirm `Agents.md` does not exist and `README.md` still references `localhost:9001` and Mailpit (`localhost:8025`)
- [X] 2. Fix/Implement: Create `/home/david/my-apps/penpot/Agents.md` matching sibling homelab conventions (`local-ai/Agents.md`, `storage/Agents.md`)
  - Cover role & purpose, `docker-compose.yaml` network/Traefik architecture, persistent volumes, SMTP-free single-user configuration, `scripts/` lifecycle commands, and Antigravity MCP connection (shared plugin symlink, OAuth primary, machine-local `~/.gemini/config/mcp_config.json` fallback, and live canvas plugin bridge).
- [X] 3. Fix/Implement: Update `/home/david/my-apps/penpot/README.md`
  - Replace local `localhost:9001` / Mailpit instructions with homelab prerequisites (`proxy-network`, Traefik), `./scripts/start.sh`, `./scripts/create-owner.sh`, `./scripts/test.sh`, `./scripts/stop.sh`, and step-by-step Antigravity MCP setup (OAuth plugin + `userToken` fallback + live canvas bridge).
- [X] 4. Green: Verify doc accuracy with grep checks (zero stale `localhost:9001` / `localhost:8025` / `Mailpit` / `compose.yaml` without `docker-` prefix, zero secrets).

## Test Plan
- [X] `test -f Agents.md` exits `0`.
- [X] `grep -nE 'localhost:(9001|8025)|Mailpit|mailpit' README.md Agents.md` returns no matches.
- [X] `grep -nE '(^|[^-])compose\.yaml' README.md Agents.md` returns no matches (only `docker-compose.yaml`).
- [X] `grep -n 'mcp/stream' README.md Agents.md` matches in both files.

## Explore
- Current `README.md` (50 lines) documents generating `.env`, running `docker compose up -d`, visiting `http://localhost:9001`, viewing Mailpit at `http://localhost:8025`, and public deployment SMTP flags.
- No `Agents.md` currently exists in `/home/david/my-apps/penpot/`; sibling `local-ai/Agents.md` and `storage/Agents.md` establish a clean concise structure (Role & Purpose, Docker & Network Architecture, Lifecycle Scripts, Integration Notes).
- Can be drafted in parallel with Task 04 once Task 03 verifies the live stack.
