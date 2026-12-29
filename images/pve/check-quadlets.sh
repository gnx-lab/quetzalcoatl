#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

for script in build-runtime-template.sh package-b3.sh provision-runtime.sh \
    quadlets/*.sh ../wsl/*.sh; do
    bash -n "$script"
done

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/units"
cp quadlets/*.container quadlets/*.network "$work/units/"
# The installer inserts the pinned Image field after loading the offline OCI.
printf -v digest '%064d' 0
for component in pve caddy access; do
    sed -i "/^\[Container\]$/a Image=localhost/coatl-b3-$component@sha256:$digest" \
        "$work/units/coatl-b3-$component.container"
done
QUADLET_UNIT_DIRS="$work/units" /usr/lib/systemd/system-generators/podman-system-generator \
    --dryrun > "$work/generated"
for unit in coatl-b3-{pve,caddy,access}.service coatl-b3-private-network.service; do
    grep -Fxq -- "---$unit---" "$work/generated" || {
        printf 'Quadlet did not generate %s\n' "$unit" >&2
        exit 1
    }
done
printf 'B3 shell syntax and all four generated Quadlet services verified\n'
