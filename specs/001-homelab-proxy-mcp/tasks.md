# Tasks: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

**Input**: Design documents from `/specs/001-homelab-proxy-mcp/`
**Prerequisites**: plan.md (required), spec.md (required), research.md, data-model.md, contracts/, quickstart.md
**Organization**: Multi-task backlog linking to individual atomic task documents in `tasks/` for detailed exploration, separated by horizontal dividers (`---`).

## Dependencies & Execution Strategy

- **Execution Order**: `Task 00` (Red baseline) → `Task 01` (`docker-compose.yaml`) & `Task 02` (lifecycle/owner scripts, parallelizable with `Task 01`) → `Task 03` (live stack & owner Green verification) → `Task 04` (Antigravity `penpot` plugin & live MCP verification) & `Task 05` (`Agents.md` + `README.md`, parallelizable with `Task 04`).
- **Parallel Opportunities**: `Task 01` and `Task 02` touch disjoint files (`docker-compose.yaml` vs `scripts/{start,stop,create-owner}.sh`). `Task 04` and `Task 05` touch disjoint files (`antigravity-plugins/` + `~/.gemini/config/` vs `Agents.md` + `README.md`).
- **MVP Scope**: `Task 00`–`Task 03` (renames `compose.yaml` → `docker-compose.yaml`, exposes `https://penpot.home.handy-david.dev` via Traefik, removes SMTP/Mailpit and localhost ports, provisions the single owner account, and passes `./scripts/test.sh`).
- **Independent Story Verification**:
  - **US1 (HTTPS Homelab Proxy & Closed Local Ports)**: Verified by `Task 03` (`./scripts/test.sh` confirms TLS `200 OK` < 3s, `Secure` cookies, closed `9001`/`8025`, and `proxy-network` isolation).
  - **US2 (SMTP-Free Single-User Operation)**: Verified by `Task 03` (zero `penpot-mailpit`, disabled self-registration, manual owner login without email verification).
  - **US3 (Antigravity MCP Connectivity)**: Verified by `Task 04` (reusable `penpot` plugin symlinked, live MCP tool discovery and one read/inspection action against `https://penpot.home.handy-david.dev/mcp/stream`).

---

# Task 00: [T001] Create Automated Verification Suite (Red Baseline)

**Details & Exploration**: [tasks/task-00_compose-test-suite.md](tasks/task-00_compose-test-suite.md)

## Goal
Implement the live, non-mocked verification script `scripts/test.sh` covering all static, runtime, network isolation, closed-port, HTTPS, and MCP auth assertions, and confirm it fails (Red state) against the current repository before modifying `compose.yaml`.

## Acceptance Criteria
- [X] `scripts/test.sh` exists, is executable (`chmod +x`), passes `bash -n scripts/test.sh`, and uses zero mocks or external package installs.
- [X] Static checks assert `docker-compose.yaml` exists and legacy `compose.yaml` is absent, plus validate `ComposeStack.Service`, `ComposeStack.Networks`, `ComposeStack.Host Ports`, `EnvironmentConfig.PENPOT_PUBLIC_URI`, `EnvironmentConfig.PENPOT_FLAGS`, `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, and `EnvironmentConfig.PENPOT_MCP_BACKEND_URI` against [data-model.md](data-model.md).
- [X] Runtime checks assert 7 running services, zero `penpot-mailpit` containers, closed `127.0.0.1:9001` / `127.0.0.1:8025`, trusted HTTPS `200 OK` (< 3s, 8-retry / 60s exponential backoff), unauthenticated `/mcp/stream` rejection, and optional `PENPOT_MCP_USER_TOKEN` smoke check.
- [X] Running `./scripts/test.sh` against the unmodified repository exits non-zero (confirmed Red baseline).

---

# Task 01: [T002] [P] [US1][US2][US3] Rename `compose.yaml` to `docker-compose.yaml` & Reconfigure Stack

**Details & Exploration**: [tasks/task-01_docker-compose-proxy-mcp-no-smtp.md](tasks/task-01_docker-compose-proxy-mcp-no-smtp.md)

## Goal
Rename `compose.yaml` back to `docker-compose.yaml` and reconfigure the Penpot stack to route exclusively over HTTPS via the shared Traefik proxy (`https://penpot.home.handy-david.dev`), remove SMTP/Mailpit and published localhost ports, enforce single-user access (`disable-registration`), and enable HTTPS OAuth + token auth on `penpot-mcp`.

