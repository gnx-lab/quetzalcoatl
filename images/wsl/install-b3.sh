#!/usr/bin/env bash
set -euo pipefail
umask 077
state=/var/lib/quetzalcoatl
stage=$state/setup-b3
install -d -m0700 "$state"
if [[ $1 == extract ]]; then
    mkdir -m0700 "$stage"
    tar -xz --no-same-owner -C "$stage"
    exit 0
fi
[[ $1 == install && -d $stage ]] || exit 2
read -r password_hash
[[ $password_hash =~ ^PASSWORD_HASH=\$6\$[./a-zA-Z0-9]+\$[./a-zA-Z0-9]+$ ]] || { echo 'Invalid PVE password hash file' >&2; exit 2; }
printf '%s\n' "$password_hash" > "$stage/compute.env"
cd "$stage"
sha256sum --strict -c SHA256SUMS.txt
refs=()
for name in pve caddy bridge-base; do
    tag=localhost/coatl-$name:b3
    ! podman image exists "$tag" || { echo "Unexpected pre-existing image: $tag" >&2; exit 1; }
    podman load -q -i "$name.oci.tar"
    digest=$(podman image inspect "$tag" --format '{{.Digest}}')
    [[ $digest =~ ^sha256:[a-f0-9]{64}$ ]] || exit 1
    refs+=("${tag%:*}@$digest")
done
read -r template_sha _ < SHA256SUMS.txt
read -r quetzal_sha _ < <(tail -n 1 SHA256SUMS.txt)
bash quadlets/install.sh 9300 "$stage/runtime.tar.gz" "$template_sha" "$stage/quetzal.tar.gz" "$quetzal_sha" "$stage/compute.env" "${refs[@]}"
cd /
rm -rf -- "$stage"
