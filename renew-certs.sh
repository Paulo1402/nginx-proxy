#!/usr/bin/env bash
set -euo pipefail

DOCKER_COMPOSE_FILE="/nginx/nginx-proxy/docker-compose.yml"

# Renew SSL certificates using Certbot in the nginx-proxy Docker setup
docker compose -f $DOCKER_COMPOSE_FILE run --rm certbot certbot renew

# Restart the nginx container to apply the renewed certificates
docker compose -f $DOCKER_COMPOSE_FILE restart nginx