## Acceptance Criteria
- [X] `docker-compose.yaml` exists and `compose.yaml` is removed via `git mv compose.yaml docker-compose.yaml`.
- [X] Defines the 7 services (`ComposeStack.Service`), network isolation (`ComposeStack.Networks`), zero host ports (`ComposeStack.Host Ports`), and retains `ComposeStack.Persistent Volumes` per [data-model.md](data-model.md) (no `penpot-mailpit`, no `PENPOT_SMTP_*`).
- [X] `penpot-frontend` joins `penpot` and external `proxy-network` with Traefik labels (`traefik.docker.network=proxy-network`, `websecure`, `tls=true`, port `8080`).
- [X] Configures `EnvironmentConfig.PENPOT_SECRET_KEY`, `EnvironmentConfig.PENPOT_DATABASE_PASSWORD`, `EnvironmentConfig.PENPOT_VERSION`, `EnvironmentConfig.PENPOT_PUBLIC_URI`, `EnvironmentConfig.PENPOT_FLAGS`, `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, and `EnvironmentConfig.PENPOT_MCP_BACKEND_URI` per [data-model.md](data-model.md), plus `depends_on: [penpot-backend]` on `penpot-mcp`.
- [X] Static verification in `./scripts/test.sh --static-only` passes Green.

---

# Task 02: [T003] [P] [US1][US2] Implement Lifecycle and Owner-Provisioning Scripts

**Details & Exploration**: [tasks/task-02_lifecycle-and-owner-scripts.md](tasks/task-02_lifecycle-and-owner-scripts.md)

## Goal
Provide standalone executable POSIX shell scripts (`scripts/start.sh`, `scripts/stop.sh`, `scripts/create-owner.sh`) that manage the `docker-compose.yaml` stack lifecycle, bootstrap `.env` safely, handle network readiness with exponential backoff, and provision the single Penpot owner account without committing credentials.

## Acceptance Criteria
- [X] `scripts/start.sh`, `scripts/stop.sh`, and `scripts/create-owner.sh` exist, are executable, and pass `bash -n`.
- [X] `scripts/start.sh` defaults to `--dev`, accepts `--prod`, checks `proxy-network`, bootstraps `.env` (`umask 077`, `EnvironmentConfig.PENPOT_SECRET_KEY`, `EnvironmentConfig.PENPOT_DATABASE_PASSWORD`), runs `docker compose -f docker-compose.yaml up -d --remove-orphans`, and waits with 8-retry / 60s exponential backoff for HTTPS readiness.
- [X] `scripts/stop.sh` stops the stack without `-v`, preserving `ComposeStack.Persistent Volumes`.
- [X] `scripts/create-owner.sh` validates `OwnerProfile.email`, `OwnerProfile.fullname`, and `OwnerProfile.password` per [data-model.md](data-model.md) and calls `manage.py create-profile` in `penpot-backend` with zero hardcoded secrets.

---

# Task 03: [T004] [US1][US2] Start Live Stack, Provision Owner Account & Verify Green

**Details & Exploration**: [tasks/task-03_live-stack-and-owner-verification.md](tasks/task-03_live-stack-and-owner-verification.md)

## Goal
Start the reconfigured `docker-compose.yaml` stack through `./scripts/start.sh`, remove any orphaned Mailpit container, verify every contract in `./scripts/test.sh` passes Green against live `https://penpot.home.handy-david.dev`, and provision the single owner account without committing credentials.

## Acceptance Criteria
- [X] `./scripts/start.sh` leaves all 7 services (`ComposeStack.Service`) running (`penpot-postgres` and `penpot-valkey` healthy) with zero `penpot-mailpit` containers.
- [X] `./scripts/test.sh` exits `0` (Green) against live `https://penpot.home.handy-david.dev`.
- [X] Single owner profile (`OwnerProfile.email`, `OwnerProfile.fullname`, `OwnerProfile.password`) is provisioned via `./scripts/create-owner.sh` and signs in without email verification.

---

# Task 04: [T005] [P] [US3] Create Antigravity Penpot MCP Plugin & Verify Live Integration

**Details & Exploration**: [tasks/task-04_antigravity-mcp-plugin-and-verification.md](tasks/task-04_antigravity-mcp-plugin-and-verification.md)

## Goal
Create the secret-free reusable `penpot` plugin in `/home/david/my-apps/antigravity-plugins/plugins/penpot/`, symlink it into `~/.gemini/config/plugins/penpot`, document the plugin change in `antigravity-plugins`, and verify Antigravity connects to `https://penpot.home.handy-david.dev/mcp/stream`, discovers Penpot's MCP tools, and executes at least one read/inspection action.

## Acceptance Criteria
- [X] `plugins/penpot/plugin.json` and `plugins/penpot/mcp_config.json` (using `"mcpServers"`, zero secrets) exist in `/home/david/my-apps/antigravity-plugins/` matching `McpConnectionProfile.serverName`, `McpConnectionProfile.transport`, `McpConnectionProfile.endpoint`, `McpConnectionProfile.authMode`, and `McpConnectionProfile.canvasBridge` per [data-model.md](data-model.md).
- [X] `/home/david/my-apps/antigravity-plugins/README.md` and `changelog.md` are updated per `antigravity-plugins/Agents.md`.
- [X] `~/.gemini/config/plugins/penpot` is symlinked to `/home/david/my-apps/antigravity-plugins/plugins/penpot`.
- [X] Live Antigravity MCP tool discovery and at least one read/inspection action succeed via OAuth or non-committed `~/.gemini/config/mcp_config.json` `?userToken=...` fallback.

---

# Task 05: [T006] [P] Author `Agents.md` and Update `README.md`

**Details & Exploration**: [tasks/task-05_agents-and-readme-docs.md](tasks/task-05_agents-and-readme-docs.md)

## Goal
Create project-level agent guidance (`Agents.md`) and update user-facing documentation (`README.md`) to accurately reflect `docker-compose.yaml`, `https://penpot.home.handy-david.dev`, SMTP-free single-user operation, lifecycle scripts, and secret-free Antigravity MCP setup instructions.

## Acceptance Criteria
- [X] `/home/david/my-apps/penpot/Agents.md` documents architecture (`docker-compose.yaml`), Traefik/`proxy-network` isolation, `scripts/` commands, SMTP-free single-user provisioning, and Antigravity MCP connection steps.
- [X] `/home/david/my-apps/penpot/README.md` replaces all `compose.yaml`, `localhost:9001`, and Mailpit/`localhost:8025` instructions with `docker-compose.yaml`, `https://penpot.home.handy-david.dev`, lifecycle/owner scripts, and Antigravity MCP setup steps.
- [X] Zero real credentials, personal tokens, or references to standalone `.agents/mcp_config.json` appear in either file.
