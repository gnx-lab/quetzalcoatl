#!/usr/bin/env bash
set -euo pipefail
read -r vmid _ < /var/lib/quetzalcoatl/b3/runtime.inputs
pve=coatl-b3-compute
status=$(podman exec "$pve" pct status "$vmid")
case $status in
    'status: stopped') ;;
    'status: running') podman exec "$pve" pct shutdown "$vmid" --timeout 35 ;;
    *) printf 'Unexpected LXC status: %s\n' "$status" >&2; exit 1 ;;
esac
