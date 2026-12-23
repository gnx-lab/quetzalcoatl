#!/usr/bin/env bash
set -eu

# Called by the local operator with the dedicated Fungi publisher profile and
# the immutable publication ID from its receipt, never from a remote viewer.
if [[ $# != 2 || ! ${2-} =~ ^qtz-viewer-[0-9a-f]{32}$ ]]; then
    printf 'Uso: bash revoke-viewer.sh PERFIL_FUNGI qtz-viewer-ID_HEX_DE_32\n' >&2
    exit 2
fi

profile=$1
publication=$2
failed=0

# The worker inherits the listener. Stopping only the socket or withdrawing
# only the Fungi advertisement can leave connections from this viewer alive.
if ! systemctl --system stop "$publication.socket" "$publication.service"; then
    printf 'No se pudo confirmar el cierre local de %s.\n' "$publication" >&2
    failed=1
fi

# Attempt withdrawal even if local closure failed; report success only if both
# operations finished. This uses the local daemon, not device trust.
if ! gnxbox fungi --fungi-dir "$profile" service stop "$publication"; then
    printf 'No se pudo confirmar la retirada de Access para %s.\n' "$publication" >&2
    failed=1
fi

if (( failed != 0 )); then
    exit "$failed"
fi
printf 'VIEWER_REVOKED %s\n' "$publication"
