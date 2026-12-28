# Self-hosted Penpot

This repository runs Penpot with Docker Compose. Install Docker and the Docker
Compose plugin first.

## Start locally

Create a local `.env` file with unique credentials (keep it private and retain
it for future restarts and backups):

```sh
umask 077
python3 -c 'import secrets; print("PENPOT_SECRET_KEY=" + secrets.token_urlsafe(64) + "\nPENPOT_DATABASE_PASSWORD=" + secrets.token_urlsafe(32))' > .env
docker compose up -d
```

Open http://localhost:9001. For local testing, email is captured by Mailpit at
http://localhost:8025 and is not delivered externally. Check the services with
`docker compose ps` and stop them with `docker compose down`.

The database and uploaded assets are stored in Docker volumes. Back up both
volumes and the `.env` file; `docker compose down -v` deletes the volumes.
Changing `PENPOT_DATABASE_PASSWORD` in `.env` does not change the password in an
existing PostgreSQL volume.

## Public deployment

The defaults are intended **only for local use**: email verification and secure
session cookies are disabled, and Mailpit is not a real mail server. Before
making Penpot accessible to others, configure HTTPS with a reverse proxy,
configure a real SMTP server, and set these values in `.env`:

```dotenv
PENPOT_PUBLIC_URI=https://penpot.example.com
PENPOT_FLAGS=enable-smtp enable-prepl-server enable-mcp enable-admin-console
PENPOT_SMTP_HOST=your-smtp-host
PENPOT_SMTP_PORT=587
PENPOT_SMTP_USERNAME=your-smtp-user
PENPOT_SMTP_PASSWORD=your-smtp-password
PENPOT_SMTP_TLS=true
PENPOT_SMTP_SSL=false
PENPOT_SMTP_DEFAULT_FROM=penpot@example.com
PENPOT_SMTP_DEFAULT_REPLY_TO=penpot@example.com
```

Keep the frontend bound to localhost when the reverse proxy runs on the same
host. See the [official Docker guide](https://help.penpot.app/technical-guide/getting-started/docker/)
for proxy configuration, upgrades, and backups, and the
[configuration reference](https://help.penpot.app/technical-guide/configuration/)
for other settings.
