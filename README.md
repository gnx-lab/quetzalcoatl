# <img src="docs/local/logo.webp" width="44" alt=""> Quetzalcóatl

[Proyecto 360°](https://gnx-lab.github.io/quetzalcoatl/) · [Borrador beta](https://gnx-lab.github.io/quetzalcoatl/beta/) · [Contribuir](docs/CONTRIBUIR.md)

## Primeros pasos en esta rama

**Diagnóstico Windows x64**, con Rust instalado. El EXE comprueba prerrequisitos de Windows/WSL2 y no instala el nodo. El MSI/Burn y el layout offline completo tienen aceptación independiente.

```powershell
cargo build --release --locked --manifest-path apps/preflight/Cargo.toml --target-dir target/preflight
.\target\preflight\release\QuetzalcoatlPreflight.exe
```

**Setup WSL2**, desde el layout de prueba que contiene `QuetzalcoatlSetup.exe` y `quetzalcoatl-trixie-amd64.tar.gz` en la misma carpeta:

```powershell
.\QuetzalcoatlSetup.exe --check
.\QuetzalcoatlSetup.exe --install
wsl --list --verbose
```

Diagnóstico GPU opcional desde el mismo layout:

```powershell
Get-Content -Raw .\gpu-check.sh | wsl.exe -d Quetzalcoatl --cd / --exec sh -s
```

**Documentación local**, con Python 3.12. Abre `docs/local/index.html` o exporta hacia un directorio nuevo:

```powershell
python docs/local/build.py --check --export sitio-quetzalcoatl
Start-Process (Resolve-Path sitio-quetzalcoatl/index.html).Path
```

Los contratos del producto viven en las plantillas HTML de `docs/local/src/`. La página **Implementación** contiene el árbol, el layout offline, los perfiles solicitados por el cliente y el contrato de `gnx update`.
