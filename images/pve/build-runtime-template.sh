#!/usr/bin/env bash
# Online build stage; the resulting archive is consumed offline by provision-runtime.sh.
set -euo pipefail
[[ $# == 1 && $EUID == 0 && $(uname -m) == x86_64 ]] || { echo 'usage (root, x86_64): build-runtime-template.sh NEW.tar.gz' >&2; exit 2; }
out=$(realpath -m -- "$1")
[[ ! -e $out && ! -e $out.sha256 ]] || { echo 'Output already exists' >&2; exit 1; }
work=$(mktemp -d -- "$(dirname -- "$out")/.runtime-template.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
root=$work/root
# Keep host tools in the LXC; do not import a WSL tree or a live Runtime disk.
debootstrap --arch=amd64 --variant=minbase \
    --include=systemd-sysv,iproute2,nftables,procps,e2fsprogs,ca-certificates,ifupdown \
    trixie "$root" https://deb.debian.org/debian
install -d "$root/etc/network/interfaces.d"
chroot "$root" dpkg-query -W > "$root/etc/quetzalcoatl-packages.tsv"
rm -f -- "$root/etc/resolv.conf" "$root/var/lib/dbus/machine-id"
truncate -s 0 "$root/etc/machine-id"
tar --numeric-owner -C "$root" -czf "$work/template.tar.gz" .
ln -- "$work/template.tar.gz" "$out"
(cd -- "$(dirname -- "$out")"; sha256sum -- "$(basename -- "$out")") > "$work/template.sha256"
ln -- "$work/template.sha256" "$out.sha256"
