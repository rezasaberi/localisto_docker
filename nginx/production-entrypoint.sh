#!/bin/sh
set -eu

production_config=/etc/nginx/localisto/default.production.conf
bootstrap_config=/etc/nginx/localisto/default.production.bootstrap.conf
active_config=/etc/nginx/conf.d/default.conf
certificate=/etc/nginx/certs/fullchain.pem
private_key=/etc/nginx/certs/privkey.pem

mkdir -p /etc/nginx/certs /etc/nginx/conf.d

certificate_ready() {
    [ -s "$certificate" ] \
        && [ -s "$private_key" ] \
        && openssl x509 -in "$certificate" -noout -checkhost localisto.net >/dev/null 2>&1 \
        && openssl x509 -in "$certificate" -noout -checkhost admin.localisto.net >/dev/null 2>&1 \
        && openssl x509 -in "$certificate" -noout -checkhost api.localisto.net >/dev/null 2>&1
}

if certificate_ready; then
    cp "$production_config" "$active_config"
else
    cp "$bootstrap_config" "$active_config"
fi

/docker-entrypoint.sh "$@" &
nginx_pid=$!
last_certificate_state=""

shutdown() {
    kill -TERM "$nginx_pid" 2>/dev/null || true
    wait "$nginx_pid" 2>/dev/null || true
    exit 0
}

trap shutdown INT TERM

while kill -0 "$nginx_pid" 2>/dev/null; do
    if certificate_ready; then
        certificate_state="$(stat -c '%Y:%s' "$certificate")"
        if [ "$certificate_state" != "$last_certificate_state" ]; then
            cp "$production_config" "$active_config"
            if nginx -t; then
                nginx -s reload
                last_certificate_state="$certificate_state"
            fi
        fi
    fi
    sleep 5
done

wait "$nginx_pid"
