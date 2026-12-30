# Specification: Homelab Proxy Access, MCP Connectivity, and SMTP-Free Operation

## Goals
Expose the self-hosted Penpot design workspace through the homelab's shared secure gateway at `https://penpot.home.handy-david.dev`, remove the unnecessary email delivery infrastructure for personal/homelab operation, and enable authenticated Antigravity integration with Penpot's built-in MCP capabilities.

Specifically, this feature solves three user needs:
- **Trusted HTTPS Homelab Access**: Replace unencrypted local-only access with the standard homelab domain (`https://penpot.home.handy-david.dev`) so browsers maintain secure sessions and all homelab services follow a single consistent entry point.
- **SMTP-Free Operation**: Eliminate the requirement for an outbound email server or local email-capture utility so the workspace runs with fewer background services while supporting manual single-user account provisioning, immediate sign-in, and account management.
- **Antigravity MCP Connectivity**: Make Penpot's built-in MCP endpoint reachable over the same trusted HTTPS domain and document a repeatable, secret-free setup so Antigravity can inspect and interact with Penpot design files on behalf of an authenticated user.

## Clarifications

### Session 2026-12-28
- Q: How should Antigravity's connection to Penpot's MCP server be set up as part of this feature? → A: Configure Penpot's HTTPS MCP endpoint, verify it live with local Antigravity configuration, add a reusable plugin in `/home/david/my-apps/antigravity-plugins` if required (without embedded secrets), and document the repeatable connection steps in both user documentation and project agent guidance (`Agents.md`).
- Q: How should new user registration work on `https://penpot.home.handy-david.dev` once email verification and SMTP are disabled? → A: Option B — disable public self-registration by default (single-user instance) and provision the owner account manually via administrator CLI or console.
- Q: Which authentication method should Penpot's MCP server support for connecting Antigravity at `https://penpot.home.handy-david.dev/mcp/stream`? → A: Option A — support both HTTPS OAuth sign-in (primary flow) and personal MCP access keys (fallback), as Penpot's containerized MCP service requires authenticated user context.
- Q: Should direct localhost web access (`http://localhost:9001`) be completely removed once `https://penpot.home.handy-david.dev` is active? → A: Option A — remove direct localhost port binding completely so all traffic enters through the HTTPS reverse proxy (`https://penpot.home.handy-david.dev`).

## Acceptance Criteria (AC)
- [ ] Navigating to `https://penpot.home.handy-david.dev` in a browser loads the Penpot application over trusted HTTPS within 3 seconds under normal homelab conditions, and user sessions use secure cookies without mixed-content or certificate warnings.
- [ ] Direct unencrypted localhost web access and the local email-capture web interface are no longer exposed or required to access and operate Penpot, while internal application, database, cache, and exporter services remain unreachable from outside the stack.
- [ ] Outbound email delivery and the local email-capture service are disabled and removed from the running deployment; service startup reports all required services healthy with zero running email-capture processes and zero email-connectivity errors blocking normal operation.
- [ ] Public self-registration is disabled at `https://penpot.home.handy-david.dev`; the owner account can be provisioned manually via administrator CLI or console without any email server configured and can sign in immediately without email verification.
- [ ] Penpot's remote MCP endpoint is reachable at `https://penpot.home.handy-david.dev/mcp/stream` over trusted HTTPS, supports both interactive HTTPS OAuth sign-in (primary flow) and personal MCP access keys (fallback), and rejects unauthenticated or invalid-credential requests without exposing user or design data.
- [ ] An authenticated Antigravity session connected to `https://penpot.home.handy-david.dev/mcp/stream` discovers Penpot's available MCP tools and successfully completes at least one read or inspection action against the running self-hosted instance.
- [ ] User documentation and project agent guidance (`Agents.md`) both provide clear, repeatable instructions for enabling MCP in Penpot account settings and connecting Antigravity (via a reusable workspace plugin when appropriate or local Antigravity configuration) using either interactive sign-in or a personal access key, while keeping personal tokens and passwords out of version control.
- [ ] The automated verification workflow confirms the running deployment serves the main application over HTTPS, rejects unauthorized MCP access, runs without the email-capture service, and leaves all required services healthy.

## Out of Scope
- Exposing Penpot to the public internet outside the homelab domain or configuring production external email delivery (SMTP).
- Migrating Penpot's database or uploaded design asset storage to separate shared workspace infrastructure services.
- Building custom MCP tools beyond the capabilities already provided by Penpot's built-in MCP server.
- Committing personal MCP access keys, user credentials, or machine-local Antigravity settings into the repository.

## Edge Cases
- **Gateway or DNS Unavailable**: If the shared homelab reverse proxy or `penpot.home.handy-david.dev` domain resolution is unavailable, requests fail clearly with a connectivity error rather than silently falling back to unencrypted local access.
- **Email-Dependent Flows While SMTP Is Disabled**: Password recovery requests or invitations for users without an existing account do not crash the application or stall startup; account management falls back to administrator actions or server-side diagnostics.
- **Unauthenticated or Expired MCP Credentials**: Requests to the MCP endpoint missing valid authorization, or presenting a revoked or expired token, are rejected cleanly without exposing workspace data or leaking internal errors.
- **Certificate Trust**: Browsers and Antigravity clients validate the homelab gateway's trusted HTTPS certificate directly without requiring users to disable certificate verification.
- **Live Canvas Requirement for Interactive Editing**: Any MCP actions that operate on an active design canvas clearly communicate when the user must have a Penpot design file open and bridged via the Penpot MCP plugin.

## Assumptions
- The shared homelab reverse proxy is already operational and issues trusted HTTPS certificates for `*.home.handy-david.dev`.
- This Penpot instance serves a single personal/homelab owner whose account is provisioned manually via administrator tools (with public self-registration disabled and email verification bypassed), using an email-formatted login identifier and a password meeting Penpot's minimum length requirement.
- Antigravity supports connecting directly to remote HTTP-based MCP endpoints without needing a separate legacy bridge process.
- Users store personal MCP authorization tokens exclusively in their local Antigravity configuration and never inside this project repository.
