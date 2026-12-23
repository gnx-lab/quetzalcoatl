#!/bin/sh
set -eu

if [ ! -c /dev/dxg ] || ! ( : <> /dev/dxg ); then
    echo 'GPU_DXG_UNAVAILABLE: no se pudo abrir /dev/dxg. Revisa WSL2 y el controlador de Windows.' >&2
    exit 21
fi
if [ ! -x /usr/lib/wsl/lib/nvidia-smi ]; then
    echo 'GPU_DXG_ONLY: dispositivo abierto; valida el runtime especifico con el proveedor de la GPU.' >&2
    exit 22
fi
if ! timeout 10s /usr/lib/wsl/lib/nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader; then
    echo 'GPU_NVIDIA_UNAVAILABLE: dxg disponible, pero nvidia-smi no confirmo el adaptador.' >&2
    exit 23
fi
printf '%s\n' 'GPU_NVIDIA_VISIBLE: adaptador enumerado desde WSL2.'
exit 0
