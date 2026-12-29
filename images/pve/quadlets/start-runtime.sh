#!/usr/bin/env bash
set -euo pipefail
state=/var/lib/quetzalcoatl/b3
pve=coatl-b3-compute
endpoint=10.231.73.2
read -r vmid template_sha bundle_sha < "$state/runtime.inputs"
args=("$vmid" /run/coatl-b3/runtime.tar.gz "$template_sha" /run/coatl-b3/quetzal.tar.gz "$bundle_sha" "$endpoint")
for ((attempt=0; attempt<45; attempt++)); do
    if podman exec "$pve" sh -c 'systemctl is-active --quiet pve-cluster && systemctl is-active --quiet pveproxy && test -s /etc/pve/pve-root-ca.pem'; then
        break
    fi
    sleep 2
done
(( attempt < 45 )) || { echo 'PVE did not start its cluster filesystem and HTTPS' >&2; exit 1; }
if ! podman exec "$pve" test -s /var/lib/vz/.quetzalcoatl-runtime; then
    podman exec "$pve" bash /usr/local/libexec/quetzalcoatl/provision-runtime.sh prepare "${args[@]}"
fi
podman exec "$pve" bash /usr/local/libexec/quetzalcoatl/provision-runtime.sh install "${args[@]}"

ca=$(mktemp "$state/.pve-ca.XXXXXX")
trap 'rm -f -- "$ca"' EXIT
podman exec "$pve" cat /etc/pve/pve-root-ca.pem > "$ca"
if [[ -e $state/pve-ca.pem ]]; then
    cmp -s "$ca" "$state/pve-ca.pem" || { echo 'PVE CA changed; refusing to replace existing trust' >&2; exit 1; }
else
    chmod 0444 "$ca"
    mv -T -- "$ca" "$state/pve-ca.pem"
fi
timeout 8 openssl s_client -brief -connect "$endpoint:8006" -servername "$pve" \
    -verify_hostname "$pve" -verify_return_error -CAfile "$state/pve-ca.pem" </dev/null
timeout 4 bash -c 'exec 3<>/dev/tcp/10.231.73.2/19447'
