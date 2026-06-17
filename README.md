# Nginx Proxy

Docker Compose setup for the production nginx reverse proxy that serves `paulobenatto.dev.br` and `www.paulobenatto.dev.br`.

This proxy sits in front of the portfolio website application: <https://github.com/Paulo1402/portfolio-website>. In this development workspace, that application is checked out as `../portfolio_website`.

The stack terminates HTTPS with Let's Encrypt certificates, serves the portfolio app's shared static and media volumes, exposes the ACME challenge directory for Certbot, and forwards application traffic to the `django:8000` upstream on the external `proxy_network`.

## Project Structure

- `docker-compose.yml` defines the `nginx` and `certbot` services, ports, volumes, and external Docker resources.
- `nginx/default.conf` contains the nginx server blocks, HTTPS redirect, certificate paths, static/media routes, and reverse proxy settings.
- `renew-certs.sh` renews certificates with Certbot and restarts nginx.
- `certbot/` is created at runtime for ACME challenge files and Let's Encrypt certificate data.
- `../portfolio_website/docker-compose.prod.yml` defines the upstream `django` service and the shared static/media volumes consumed by this proxy.

## Requirements

Before starting the stack, make sure these external Docker resources exist:

```bash
docker network create proxy_network
docker volume create portfolio_app_static_data
docker volume create portfolio_app_media_data
```

The proxied portfolio application must be reachable as `django:8000` from `proxy_network`. Its production Compose stack must also use the external volumes `portfolio_app_static_data` and `portfolio_app_media_data` so nginx can serve collected static files and uploaded media.

## Running the Proxy

Start nginx:

```bash
docker compose up -d nginx
```

Validate the nginx configuration:

```bash
docker compose exec nginx nginx -t
```

Restart nginx after configuration or certificate changes:

```bash
docker compose restart nginx
```

## SSL Certificates

Request or renew the Let's Encrypt certificate with Certbot:

```bash
docker compose run --rm certbot
docker compose restart nginx
```

Certificates are stored under `./certbot/conf`, and ACME webroot challenge files are served from `./certbot/www`.

## Automated Renewal

The server cron job runs the renewal script every day at midnight:

```cron
0 0 * * * bash /nginx/renew-certs.sh
```

The script uses `/nginx/nginx-proxy/docker-compose.yml`, runs `certbot renew`, and restarts nginx so renewed certificates are loaded.

To inspect cron execution logs:

```bash
grep -E "CRON.+renew-certs" /var/log/syslog
```
