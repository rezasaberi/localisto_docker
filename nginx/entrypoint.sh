#!/bin/sh
set -eu

certificate=/etc/nginx/certs/fullchain.pem
private_key=/etc/nginx/certs/privkey.pem

if [ ! -s "$certificate" ] || [ ! -s "$private_key" ]; then
    mkdir -p /etc/nginx/certs
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout "$private_key" \
        -out "$certificate" \
        -subj "/CN=localisto.local" \
        -addext "subjectAltName=DNS:admin.localisto.local,DNS:api.localisto.local,DNS:localisto.local"
    chmod 600 "$private_key"
fi

exec /docker-entrypoint.sh "$@"
