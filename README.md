# Nginx Proxy

## Gerar certificado SSL usando certbot (let's encrypt)

Execute o seguinte comando:

    docker compose -f ~/nginx-proxy/docker-compose.yml run --rm certbot renew
    docker compose -f ~/nginx-proxy/docker-compose.yml restart nginx

O certificado gerado é armazenado no diretório `./certbot` na raíz do projeto, o nginx buscará o certificado nessa localização.

### Cron job
O seguinte comando foi adicionado ao `crontab` para automatizar a rotina acima:

    0 0 * * * docker compose -f ~/nginx-proxy/docker-compose.yml run --rm certbot certbot renew && docker compose -f ~/nginx-proxy/docker-compose.yml restart nginx

O job é executado todo dia a meia noite, para conferir basta executar:

    grep -E "CRON.+certbot" /var/log/syslog