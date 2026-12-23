# <img src="docs/local/logo.webp" width="44" alt=""> Quetzalcóatl

**Un nodo privado para ejecutar Quetzal desde Windows.** La propuesta integra un instalador offline, WSL2 Debian 13 Trixie y un nodo Proxmox propio. Quetzal opera en un LXC dedicado; Windows conserva el control administrativo y Caddy sirve el acceso local por HTTPS.

[Proyecto 360°](https://gnx-lab.github.io/quetzalcoatl/) · [Borrador beta.1](https://gnx-lab.github.io/quetzalcoatl/beta/) · [MVP](docs/MVP.md) · [Capacidades](docs/CAPACIDADES.md) · [Contribuir](docs/CONTRIBUIR.md)

## Primeros pasos

| Tu objetivo | Recorrido |
| --- | --- |
| Revisar el sitio | Abre GitHub Pages o genera la documentación local siguiendo los pasos de abajo. |
| Preparar Windows | Comprueba Windows 11 x64, virtualización activa y WSL2 listo. El comando `wsl --version` permite observar la versión instalada; la disponibilidad real de WSL2 se confirma en el preflight del instalador. |
| Instalar el nodo | La primera distribución, `v0.2.0-beta.1`, está en preparación. Empieza por la documentación; el instalador se habilita al cerrar la aceptación del candidato. |
| Construir con el equipo | Revisa el [contrato de construcción en la rama beta](https://github.com/gnx-lab/quetzalcoatl/blob/release/0.2.0-beta.1/docs/CONSTRUCCION.md). El primer corte es Setup/MSI más importación de la WSL2 propia. |

### Probar la documentación hoy

Con Git, Python 3.12 y un navegador:

```powershell
git clone https://github.com/gnx-lab/quetzalcoatl.git
Set-Location quetzalcoatl
python docs/local/build.py --export sitio-quetzalcoatl
Start-Process (Resolve-Path sitio-quetzalcoatl/index.html).Path
```

Usa una carpeta de exportación nueva. También puedes abrir `docs/local/index.html` directamente. Para revisar el borrador, cambia primero a `release/0.2.0-beta.1` y exporta a otro directorio. Las páginas usan recursos locales; la navegación y el selector funcionan sin scripts.

El workflow `Documentation Pages` en `main` refresca ambas ediciones públicas; la carpeta `/beta/` contiene solo los archivos estáticos del borrador.

### Instalación prevista de beta.1

1. **Preparar el host:** disponer de WSL2 operativo en Windows 11 x64. Si falta, Setup mostrará cómo preparar WSL por separado y volver a intentar.
2. **Verificar la entrega:** cuando se publique `v0.2.0-beta.1`, obtener Setup, el manifiesto y todos los archivos de su layout offline de la misma release. Comparar `Get-FileHash -Algorithm SHA256` con el manifiesto verificado y confirmar la firma del editor esperado con `Get-AuthenticodeSignature` antes de ejecutar el instalador.
3. **Instalar:** iniciar `QuetzalcoatlSetup.exe` desde el layout completo. Burn instala por medio del MSI y el servicio prepara la WSL dedicada. Los prerrequisitos y las comprobaciones de identidad se informan de forma separada del estado de los servicios.
4. **Operar:** en una consola administrativa, consultar `gnx status` y arrancar con `gnx start`; después comprobar `https://app.gnx`. El panel del Runtime y las sesiones pertenecen a Quetzal. Parte de la aceptación es abrir dos escritorios, comprobar sus credenciales y conservar la identidad y datos tras mantenimiento.

El [registro de evidencia visual](https://gnx-lab.github.io/quetzalcoatl/validacion.html#evidencia) muestra la navegación probada en escritorio y móvil. El recorrido de instalación es el contrato del candidato; su aceptación se publica por separado.
