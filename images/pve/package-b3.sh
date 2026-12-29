#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $# == 5 ]] || { echo 'usage: package-b3.sh NEW_ARCHIVE TEMPLATE TEMPLATE_SHA256 QUETZAL_ARCHIVE QUETZAL_SHA256' >&2; exit 2; }
out=$(realpath -m -- "$1")
[[ ! -e $out && ! -L $out ]] || { echo 'Output already exists' >&2; exit 1; }
dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
work=$(mktemp -d -- "$(dirname -- "$out")/.coatl-b3.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/payload"
for item in "$2" "$4"; do [[ -f $item ]] || { echo "Missing input: $item" >&2; exit 1; }; done
[[ $3 =~ ^[a-f0-9]{64}$ && $5 =~ ^[a-f0-9]{64}$ ]] || exit 2
cp --reflink=auto -- "$2" "$work/payload/runtime.tar.gz"
cp --reflink=auto -- "$4" "$work/payload/quetzal.tar.gz"
printf '%s  runtime.tar.gz\n%s  quetzal.tar.gz\n' "$3" "$5" > "$work/payload/SHA256SUMS.txt"
(cd "$work/payload"; sha256sum --strict -c SHA256SUMS.txt)

podman build --format oci --pull=never --network=none -t localhost/coatl-pve:b3 -f "$dir/Containerfile" "$dir"
podman tag docker.io/library/caddy@sha256:14a9c00d4e833ebc2b65d36515b37bde3b73f0b323a2663aaafc88953d8c4e3f localhost/coatl-caddy:b3
podman tag docker.io/library/debian@sha256:110eb7328fd5fe79e6ffe98b9049db1d444f645f6978f5b3575aefdf998d4dea localhost/coatl-bridge-base:b3
for name in pve caddy bridge-base; do
    podman save --format oci-archive --output "$work/payload/$name.oci.tar" "localhost/coatl-$name:b3"
done
cp -r -- "$dir/quadlets" "$work/payload/"
tar -C "$work/payload" -cf - . | gzip -1n > "$work/payload.tar.gz"
ln -- "$work/payload.tar.gz" "$out"
sha256sum -- "$out"
