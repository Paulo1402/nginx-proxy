# Nginx Proxy

Docker Compose setup for the nginx reverse proxy serving the production domains
`paulobenatto.dev.br` and `www.paulobenatto.dev.br`, with a staged Kubernetes
preview at `preview.paulobenatto.dev.br`.

This proxy sits in front of the portfolio website application: <https://github.com/Paulo1402/portfolio-website>. In this development workspace, that application is checked out as `../portfolio_website`.

The stack terminates HTTPS with Let's Encrypt certificates, serves the portfolio app's shared static and media volumes, exposes the ACME challenge directory for Certbot, and forwards application traffic to the `django:8000` upstream on the external `proxy_network`.

## Project Structure

- `docker-compose.yml` defines the `nginx` and `certbot` services, ports, volumes, and external Docker resources.
- `nginx/default.conf` contains the nginx server blocks, HTTPS redirect, certificate paths, static/media routes, and reverse proxy settings.
- `nginx/preview.conf` is the HTTP-only preview bootstrap used before certificate issuance.
- `examples/preview-https.conf` is the final preview TLS/proxy configuration; it is not loaded automatically.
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


## Kubernetes preview

The preview hostname is `preview.paulobenatto.dev.br`. Production keeps its
existing `default.conf`, Compose upstream, static/media routes, and certificate.
The final preview request path is:

```text
Browser --HTTPS :443--> VPS Nginx
  --HTTP 172.19.0.1:30663--> Traefik Ingress
  --> portfolio/django Service --> application Nginx sidecar --> Gunicorn
```

`172.19.0.1` is the observed Docker `proxy_network` gateway on the VPS; `30663`
is Traefik's HTTP NodePort. Nginx runs in a container, so `127.0.0.1` would point
back to Nginx rather than the VPS host. Recheck the gateway and NodePort if
Docker or Kubernetes networking changes.

The preview HTTPS virtual host proxies **all** paths to Kubernetes, including
`/static/` and `/media/`. It does not use the production Docker volumes for
preview files. The application sidecar serves its own collected static files
and Kubernetes media PVC.

The public proxy overwrites forwarding headers and sends
`X-Forwarded-Proto: https`. Shared Traefik configuration must trust forwarding
headers from the observed connection source. `externalTrafficPolicy: Local`
avoids kube-proxy NAT, but Docker still masquerades Nginx's bridge traffic to
`10.42.0.1`. The `k8s-infra` trust list therefore includes `10.42.0.1/32` as well
as the Docker subnet. Without that exact-source trust, Django enters an HTTPS
redirect loop even while health and static routes succeed. Update this setting
through the `traefik-config` Argo Application, keeping its old K3s custom file
skipped. The host-address trust also covers other traffic masqueraded to the
same address; do not broaden it to the entire Pod subnet. Keep the NodePort
inaccessible from public networks; browsers only need public ports 80/443.
Those shared cluster changes belong to `k8s-infra`, not this repository.

### Bootstrap and issue the certificate

These are deployment instructions. Editing this checkout does not deploy them.

1. Ensure preview DNS resolves to this VPS. Confirm the application Ingress,
   preview host settings, static/media sidecar, and shared Traefik settings have
   been deployed and verified through their respective workflows. The portfolio
   Application still requires a full manual Argo CD sync.
2. Deploy this repository with the checked-in HTTP-only `nginx/preview.conf`.
   It serves the shared ACME webroot and returns 503 for other preview requests
   until HTTPS is enabled. It references no missing preview certificate, so the
   existing production Nginx can safely validate and restart.
3. Validate the configuration and reload Nginx:

   ```bash
   docker compose exec nginx nginx -t
   docker compose exec nginx nginx -s reload
   ```

