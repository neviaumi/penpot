SPEC: [../spec.md]

# Task: Implement Lifecycle and Owner-Provisioning Scripts

## Goal
Provide standalone executable POSIX shell scripts (`scripts/start.sh`, `scripts/stop.sh`, `scripts/create-owner.sh`) that manage the `docker-compose.yaml` stack lifecycle, bootstrap `.env` safely, handle network readiness with exponential backoff, and provision the single Penpot owner account without committing credentials.

## Acceptance Criteria
- [X] `scripts/start.sh`, `scripts/stop.sh`, and `scripts/create-owner.sh` exist, are executable (`chmod +x`), and pass `bash -n`.
- [X] `scripts/start.sh` defaults to `--dev` (`MODE=${1:---dev}`), accepts `--prod`, verifies Docker/Compose and external `proxy-network`, auto-generates `.env` with `umask 077` containing `EnvironmentConfig.PENPOT_SECRET_KEY` and `EnvironmentConfig.PENPOT_DATABASE_PASSWORD` (per [data-model.md](../data-model.md)) only if `.env` does not exist, runs `docker compose -f docker-compose.yaml up -d --remove-orphans`, and waits for `https://penpot.home.handy-david.dev` readiness with exponential backoff (max 8 retries, 60s cap, explicit user-facing network error on exhaustion).
- [X] `scripts/stop.sh` runs `docker compose -f docker-compose.yaml down` without `-v`, preserving `ComposeStack.Persistent Volumes` per [data-model.md](../data-model.md).
- [X] `scripts/create-owner.sh --email <email> --fullname <name>` validates `OwnerProfile.email`, `OwnerProfile.fullname`, and `OwnerProfile.password` (read from `PENPOT_OWNER_PASSWORD` or hidden interactive prompt; never logged or committed) against [data-model.md](../data-model.md), and invokes `docker compose -f docker-compose.yaml exec` `python3 manage.py create-profile` in `penpot-backend`.
- [X] Invalid arguments (missing flags, malformed email, password < 8 chars) fail fast with non-zero exit code and clear stderr messages.

## Out of Scope
- Starting the live stack or creating an actual user account in PostgreSQL (covered in Task 03).
- Modifying `docker-compose.yaml` or documentation files.
- Installing any global packages or third-party CLI tools.

## Implementation Plan
- [X] 1. Red: Run negative validation expectations (`test -x scripts/start.sh`, invalid email/short password checks) to verify scripts are absent/not yet satisfying [contracts/scripts-and-plugin-cli.md](../contracts/scripts-and-plugin-cli.md)
- [X] 2. Fix/Implement: Create `scripts/start.sh`
  - Resolve repo root relative to script path; support `--dev` (default) and `--prod` modes.
  - Validate `docker`, `docker compose`, and `docker network inspect proxy-network`.
  - Generate `.env` with `umask 077` and `python3` `secrets.token_urlsafe` if `.env` is absent (never overwrite existing `.env`).
  - Run `docker compose -f docker-compose.yaml up -d --remove-orphans` (removing any orphaned `penpot-mailpit` container).
  - Poll `https://penpot.home.handy-david.dev/` with normal TLS verification and exponential backoff (up to 8 retries, wait cap 60s); print a clear user-facing network error if retries are exhausted.
- [X] 3. Fix/Implement: Create `scripts/stop.sh`
  - Resolve repo root and run `docker compose -f docker-compose.yaml down` (no `-v`).
- [X] 4. Fix/Implement: Create `scripts/create-owner.sh`
  - Parse `--email <email>` and `--fullname <name>` flags; reject missing/unknown args.
  - Validate email format (`^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$`) and non-empty fullname.
  - Read password from `PENPOT_OWNER_PASSWORD` or hidden `stty -echo` prompt; validate length >= 8 without echoing the value.
  - Execute `docker compose -f docker-compose.yaml exec -T penpot-backend python3 manage.py create-profile -e ... -p ... -n ...` (or check exact `manage.py create-profile` flags before calling, handling interactive vs non-interactive gracefully).
- [X] 5. Green: Run `chmod +x`, `bash -n`, and negative CLI input tests to verify fast failure on bad email, short password, and unknown mode.

## Test Plan
- [X] `bash -n scripts/start.sh scripts/stop.sh scripts/create-owner.sh` exits `0`.
- [X] `test -x scripts/start.sh && test -x scripts/stop.sh && test -x scripts/create-owner.sh` exits `0`.
- [X] `./scripts/create-owner.sh --email invalid --fullname Owner` exits non-zero.
- [X] `PENPOT_OWNER_PASSWORD=short ./scripts/create-owner.sh --email penpot@fakemail.com --fullname Owner` exits non-zero.
- [X] `./scripts/start.sh --invalid` exits non-zero.

## Explore
- Constitution Principle IV requires `scripts/start.sh` to default to `--dev` (`MODE=${1:---dev}`) and accept `--prod`.
- Constitution Principle VII requires 8-retry exponential backoff capped at 60 seconds with explicit user-facing network error messaging.
- Note: Verify `manage.py create-profile --help` inside `penpotapp/backend:2.18` during Task 03 live execution in case flag names differ (`-e`/`-p`/`-n` vs `--email`/`--password`/`--fullname`).
- Can run in parallel with Task 01 since it writes new files under `scripts/` without editing `docker-compose.yaml`.
