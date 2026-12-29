#!/usr/bin/env bash
# Run inside the PVE OCI. Inputs are local; this script never pulls images or uses APT.
set -euo pipefail
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 7 && $EUID == 0 && ( $1 == prepare || $1 == install ) ]] ||
    fail 'usage (root in PVE OCI): provision-runtime.sh prepare|install VMID TEMPLATE TEMPLATE_SHA256 QUETZAL_BUNDLE BUNDLE_SHA256 PRIVATE_OCI_IPV4'
phase=$1 vmid=$2 template=$3 template_sha=$4 bundle=$5 bundle_sha=$6 endpoint=$7
[[ $vmid =~ ^[1-9][0-9]{2,8}$ ]] || fail 'Invalid PVE VMID'
verify() {
    [[ $2 =~ ^[a-f0-9]{64}$ && -f $1 ]] || fail "Missing local archive or trusted SHA-256: $1"
    [[ $(sha256sum < "$1" | cut -d ' ' -f1) == "$2" ]] || fail "SHA-256 mismatch: $1"
}
verify "$template" "$template_sha"
verify "$bundle" "$bundle_sha"
[[ $endpoint =~ ^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)[0-9.]+$ ]] || fail 'Use the private IPv4 of the PVE OCI'
ip -4 -o addr show dev eth0 | awk '{sub(/\/.*/, "", $4); print $4}' | grep -Fxq "$endpoint" || fail 'Address is not assigned to PVE eth0'
[[ -c /dev/kvm && -c /dev/net/tun ]] || fail 'PVE needs KVM and TUN devices'
systemctl is-active --quiet pve-cluster || fail 'PVE cluster filesystem is not active'

exec 9>/run/lock/quetzalcoatl-runtime.lock
flock -n 9 || fail 'Another Runtime provision is active'
bridge=vmbrq3
network=/etc/network/interfaces.d/quetzalcoatl-runtime
socket=/etc/systemd/system/quetzalcoatl-fungi.socket
unit=/etc/systemd/system/quetzalcoatl-fungi.service
receipt=/var/lib/vz/.quetzalcoatl-runtime
ensure_bridge() {
    if ip link show dev "$bridge" >/dev/null 2>&1; then
        [[ -f $network ]] || fail 'Runtime bridge has no managed configuration'
        ip -4 -o addr show dev "$bridge" | awk '$4 == "172.31.245.1/30" { ok=1 } END { exit !ok }' ||
            fail 'Runtime bridge address changed'
        return
    fi
    [[ -z $(ip -4 route show root 172.31.245.0/30) && -z $(ip -4 route show match 172.31.245.0/30 | sed '/^default /d') ]] ||
        fail 'Runtime subnet overlaps a local route'
    cat > "$network" <<'EOF'
auto vmbrq3
iface vmbrq3 inet static
    address 172.31.245.1/30
    bridge-ports none
    bridge-stp off
    bridge-fd 0
EOF
    ifup "$bridge"
}

write_receipt() {
    printf '%s\n' "$vmid $template_sha $bundle_sha $endpoint"
    pct config "$vmid"
}

if [[ $phase == prepare ]]; then
    if [[ -e $receipt || -e $receipt.installed || -e $network || -e $socket || -e $unit ]] ||
       ip link show dev "$bridge" >/dev/null 2>&1; then
        fail 'Runtime network or relay already exists; inspect retained state. Nothing was overwritten.'
    fi
    if pct config "$vmid" >/dev/null 2>&1 || qm config "$vmid" >/dev/null 2>&1; then
        fail "VMID $vmid already exists; nothing was overwritten"
    fi
    ensure_bridge
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    ln -s -- "$(realpath -- "$template")" "$work/runtime.tar.gz"
    (
        # The mapped root must traverse PVE's root-owned staging directories.
        umask 022
        pct create "$vmid" "$work/runtime.tar.gz" --arch amd64 --ostype debian --hostname quetzal-runtime \
            --unprivileged 1 --cores 2 --memory 3072 --swap 0 --rootfs local:16 \
            --dev0 /dev/kvm,uid=0,gid=0,mode=0660 --dev1 /dev/net/tun,uid=0,gid=0,mode=0660 \
            --net0 "name=eth0,bridge=$bridge,ip=172.31.245.2/30,type=veth"
    )
    write_receipt > "$receipt"
    printf 'QUETZAL_RUNTIME_PREPARED vmid=%s\n' "$vmid"
    exit 0