4. From this repository's directory on the VPS, issue a separate certificate:

   ```bash
   docker compose run --rm certbot certbot certonly \
     --webroot -w /var/www/certbot \
     --cert-name preview.paulobenatto.dev.br \
     --email paulobenatto02@gmail.com --agree-tos --non-interactive \
     -d preview.paulobenatto.dev.br
   ```

   The service clears its entrypoint, so the explicit `certbot` executable is
   required when overriding its default command. This command requests only the
   preview certificate; it does not replace the production certificate. Verify
   the ACME challenge path is reachable through the preview hostname first.

### Enable HTTPS forwarding

Only after the preview certificate exists under
`certbot/conf/live/preview.paulobenatto.dev.br/`:

```bash
cp nginx/preview.conf /tmp/nginx-preview-bootstrap.conf
cp examples/preview-https.conf nginx/preview.conf
docker compose exec nginx nginx -t
```

If validation fails, restore `/tmp/nginx-preview-bootstrap.conf` immediately and
investigate before any reload or restart. If validation succeeds:

```bash
docker compose exec nginx nginx -s reload
curl --fail -I http://preview.paulobenatto.dev.br/
curl --fail https://preview.paulobenatto.dev.br/health/
curl --fail -I https://preview.paulobenatto.dev.br/pt-br/
curl --fail -I https://preview.paulobenatto.dev.br/static/global/css/style.css
```

Expect HTTP to redirect to HTTPS, a valid preview certificate, database health,
and successful HTML/static responses. Check media upload/download and admin
login separately to verify media persistence and CSRF/cookies. The preview's
separate database starts without production data. The virtual host allows
uploads up to 10 MiB and sends `X-Robots-Tag: noindex, nofollow`.

Keep the enabled `nginx/preview.conf` version in Git after deployment so future
updates retain HTTPS. Do not copy anything from `certbot/conf` into Git.
The existing scheduled `certbot renew` command covers both certificate lineages;
verify its schedule and successful Nginx reload/restart after renewal.

To disable preview forwarding, restore the HTTP-only bootstrap configuration,
validate, and reload. Production's `default.conf` remains untouched. Do not stop
VPS Nginx during preview testing: it still serves production. Retiring this
proxy and moving public TLS/renewal to Kubernetes is a later migration step.

## Kubernetes production cutover

Use the [portfolio cutover runbook](https://github.com/Paulo1402/portfolio-website/blob/main/k8s/cutover.md)
for the backup, restore, Argo CD sync, and rollback sequence. The replacement
vhosts live under `examples/`, outside the directory mounted into Nginx.

| When | Template | VPS destination |
| --- | --- | --- |
| Enter maintenance | `examples/production-maintenance.conf` | `nginx/default.conf` |
| Disable preview before the restore and Argo CD sync | `examples/preview-disabled.conf` | `nginx/preview.conf` |
| Open production traffic after validation | `examples/production-kubernetes.conf` | `nginx/default.conf` |

During the maintenance window, first save the active VPS copies of
`nginx/default.conf` and `nginx/preview.conf` outside `nginx/` for rollback.
Install the maintenance and preview-disabled templates together during the
planned reload. Use `docker compose exec nginx nginx -t` before reloading
with `docker compose exec nginx nginx -s reload`. If validation fails, restore
the previous files immediately so an automated certificate renewal cannot
restart Nginx with an invalid configuration.

Both production hostnames keep their existing certificate, HTTP redirects,
and Certbot webroot. All HTTPS paths return 503 in maintenance, including
admin, static, and media. The disabled preview vhost serves its existing
certificate and returns 503 on HTTPS. Its explicit server block prevents
preview requests from falling through to the production vhost while the
restore is in progress.

After the runbook's validation gates pass, replace only `nginx/default.conf`
with the Kubernetes template, validate it, and reload. All production paths
then pass through Traefik at `172.19.0.1:30663`. The application sidecar serves
static and media, and the VPS edge supplies the forwarded HTTPS scheme. Keep
the preview-disabled vhost in place. For rollback, follow the runbook's data
recovery steps before restoring the saved Compose vhost.
