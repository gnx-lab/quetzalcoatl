#!/usr/bin/env bash
set -euo pipefail
for unit in coatl-b3.target coatl-b3-{pve,runtime,caddy,access}.service; do
    systemctl is-active --quiet "$unit" || { echo "B3 unit not active: $unit" >&2; exit 1; }
done
[[ -z $(podman port coatl-b3-compute) ]] || { echo 'PVE unexpectedly publishes ports' >&2; exit 1; }
ca=$(mktemp)
trap 'rm -f -- "$ca"' EXIT
podman exec coatl-b3-caddy cat /data/caddy/pki/authorities/local/root.crt > "$ca"
host=compute.quetzalcoatl.localhost
status=$(printf 'GET / HTTP/1.1\r\nHost: %s:18447\r\nConnection: close\r\n\r\n' "$host" |
    timeout 6 openssl s_client -quiet -ignore_unexpected_eof -connect 127.0.0.1:18447 -servername "$host" \
        -verify_hostname "$host" -verify_return_error -CAfile "$ca" 2>/dev/null | sed -n '1{s/\r$//;p;}')
[[ $status == 'HTTP/1.1 200 '* ]] || { echo "B3 administrative gateway failed: $status" >&2; exit 1; }
timeout 4 bash -c 'exec 3<>/dev/tcp/127.0.0.1/19459'
printf '%s\n' COATL_B3_QUADLETS_VERIFIED
