SPEC: [../spec.md]

# Task: Start Live Stack, Provision Owner Account & Verify Green

## Goal
Start the reconfigured `docker-compose.yaml` stack through `./scripts/start.sh`, remove any orphaned Mailpit container, verify every contract in `./scripts/test.sh` passes Green against live `https://penpot.home.handy-david.dev`, and provision the single owner account without committing credentials.

## Acceptance Criteria
- [X] `./scripts/start.sh` completes cleanly with all 7 services in `ComposeStack.Service` (per [data-model.md](../data-model.md)) running (`penpot-postgres` and `penpot-valkey` healthy) and zero `penpot-mailpit` containers present.
- [X] `./scripts/test.sh` exits `0` (Green) confirming static rules, network isolation, closed localhost ports (`9001`, `8025`), trusted HTTPS `200 OK` within 3 seconds, secure cookies, disabled self-registration, and unauthenticated `/mcp/stream` rejection.
- [X] Single owner profile (`OwnerProfile.email`, `OwnerProfile.fullname`, `OwnerProfile.password` per [data-model.md](../data-model.md)) is provisioned via `./scripts/create-owner.sh` (credentials never stored in git) and signs in successfully at `https://penpot.home.handy-david.dev` without email verification.

## Out of Scope
- Configuring the Antigravity `penpot` plugin or calling MCP tools from Antigravity (covered in Task 04).
- Writing `Agents.md` or updating `README.md` (covered in Task 05).
- Committing `.env`, passwords, or tokens.

## Implementation Plan
- [X] 1. Verify prerequisites (`docker`, `proxy-network`, and running homelab Traefik reverse proxy)
  - Confirm `docker network inspect proxy-network` succeeds and check whether `.env` already exists (preserving existing database/secret keys if present).
- [X] 2. Start stack via `./scripts/start.sh`
  - Inspect `docker compose -f docker-compose.yaml ps` and verify zero `penpot-mailpit` containers remain.
- [X] 3. Check `manage.py create-profile --help` inside `penpot-backend`
  - Confirm exact CLI flags match `scripts/create-owner.sh` (adjust `scripts/create-owner.sh` only if upstream flags differ).
- [X] 4. Green: Run `./scripts/test.sh` and confirm every check passes
  - Capture exact command output proving HTTPS `200 OK` (< 3s), valid TLS, closed ports `9001` & `8025`, zero Mailpit, registration disabled, and unauthenticated `/mcp/stream` rejection.
- [X] 5. Provision owner account via `./scripts/create-owner.sh`
  - Confirm login works immediately via Penpot API/browser at `https://penpot.home.handy-david.dev` with `Secure` session cookie and zero email verification required (asking the user for their preferred email/password if not supplied, or keeping user-entered credentials out of git/logs).

## Test Plan
- [X] `docker compose -f docker-compose.yaml ps` shows 7 running services (`penpot-postgres` and `penpot-valkey` healthy), zero `penpot-mailpit`.
- [X] `./scripts/test.sh` exits `0`.
- [X] `curl -fsSI https://penpot.home.handy-david.dev/` succeeds with valid TLS (no `-k`) and `200 OK`.
- [X] `curl -sS -o /dev/null -w '%{http_code}\n' -X POST https://penpot.home.handy-david.dev/mcp/stream -H 'Content-Type: application/json' -d '{}'` returns `401`/`403` (rejected cleanly).

## Explore
- `penpot-postgres` and `penpot-valkey` define healthchecks in `docker-compose.yaml`; `penpot-backend` and `penpot-admin-console` wait on `service_healthy`.
- If `.env` already existed from a prior run, `scripts/start.sh` MUST preserve it so `PENPOT_DATABASE_PASSWORD` stays aligned with any existing `penpot_postgres` volume.
- Note: Interactive sign-in in browser uses `https://penpot.home.handy-david.dev`; remind the user that creating an owner profile via `manage.py create-profile` requires an email-formatted identifier and >= 8-char password.
