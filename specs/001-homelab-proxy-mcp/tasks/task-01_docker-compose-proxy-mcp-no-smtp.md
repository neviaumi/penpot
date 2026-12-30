SPEC: [../spec.md]

# Task: Rename `compose.yaml` to `docker-compose.yaml` & Reconfigure for Proxy, MCP, and SMTP-Free Operation

## Goal
Rename `compose.yaml` back to `docker-compose.yaml` and reconfigure the Penpot stack to route exclusively over HTTPS via the shared Traefik proxy (`https://penpot.home.handy-david.dev`), remove SMTP/Mailpit and published localhost ports, enforce single-user access (`disable-registration`), and enable HTTPS OAuth + token auth on `penpot-mcp`.

## Acceptance Criteria
- [X] `docker-compose.yaml` exists and `compose.yaml` is removed via `git mv compose.yaml docker-compose.yaml`.
- [X] `docker-compose.yaml` defines the 7 services in `ComposeStack.Service`, network layout in `ComposeStack.Networks`, zero published `ComposeStack.Host Ports`, and preserves `ComposeStack.Persistent Volumes` per [data-model.md](../data-model.md) (zero `penpot-mailpit` service, zero `PENPOT_SMTP_*` vars).
- [X] `penpot-frontend` joins both internal `penpot` and external `proxy-network` with Traefik labels (`traefik.enable=true`, `traefik.docker.network=proxy-network`, `traefik.http.routers.penpot.rule=Host(\`penpot.home.handy-david.dev\`)`, `traefik.http.routers.penpot.entrypoints=websecure`, `traefik.http.routers.penpot.tls=true`, `traefik.http.services.penpot.loadbalancer.server.port=8080`).
- [X] `EnvironmentConfig.PENPOT_SECRET_KEY`, `EnvironmentConfig.PENPOT_DATABASE_PASSWORD`, `EnvironmentConfig.PENPOT_VERSION`, `EnvironmentConfig.PENPOT_PUBLIC_URI`, `EnvironmentConfig.PENPOT_FLAGS`, `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, and `EnvironmentConfig.PENPOT_MCP_BACKEND_URI` conform to [data-model.md](../data-model.md) (no `disable-secure-session-cookies`, no `enable-smtp`, includes `disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console`).
- [X] `penpot-mcp` configures `EnvironmentConfig.PENPOT_MCP_AUTH_URI`, `EnvironmentConfig.PENPOT_MCP_BACKEND_URI` (`http://penpot-backend:6060/`), and `depends_on: [penpot-backend]`, staying exclusively on the internal `penpot` network.
- [X] Static verification in `./scripts/test.sh --static-only` and `docker compose -f docker-compose.yaml config` pass Green.

## Out of Scope
- Starting the live stack or provisioning the owner account (covered in Task 03).
- Writing `scripts/start.sh`, `scripts/stop.sh`, or `scripts/create-owner.sh` (covered in Task 02).
- Modifying `/home/david/my-apps/antigravity-plugins/`, `Agents.md`, or `README.md`.

## Implementation Plan
- [X] 1. Red (precondition): Confirm `./scripts/test.sh --static-only` currently fails because `compose.yaml` exists and `docker-compose.yaml` does not
- [X] 2. Fix/Implement: Rename `compose.yaml` to `docker-compose.yaml` using `git mv compose.yaml docker-compose.yaml`
- [X] 3. Fix/Implement: Update `docker-compose.yaml` per [research.md](../research.md) and [data-model.md](../data-model.md)
  - Remove `penpot-mailpit` service, all `PENPOT_SMTP_*` variables on `penpot-backend`, and `ports:` from `penpot-frontend`.
  - Add top-level `networks:` defining internal `penpot` bridge and external `proxy-network`.
  - Attach only `penpot-frontend` to `[penpot, proxy-network]` with Traefik labels including `traefik.docker.network=proxy-network` and `loadbalancer.server.port=8080`.
  - Attach all other 6 services exclusively to `[penpot]`.
  - Update `x-penpot` defaults for `PENPOT_PUBLIC_URI` and `PENPOT_FLAGS` (`disable-registration disable-email-verification disable-smtp enable-login-with-password enable-prepl-server enable-mcp enable-access-tokens enable-admin-console`).
  - Add `PENPOT_MCP_AUTH_URI` (`${PENPOT_MCP_AUTH_URI:-https://penpot.home.handy-david.dev/api/mcp/oauth}`), `PENPOT_MCP_BACKEND_URI` (`http://penpot-backend:6060/`), and `depends_on: [penpot-backend]` to `penpot-mcp`.
  - Retain `penpot_postgres` and `penpot_assets` volumes unchanged.
- [X] 4. Green: Verify `docker compose -f docker-compose.yaml config` (with temporary dummy env vars) and `./scripts/test.sh --static-only` pass cleanly.

## Test Plan
- [X] `test -f docker-compose.yaml && test ! -e compose.yaml` exits `0`.
- [X] `PENPOT_SECRET_KEY=dummy-secret PENPOT_DATABASE_PASSWORD=dummy-pass ./scripts/test.sh --static-only` exits `0`.
- [X] `git status --short` shows `compose.yaml` renamed/deleted and `docker-compose.yaml` present.

## Explore
- Existing `compose.yaml` uses `x-penpot`, `x-secret`, and `x-database` YAML anchors and pins `penpotapp/*:${PENPOT_VERSION:-2.18}`, `postgres:15`, and `valkey/valkey:8.1`.
- Setting `traefik.docker.network=proxy-network` is required because `penpot-frontend` connects to two Docker networks (`penpot` and `proxy-network`); omitting it can cause Traefik HTTP 504 errors.
- Penpot 2.18's `penpotapp/frontend` container listens on port `8080`.
- Docker Compose gives `compose.yaml` precedence over `docker-compose.yaml` if both exist, so `git mv` ensures only `docker-compose.yaml` remains.
