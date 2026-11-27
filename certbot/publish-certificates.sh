#!/bin/sh
set -eu

live_directory=/etc/letsencrypt/live/localisto.net
certificate_directory=/etc/nginx/certs

if [ ! -s "$live_directory/fullchain.pem" ] || [ ! -s "$live_directory/privkey.pem" ]; then
    echo "Let's Encrypt certificate files are missing." >&2
    exit 1
fi

cp "$live_directory/fullchain.pem" "$certificate_directory/fullchain.pem.tmp"
cp "$live_directory/privkey.pem" "$certificate_directory/privkey.pem.tmp"
chmod 644 "$certificate_directory/fullchain.pem.tmp"
chmod 600 "$certificate_directory/privkey.pem.tmp"
mv "$certificate_directory/fullchain.pem.tmp" "$certificate_directory/fullchain.pem"
mv "$certificate_directory/privkey.pem.tmp" "$certificate_directory/privkey.pem"
