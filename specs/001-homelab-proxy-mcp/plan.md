# Implementation Plan: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

**Branch**: `001-homelab-proxy-mcp` | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-homelab-proxy-mcp/spec.md`

## Summary

Expose self-hosted Penpot 2.18 exclusively via the shared homelab Traefik reverse proxy at `https://penpot.home.handy-david.dev` (retiring localhost ports `9001` and `8025`), remove SMTP/Mailpit and public self-registration for single-owner operation, wire `penpot-mcp` for HTTPS OAuth (`PENPOT_MCP_AUTH_URI`) with personal `userToken` fallback, package a secret-free Antigravity `penpot` plugin in `/home/david/my-apps/antigravity-plugins`, and add lifecycle/TDD verification scripts plus `Agents.md` and `README.md` documentation.

Design artifacts:
- Phase 0 Research: [research.md](./research.md)
- Phase 1 Data & Config Model: [data-model.md](./data-model.md)
- Phase 1 Endpoint Contracts: [contracts/http-and-mcp-endpoints.md](./contracts/http-and-mcp-endpoints.md)
- Phase 1 Script & Plugin Contracts: [contracts/scripts-and-plugin-cli.md](./contracts/scripts-and-plugin-cli.md)
- Phase 1 Validation Guide: [quickstart.md](./quickstart.md)

## Technical Context

- **Runtime**: Docker Compose deploying official upstream Penpot 2.18 images (`frontend`, `backend`, `admin-console`, `mcp`, `exporter`), `postgres:15`, and `valkey/valkey:8.1`.
- **Reverse Proxy**: Shared Traefik instance on external `proxy-network` (`websecure` entrypoint, `tls=true`, `Host(\`penpot.home.handy-david.dev\`)`, `traefik.docker.network=proxy-network`, backend port `8080`).
- **Scripting & Verification**: Standalone POSIX shell scripts (`scripts/start.sh`, `scripts/stop.sh`, `scripts/create-owner.sh`, `scripts/test.sh`) using host `docker`, `curl`, and Python 3 stdlib (zero global installs).
- **Antigravity Integration**: Reusable secret-free plugin at `/home/david/my-apps/antigravity-plugins/plugins/penpot/` symlinked to `~/.gemini/config/plugins/penpot`, using top-level `"mcpServers"` and Streamable HTTP `"url"`.
- **Constraints**: No hardcoded credentials or personal MCP keys in git; preserve existing `penpot_postgres` and `penpot_assets` volumes; zero `penpot-mailpit` service or `PENPOT_SMTP_*` vars; closed host ports `9001` and `8025`.

## Constitution Check

### Pre-Design & Post-Design Evaluation

| Principle | Status | Notes |
|-----------|--------|-------|
| I. Project-Scoped Specifications | PASS | All artifacts reside under `specs/001-homelab-proxy-mcp/`. |
| II. Shared Infrastructure Helpers Reuse | PASS (Justified Scope) | Reuses `reverse-proxy` (Traefik on `proxy-network`) and `antigravity-plugins` (`plugins/penpot`). Penpot keeps its own bundled `postgres:15` and filesystem asset volume as explicitly declared Out of Scope in `spec.md`. |
| III. Component Isolation & Containerization | PASS (Justified Upstream Images) | Uses upstream prebuilt Penpot images orchestrated via `docker-compose.yaml` (renamed from `compose.yaml`) with no custom source builds or cross-project imports. Internal services stay isolated on `penpot` bridge network. |
| IV. Script-Driven Lifecycle Management | PASS | Adds executable `scripts/start.sh` (default `--dev`, supports `--prod`), `scripts/stop.sh`, `scripts/create-owner.sh`, and `scripts/test.sh`. |
| V. Spec-Driven Approval Gate | PASS | Planning only; no source or infra files modified until `/speckit-implement` passes `speckit.mwos.confirm-plan`. |
| VI. Self-Managed Scripting & Dependency Isolation | PASS | Uses POSIX shell + existing host binaries (`docker`, `curl`, `python3` stdlib); zero global installs. |
| VII. Network Request Resilience & Backoff | PASS | `scripts/start.sh` and `scripts/test.sh` retry outbound HTTPS checks with exponential backoff (max 8 attempts, 60s cap) and emit clear user-facing network error messages on failure. |
| VIII. TDD (Red-Fix-Green) & Minimal Mocking | PASS | Milestone 1 authors `scripts/test.sh` and verifies the Red state against the current `compose.yaml` before changing configuration; all tests exercise the real Docker stack and live HTTPS endpoints with zero mocks. |

**Gate Result**: PASS (zero unjustified violations; post-design review confirms all 8 principles satisfied).

## Development Plan

