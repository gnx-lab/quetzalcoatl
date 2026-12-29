#!/usr/bin/env bash
set -euo pipefail

target=coatl-b3.target
check_devices() {
    [[ -c /dev/fuse && -c /dev/net/tun ]] || { echo 'WSL needs FUSE and TUN' >&2; return 1; }
    if [[ ! -c /dev/kvm ]]; then
        modprobe kvm_amd 2>/dev/null || modprobe kvm_intel 2>/dev/null || { echo 'WSL cannot load KVM' >&2; return 1; }
    fi
    [[ -c /dev/kvm ]] || { echo 'WSL needs KVM' >&2; return 1; }
}
case ${1:-} in
    check-devices)
        check_devices
        ;;
    run)
        check_devices
        systemctl start "$target"
        # A foreground Windows WSL client keeps the distro alive; systemd alone does not.
        exec sleep infinity
        ;;
    stop)
        # Wait for the publications and Runtime, not just the instantaneous target job.
        systemctl stop "$target" coatl-b3-{access,caddy,runtime,pve}.service
        if [[ -n $(ss -Hlt '( sport = :19459 or sport = :18447 )') ]]; then
            printf '%s\n' 'B3 local endpoints still listen after shutdown' >&2
            exit 1
        fi
        ;;
    *)
        printf 'usage: %s check-devices|run|stop\n' "$0" >&2
        exit 2
        ;;
esac
