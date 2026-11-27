#!/bin/sh
set -eu

if [ -z "${CERTBOT_EMAIL:-}" ]; then
    echo "CERTBOT_EMAIL must be set." >&2
    exit 1
fi

request_certificate() {
    certbot certonly \
        --webroot \
        --webroot-path /var/www/certbot \
        --email "$CERTBOT_EMAIL" \
        --agree-tos \
        --no-eff-email \
        --non-interactive \
        --keep-until-expiring \
        --domain localisto.net \
        --domain admin.localisto.net \
        --domain api.localisto.net
}

while ! request_certificate; do
    echo "Certificate request failed; retrying in 6 hours. Correct DNS or HTTP challenge routing before retrying." >&2
    sleep 6h
done

/usr/local/bin/localisto-publish-certificates

while :; do
    sleep 12h
    certbot renew \
        --webroot \
        --webroot-path /var/www/certbot \
        --deploy-hook /usr/local/bin/localisto-publish-certificates
done
