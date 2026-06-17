# Repository Guidelines

## Project Structure & Module Organization

This repository defines a Docker-based nginx reverse proxy with Certbot certificate management.

- `docker-compose.yml` declares the `nginx` and `certbot` services, published ports, external network, and shared volumes.
- `nginx/default.conf` contains the virtual host configuration for `paulobenatto.dev.br`, HTTPS redirection, static/media routes, and proxying to `django:8000`.
- `renew-certs.sh` renews Let's Encrypt certificates and restarts nginx.
- `certbot/` is created at runtime and stores challenge files and certificate data; do not commit generated certificate material.

## Build, Test, and Development Commands

- `docker compose up -d nginx` starts the reverse proxy in the background.
- `docker compose run --rm certbot` requests or renews certificates using the command defined in `docker-compose.yml`.
- `docker compose restart nginx` reloads nginx after certificate or configuration changes.
- `docker compose exec nginx nginx -t` validates nginx configuration syntax inside the running container.
- `./renew-certs.sh` runs the renewal workflow used for scheduled maintenance.

Before starting services, ensure the external Docker network `proxy_network` and external volumes `portfolio_app_static_data` and `portfolio_app_media_data` exist.

## Coding Style & Naming Conventions

Use two-space indentation in YAML and four-space indentation in nginx configuration blocks. Keep service, network, and volume names lowercase with underscores, matching the existing Compose file. Prefer explicit paths and domain names over hidden defaults. Shell scripts should use Bash with `set -euo pipefail`, quote variable expansions, and keep operational comments brief.

## Testing Guidelines

There is no automated test suite. Validate changes operationally with `docker compose config` for Compose syntax and `docker compose exec nginx nginx -t` for nginx syntax. For routing changes, verify HTTP-to-HTTPS redirects, ACME challenge paths under `/.well-known/acme-challenge/`, static/media paths, and proxy forwarding to the Django upstream.

## Commit & Pull Request Guidelines

Recent history uses short Conventional Commit-style prefixes such as `feat:`, `fix:`, and `chore:`. Keep commits focused and use imperative summaries, for example `fix: correct certbot renewal command`.

Pull requests should describe the affected domain, service, or route; list validation commands run; mention certificate or DNS implications; and include logs or screenshots when behavior changes are externally visible.

## Security & Configuration Tips

Do not commit private keys, issued certificates, `.env` files, or generated `certbot/conf` contents. Review email addresses, domain names, and upstream service names before changing Certbot or nginx configuration. Treat port mappings and external Docker resources as production-facing settings.