- [ ] 1. Create automated verification suite (`scripts/test.sh`) and confirm initial Red state
  - Implement static `docker-compose.yaml` assertions (including verifying `docker-compose.yaml` exists and `compose.yaml` is absent), container health/isolation checks, closed localhost port checks (`9001`, `8025`), HTTPS readiness check with 8-retry / 60s-cap exponential backoff, unauthenticated `/mcp/stream` rejection check, and optional `PENPOT_MCP_USER_TOKEN` smoke test per [contracts/scripts-and-plugin-cli.md](./contracts/scripts-and-plugin-cli.md).
  - Run `./scripts/test.sh` before renaming/modifying `compose.yaml` to verify the expected Red failure state.
- [ ] 2. Rename `compose.yaml` to `docker-compose.yaml` and reconfigure for Traefik HTTPS proxy, SMTP/Mailpit removal, single-user access, and MCP OAuth/backend wiring
  - Rename `compose.yaml` to `docker-compose.yaml` via `git mv compose.yaml docker-compose.yaml` so there is a single canonical Compose file.
  - Remove `penpot-mailpit`, all `PENPOT_SMTP_*` variables, and published `ports:` mappings (`9001`, `8025`).
  - Add internal `penpot` bridge network and external `proxy-network` (attached exclusively to `penpot-frontend` with Traefik labels including `traefik.docker.network=proxy-network` and port `8080`).
  - Update `PENPOT_PUBLIC_URI`, `PENPOT_FLAGS` (`disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console`, removing `disable-secure-session-cookies` and `enable-smtp`), and add `PENPOT_MCP_AUTH_URI` and `PENPOT_MCP_BACKEND_URI` (plus `depends_on: [penpot-backend]`) on `penpot-mcp`.
- [ ] 3. Implement lifecycle and owner-provisioning scripts (`scripts/start.sh`, `scripts/stop.sh`, `scripts/create-owner.sh`)
  - `scripts/start.sh` defaults to `--dev`, supports `--prod`, bootstraps `.env` with `umask 077` if absent, verifies `proxy-network`, runs `docker compose up -d --remove-orphans`, and waits with exponential backoff (8 retries, 60s cap) for HTTPS readiness.
  - `scripts/stop.sh` runs `docker compose down` without `-v`.
  - `scripts/create-owner.sh` validates `--email` format and >= 8-char password (prompted or via `PENPOT_OWNER_PASSWORD`), then calls `manage.py create-profile` in `penpot-backend`.
- [ ] 4. Start live stack, provision owner account, and verify Green end-to-end against `https://penpot.home.handy-david.dev`
  - Run `./scripts/start.sh`, confirm `penpot-mailpit` is absent and all 7 services are running/healthy.
  - Verify `./scripts/test.sh` passes Green across static, network isolation, closed port, HTTPS TLS/cookie, registration-disabled, and unauthenticated MCP rejection checks.
  - Provision the single owner account via `./scripts/create-owner.sh` (without committing credentials) and verify sign-in works without email verification.
- [ ] 5. Configure and verify Antigravity MCP connection
  - Create secret-free `/home/david/my-apps/antigravity-plugins/plugins/penpot/` (`plugin.json` and `mcp_config.json` with `"mcpServers"` pointing to `https://penpot.home.handy-david.dev/mcp/stream`), update `antigravity-plugins/README.md` and `antigravity-plugins/changelog.md`, and symlink to `~/.gemini/config/plugins/penpot`.
  - Verify live Antigravity MCP tool discovery and at least one read/inspection action (using HTTPS OAuth as primary flow, or documenting/testing the non-committed `~/.gemini/config/mcp_config.json` `?userToken=...` fallback if interactive OAuth is unsupported in the active runtime).
- [ ] 6. Author `Agents.md` and update `README.md`
  - Create `Agents.md` documenting architecture, Traefik/network isolation, lifecycle scripts, SMTP-free single-user provisioning, and Antigravity MCP connection (plugin + `userToken` fallback + live canvas plugin bridge).
  - Update `README.md` to replace localhost/Mailpit instructions with `https://penpot.home.handy-david.dev`, script commands, owner creation, and MCP setup steps (zero secrets committed).

## Project Structure

### Source & Documentation (repository root)

```text
docker-compose.yaml
README.md
Agents.md
scripts/
├── start.sh
├── stop.sh
├── create-owner.sh
└── test.sh
specs/001-homelab-proxy-mcp/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── checklists/
│   └── requirements.md
└── contracts/
    ├── http-and-mcp-endpoints.md
    └── scripts-and-plugin-cli.md
```

### Shared Workspace Integration (`/home/david/my-apps/antigravity-plugins/`)

```text
plugins/penpot/
├── plugin.json
└── mcp_config.json
README.md          # updated with penpot plugin entry
changelog.md       # updated per antigravity-plugins/Agents.md rule
```
