SPEC: [../spec.md]

# Task: Create Automated Verification Suite (Red Baseline)

## Goal
Implement the live, non-mocked verification script `scripts/test.sh` covering all static, runtime, network isolation, closed-port, HTTPS, and MCP auth assertions, and confirm it fails (Red state) against the current repository before modifying `compose.yaml`.

## Acceptance Criteria
- [X] `scripts/test.sh` exists, is executable (`chmod +x`), passes `bash -n scripts/test.sh`, and uses zero mocks or external package installs.
- [X] Static checks assert `docker-compose.yaml` exists and legacy `compose.yaml` is absent, plus validate `ComposeStack.Service`, `ComposeStack.Networks`, `ComposeStack.Host Ports`, `EnvironmentConfig.PENPOT_PUBLIC_URI`, `EnvironmentConfig.PENPOT_FLAGS`, `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, and `EnvironmentConfig.PENPOT_MCP_BACKEND_URI` against [data-model.md](../data-model.md) and [contracts/scripts-and-plugin-cli.md](../contracts/scripts-and-plugin-cli.md).
- [X] Runtime checks assert the 7 required services are running (`penpot-postgres` and `penpot-valkey` healthy), zero `penpot-mailpit` containers are running, and `127.0.0.1:9001` / `127.0.0.1:8025` refuse TCP connections per [contracts/http-and-mcp-endpoints.md](../contracts/http-and-mcp-endpoints.md).
- [X] HTTPS and MCP checks use normal TLS verification with exponential backoff (maximum 8 retries, 60s wait cap, clear user-facing network error on exhaustion), confirm `https://penpot.home.handy-david.dev/` returns `200` within 3 seconds, verify unauthenticated `POST https://penpot.home.handy-david.dev/mcp/stream` is rejected cleanly, and run an authenticated `initialize` + `tools/list` smoke check when `PENPOT_MCP_USER_TOKEN` is set.
- [X] Running `./scripts/test.sh` against the unmodified repository exits non-zero (confirmed Red baseline).

## Out of Scope
- Renaming or editing `compose.yaml`.
- Creating `scripts/start.sh`, `scripts/stop.sh`, or `scripts/create-owner.sh`.
- Modifying `/home/david/my-apps/antigravity-plugins/`, `Agents.md`, or `README.md`.

## Implementation Plan
- [X] 1. Red: Author `scripts/test.sh` with all contract assertions from [contracts/scripts-and-plugin-cli.md](../contracts/scripts-and-plugin-cli.md) and [contracts/http-and-mcp-endpoints.md](../contracts/http-and-mcp-endpoints.md)
  - Resolve repo root relative to the script path and use POSIX/Bash + host `docker`, `curl`, and `python3` stdlib only.
  - Validate static Compose rules (`docker-compose.yaml` present, `compose.yaml` absent, `docker compose -f docker-compose.yaml config --format json` parsed via `python3` for `ComposeStack.Service`, `ComposeStack.Networks`, `ComposeStack.Host Ports`, `EnvironmentConfig.PENPOT_PUBLIC_URI`, `EnvironmentConfig.PENPOT_FLAGS`, `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, `EnvironmentConfig.PENPOT_MCP_BACKEND_URI`, and zero `PENPOT_SMTP_*`).
  - Add `--static-only` flag (optional helper for Task 01 quick checks) while defaulting to running the full suite.
  - Implement runtime container checks, negative localhost port checks (`9001`, `8025`), HTTPS readiness check with 8-retry / 60s-cap exponential backoff, registration-disabled check, unauthenticated `/mcp/stream` rejection check, and optional `PENPOT_MCP_USER_TOKEN` MCP smoke test.
- [X] 2. Make executable and syntax-check
  - Run `chmod +x scripts/test.sh && bash -n scripts/test.sh`.
- [X] 3. Confirm Red baseline
  - Execute `./scripts/test.sh` against the current repo state and record the expected failures (missing `docker-compose.yaml`, `compose.yaml` still present, `penpot-mailpit` present, ports `9001`/`8025` defined, `enable-smtp` / `disable-secure-session-cookies` active, missing `PENPOT_MCP_AUTH_URI`).

## Test Plan
- [X] `bash -n scripts/test.sh` exits `0`.
- [X] `test -x scripts/test.sh` exits `0`.
- [X] `./scripts/test.sh` exits non-zero on the unmodified repository with clear per-check failure messages (Red state confirmed).

## Explore
- Current repository root contains `compose.yaml` (122 lines), `README.md` (50 lines), `.gitignore`, `.agents/`, `.specify/`, and `specs/`. No `scripts/` directory exists yet.
- Existing `compose.yaml` publishes `127.0.0.1:9001:8080` (`penpot-frontend`) and `127.0.0.1:8025:8025` (`penpot-mailpit`), sets `PENPOT_PUBLIC_URI` default to `http://localhost:9001`, includes `enable-smtp` and `disable-secure-session-cookies` in `PENPOT_FLAGS`, omits `disable-registration` and `enable-access-tokens`, and lacks `proxy-network`, Traefik labels, and `PENPOT_MCP_AUTH_URI` / `PENPOT_MCP_BACKEND_URI`.
- Sibling homelab stacks (`local-ai/compose.yaml`, `storage/docker-compose.yml`) verify Traefik routes via external `proxy-network` using `websecure` and `tls=true`.
