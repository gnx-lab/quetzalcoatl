#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
    echo 'Uso: bash images/wsl/build.sh ROOTFS.tar.gz' >&2
    exit 2
fi
recipe=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
output=$1
if [[ -e "$output" || -L "$output" ]]; then
    echo 'El archivo de salida ya existe.' >&2
    exit 2
fi
work=$(mktemp -d -- "$(dirname -- "$output")/.rootfs-build.XXXXXXXX")
container=''
cleanup() {
    if [[ -n "$container" ]]; then docker rm "$container" >/dev/null; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
docker build --platform linux/amd64 --iidfile "$work/image.id" -f "$recipe/Containerfile" "$recipe"
container=$(docker create "$(<"$work/image.id")" /bin/true)
docker export "$container" | gzip -n > "$work/rootfs.tar.gz"
# Both paths are on the output filesystem; never replace a prior artifact.
ln -- "$work/rootfs.tar.gz" "$output"
sha256sum -- "$output"