fi

[[ -s $receipt ]] || fail 'Expected a prepared Runtime'
write_receipt | cmp -s "$receipt" - || fail 'Prepared Runtime inputs or PVE container configuration changed'
ensure_bridge
if [[ $(pct status "$vmid") != 'status: running' ]]; then
    # Recreated PVE OCI state also needs traversable LXC staging directories.
    (umask 022; systemd-run --quiet --scope -p Delegate=yes pct start "$vmid")
fi
if [[ ! -f $receipt.installed ]]; then
pct push "$vmid" "$bundle" /root/quetzal-bundle.tar.gz -perms 0600
pct exec "$vmid" -- bash -se <<'GUEST'
set -euo pipefail
umask 077
# Trixie mounts /tmp as tmpfs; the expanded browser disk must not fill the cgroup.
work=$(mktemp -d /var/tmp/quetzal-bundle.XXXXXX)
trap 'rm -rf -- "$work"; rm -f -- /root/quetzal-bundle.tar.gz' EXIT
tar -C "$work" -xzf /root/quetzal-bundle.tar.gz
(cd "$work/libexec"; sha256sum --strict -c SHA256SUMS.txt)
# PVE configures this interface using ifupdown, not systemd-networkd.
ip -4 -o addr show dev eth0 | awk '$4 == "172.31.245.2/30" { found=1 } END { exit !found }'
systemctl mask --now systemd-networkd-wait-online.service
install -d /etc/systemd/system/gnxbox-api.service.d /var/lib/quetzal-fungi
printf '[Service]\nEnvironment=GNXBOX_API_LISTEN=127.0.0.1:18085\n' > /etc/systemd/system/gnxbox-api.service.d/loopback.conf
bash "$work/install.sh" --yes --allowed-clients 127.0.0.1
profile=/var/lib/quetzal-fungi
/usr/local/bin/gnxbox fungi --fungi-dir "$profile" init
sed -i -E 's/^listen_tcp_port = .*/listen_tcp_port = 19447/; s/^relay_enabled = .*/relay_enabled = false/; s/^use_community_relays = .*/use_community_relays = false/' "$profile/config.toml"
for setting in 'listen_tcp_port = 19447' 'relay_enabled = false' 'use_community_relays = false'; do
    grep -Fxq "$setting" "$profile/config.toml"
done
cat > /etc/systemd/system/quetzal-fungi.service <<'EOF'
[Unit]
Description=Quetzal viewer transport and private publication identity
After=network.target

[Service]
ExecStart=/usr/local/bin/gnxbox fungi --fungi-dir /var/lib/quetzal-fungi daemon
Restart=on-failure
UMask=0077

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now quetzal-fungi.service
GUEST
touch "$receipt.installed"
fi
ready=false
for ((attempt=0; attempt<30; attempt++)); do
    if pct exec "$vmid" -- sh -ec 'systemctl is-active --quiet gnxbox-api && systemctl is-active --quiet quetzal-fungi' &&
       pct exec "$vmid" -- /usr/local/bin/gnxbox fungi --fungi-dir /var/lib/quetzal-fungi info version; then
        ready=true
        break
    fi
    sleep 1
done
$ready || fail 'Runtime or Fungi did not become ready'
cat > "$socket" <<EOF
[Unit]
Description=Private TCP ingress to the Quetzal Fungi peer
After=network-online.target

[Socket]
ListenStream=$endpoint:19447
BindToDevice=eth0

[Install]
WantedBy=sockets.target
EOF
cat > "$unit" <<'EOF'
[Unit]
Description=Forward only Fungi TCP to the Quetzal Runtime LXC
Requires=quetzalcoatl-fungi.socket
After=quetzalcoatl-fungi.socket

[Service]
ExecStart=/usr/lib/systemd/systemd-socket-proxyd 172.31.245.2:19447
DynamicUser=yes
NoNewPrivileges=yes
EOF
systemctl daemon-reload
systemctl enable --now quetzalcoatl-fungi.socket
timeout 4 bash -c 'exec 3<>/dev/tcp/172.31.245.2/19447' || fail 'Fungi TCP endpoint is unavailable'
printf 'QUETZAL_RUNTIME_READY vmid=%s fungi=%s:19447\n' "$vmid" "$endpoint"
