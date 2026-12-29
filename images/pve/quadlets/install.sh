#!/usr/bin/env bash
set -euo pipefail
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 9 && $EUID == 0 ]] || fail 'usage (root in WSL): install.sh VMID LXC_TEMPLATE TEMPLATE_SHA256 QUETZAL_ARCHIVE QUETZAL_SHA256 COMPUTE_ENV PVE_IMAGE CADDY_IMAGE BRIDGE_BASE'
vmid=$1 template=$2 template_sha=$3 bundle=$4 bundle_sha=$5 compute_env=$6
pve_image=$7 caddy_image=$8 base=$9
[[ $vmid =~ ^[1-9][0-9]{2,8}$ ]] || fail 'Invalid PVE VMID'
dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
state=/var/lib/quetzalcoatl/b3
units=/etc/containers/systemd
etc=/etc/quetzalcoatl/b3
lib=/usr/libexec/quetzalcoatl/b3
exec 9>/run/lock/coatl-b3-install.lock
flock -n 9 || fail 'Another B3 installation is active'
for path in "$state" "$etc" "$lib" /etc/systemd/system/coatl-b3{.target,-runtime.service}; do
    [[ ! -e $path && ! -L $path ]] || fail "Existing B3 installation or state: $path"
done
for path in "$units"/coatl-b3-*; do
    [[ ! -e $path && ! -L $path ]] || fail "Existing B3 Quadlet: $path"
done
for tool in podman systemctl ip nft openssl; do
    command -v "$tool" >/dev/null || fail "Required WSL tool is missing: $tool"
done
[[ -c /dev/fuse && -c /dev/net/tun ]] || fail 'WSL needs FUSE and TUN'
if [[ ! -c /dev/kvm ]]; then
    modprobe kvm_amd 2>/dev/null || modprobe kvm_intel 2>/dev/null || fail 'WSL cannot load KVM'
fi
[[ -c /dev/kvm ]] || fail 'WSL needs KVM'
verify() {
    [[ $2 =~ ^[a-f0-9]{64}$ && -f $1 ]] || fail "Missing archive or trusted SHA-256: $1"
    [[ $(sha256sum < "$1" | cut -d ' ' -f1) == "$2" ]] || fail "SHA-256 mismatch: $1"
}
verify "$template" "$template_sha"
verify "$bundle" "$bundle_sha"
[[ -f $compute_env && ! -L $compute_env && $(stat -c '%u:%a' -- "$compute_env") == 0:600 ]] || fail 'COMPUTE_ENV must be a root-owned 0600 file'
mapfile -t env_lines < "$compute_env"
[[ ${#env_lines[@]} == 1 && ${env_lines[0]} =~ ^PASSWORD_HASH=\$6\$[./a-zA-Z0-9]+\$[./a-zA-Z0-9]+$ ]] || fail 'COMPUTE_ENV must contain only a SHA-512 crypt PASSWORD_HASH'

for image in "$pve_image" "$caddy_image" "$base"; do
    [[ $image =~ ^localhost/coatl-[a-z-]+@sha256:[a-f0-9]{64}$ ]] || fail "Image must be pinned to a local OCI digest: $image"
    podman image exists "$image" || fail "Image not imported offline: $image"
done
for generator in /usr/libexec/podman/quadlet /usr/lib/podman/quadlet; do
    [[ ! -x $generator ]] || break
done
[[ -x $generator ]] || fail 'Podman Quadlet generator unavailable'
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
# Extract just the bridge executable from the already verified Quetzal bundle.
tar -xOf "$bundle" gnxbox > "$work/gnxbox"
podman build --pull=never --network=none -q --build-arg "BRIDGE_BASE=$base" \
    -t localhost/coatl-b3-access -f "$dir/Containerfile" "$work" >/dev/null
digest=$(podman image inspect localhost/coatl-b3-access --format '{{.Digest}}')
[[ $digest =~ ^sha256:[a-f0-9]{64}$ ]] || fail 'No immutable digest for Access OCI'
access=localhost/coatl-b3-access@$digest
podman image exists "$access" || fail 'Pinned Access OCI is unavailable'
mkdir "$work/units"
cp -- "$dir"/*.container "$dir"/*.network "$work/units/"
for entry in "pve=$pve_image" "caddy=$caddy_image" "access=$access"; do
    sed -i "/^\[Container\]$/a Image=${entry#*=}" "$work/units/coatl-b3-${entry%%=*}.container"
done
QUADLET_UNIT_DIRS="$work/units" "$generator" --dryrun > "$work/generated"
for suffix in pve caddy access; do
    grep -Fq "coatl-b3-$suffix.service" "$work/generated" || fail "Quadlet did not generate $suffix"
done

install -d -m 0700 "$state"
install -d -m 0755 "$units" "$etc" "$lib"
cp --reflink=auto -- "$template" "$state/runtime.tar.gz"
cp --reflink=auto -- "$bundle" "$state/quetzal.tar.gz"
install -m 0600 "$compute_env" "$state/compute.env"
printf '%s %s %s\n' "$vmid" "$template_sha" "$bundle_sha" > "$state/runtime.inputs"
install -m 0644 "$work/units/"* "$units/"
install -m 0644 "$dir/Caddyfile" "$etc/"
install -m 0755 "$dir/"{start-runtime,stop-runtime,verify}.sh "$lib/"
install -m 0644 "$dir/coatl-b3.target" "$dir/coatl-b3-runtime.service" /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now coatl-b3.target
for ((attempt=0; attempt<15; attempt++)); do
    if "$lib/verify.sh" >/dev/null 2>&1; then
        printf '%s\n' COATL_B3_QUADLETS_ACTIVE
        exit 0
    fi
    sleep 1
done
"$lib/verify.sh"
