# Qué vamos a construir · 0.2.0-beta.1

[Índice](README.md) · [MVP y límites](MVP.md) · [Capacidades](CAPACIDADES.md) · [Puertas de aceptación](plan.md)

**Rama:** `release/0.2.0-beta.1` en `gnx-lab/quetzalcoatl`. **Estado:** diseño de implementación, sin instalador ni release publicada. `0.0.43` queda en archivo: conservar sus garantías observables y portar solo el código alcanzable que las implementa. Las comprobaciones se ejecutarán sobre el candidato nuevo; no hay que instalar ni validar una versión anterior para comenzar.

## Taxonomía del árbol

Este es el destino de los cambios sucesivos, no carpetas vacías ni archivos de ejemplo para añadir hoy.

```text
apps/gnx/                 CLI y servicio Rust; protocolo, identidad y operaciones Windows
installer/                MSI WiX, bundle Burn y receta de empaquetado
images/
  debian/                 lista base de paquetes y pins Debian 13 trixie amd64
  wsl/                    derivación de rootfs WSL2, systemd y Podman
  pve/                    Containerfile propio Trixie y ajustes de cómputo
  lxc/                    derivación de plantilla Trixie para guest no privilegiado
config/
  wsl/                    wsl.conf, Quadlets Caddy/compute y target del nodo
  pve/                    almacenamiento, red y perfil de guest fijo del nodo
stacks/quetzal/           configuración del guest, Quadlet Access y preparación de Runtime
scripts/                  solo operaciones de integración local que no pertenecen a otra capa
docs/                     contrato y sitio estático (no contiene el producto)
```

- Las recetas de cada imagen viven junto a su código. Configuración **declarativa** bajo el dueño que la consume. Si una operación nativa necesita shell, usar `.sh` con argumentos tipados/limitados por el llamador y una sola tarea; no preservar `.run` como segundo dialecto ni copiar los ejecutores de demos. **Rust** conserva autorización, identidad, exclusión y coordinación; **MSI/SCM, systemd y `pct`** gobiernan sus propios ciclos. No motor nuevo de stacks.
- Identificadores coherentes para recursos nuevos: prefijo `quetzalcoatl` para servicio Windows, distro, target y recibos; subroles `gateway`, `compute` y `access` donde corresponda. Nombres de resource heredados no se adoptan por coincidencia. Los nombres requeridos de cara a operador son `gnx`, `https://app.gnx`, `QuetzalcoatlSetup.exe` y `Quetzalcoatl.msi`. El origen del panel Quetzal es independiente (`quetzal.app.gnx`), no un nuevo puerto público.
- **No** rastrear rootfs, OCI tar, CAB/MSI, VHD, claves ni carpetas de staging. Separar manifiesto fuente/pins (Git), artefactos (distribución) y datos del nodo (estado privado). El sitio no accede a ningún estado operativo.

## Primer incremento: instalación y frontera Windows

**Resultado utilizable antes de PVE:** setup y CLI en una máquina Windows autorizada, con una WSL2 Trixie propia, verificable y detenida por defecto. `gnx start` la arranca; `gnx stop` conserva intención y estado. Una instalación aceptada aquí no es aún beta.1 publicada ni prueba de KVM.

| Paso | Responsable | Resultado que permite avanzar |
| --- | --- | --- |
| 1. Preflight sin mutación | Setup informa; el MSI aplica la misma barrera aunque se ejecute directamente. | Validar Windows 11 x64, WSL2 instalado/operable, prerrequisitos de virtualización y reinicio, espacio, payload y colisiones que correspondan. WSL ausente, WSL1 sin soporte WSL2, feature desactivada o reboot pendiente son fallos diferenciados. Mostrar la preparación oficial offline de WSL y pedir un nuevo intento tras completarla. No activar features, descargar de Store, crear usuario, instalar servicio, escribir hosts ni reiniciar automáticamente. |
| 2. Transacción Windows | Burn encadena **un** MSI. MSI instala archivos propios y registra servicio/CLI. | Una vía interactiva y una vía administrativa del mismo producto. Ningún script Linux elevado en acciones MSI. No declarar salud del nodo por éxito del wrapper o SCM. |
| 3. Bootstrap del nodo | Servicio con pipe local administrativo, cuenta no humana y perfil dedicado. | Verifica paquete antes de importar Trixie; registra SID/GUID/BasePath/VHD propios bajo ACL. Importación inicial gestionada; nunca fase de `status`. Si un intento interrumpe después de crear recursos, conservar recibo y distinguir propio parcial, ajeno y estado desconocido. |
| 4. Ciclo mínimo | CLI/Rust coordina; SCM y systemd ejecutan. | `status` no arranca ni repara WSL. `start` respeta la propiedad y la versión aplicada; `stop` respeta la intención aunque el servicio se recupere o reinicie. Repetir la instalación no rota identidad. Retirada conserva WSL, PKI y datos y quita solo lo propio. |

**Barrera de preflight:** una presencia de `wsl.exe`, PATH o una distro personal no demuestran que WSL2 esté utilizable. Distinguir requisitos observables antes de instalar de la importación real bajo la identidad dedicada, que se comprueba en bootstrap. El MSI no puede prometer que una importación posterior tendrá éxito. Un layout offline incompleto o alterado no se repara descargando archivos; una colisión de recursos no se arregla apropiándoselos.

## CLI y configuración con un solo dueño

| Operación | Contrato de beta.1 | No hace |
| --- | --- | --- |
| `gnx status` | Observación administrativa local: intención, identidad y fase Windows/WSL/PVE/LXC/Quetzal. Distingue detenido, no preparado, parcial y desconocido; salud HTTP solo cuando se observó. | No arranca, descarga, repara, adopta ni vuelve a aplicar configuración. |
| `gnx start` / `gnx stop` | Aplican intención al nodo verificado y delegan a mecanismos nativos. Distinguen petición aceptada de servicio listo. | No provisionan otro guest ni paran otras distros. |
| `gnx deploy-quetzal` | Perfil fijo después de una lectura saludable de PVE. Reserva VMID/recibo antes de crear; compara plantilla, propiedad y estado efectivo; con la misma entrada reconocida no duplica. | No acepta paths, shells, directivas ni `VMID` arbitrarios del cliente; no expone una API administrativa HTTP ni una CLI genérica de cluster. |
| Mantenimiento MSI | Actualización hacia adelante de la misma familia y retirada conservadora verificada. | No migra 0.0.43, no purga, no ejecuta `wsl --unregister` como desinstalación. |

Mostrar fallo discriminable y siguiente acción sin volcar tokens, logs brutos o configuraciones privadas. Un proceso terminado sin confirmación nativa deja resultado desconocido; no convertirlo en ausencia ni éxito. No mantener una segunda implementación para consola o scripts.

## Incrementos siguientes y correspondencia de features

Cada corte incorpora solo sus archivos y su gate. El arranque técnico de B0 puede correr en paralelo a la estructura de MSI; no se necesita esperar toda B0 para probar preflight, empaquetado o la importación dedicada. No llamar a un corte intermedio «release» ni promover Latest por haber cerrado solo Windows.

| Corte | Entrega concreta | Registro | Comprobación nueva |
| --- | --- | --- | --- |
| C1 · Windows + WSL | MSI/Burn, preflight, servicio/pipe, raíz Trixie dedicada y acciones mínimas. | WIN-01–07, IMG-01/02 | Windows limpio con WSL ausente: fallo sin efectos. Windows preparado: importación propia, firma/manifiesto, `status` no arranca y `start/stop` observables. Instalación sin internet. |
| C2 · Nodo Trixie | Seed Podman, Caddy y PKI, imagen propia PVE, almacenamiento de directorio, puente privado y target WSL. | IMG-03, IMG-04, RED-01–03 | HTTPS de loopback verifica identidad; `pvesh`/`pct` observan el nodo único, y el laboratorio puede crear y detener un guest propio sin tocar otras distros. Comprobar qué permisos compute requiere realmente. |
| C3 · Stack fijo | LXC Trixie no privilegiado, config propia y seed offline; Runtime nativo y Access en Quadlet separado. | LXC-01, QTZ-01–05 | KVM real desde Runtime, TAP/firewall/discos bajo el perfil acordado, dos escritorios y rechazo/retirada de acceso; si KVM falla, no sustituir Runtime por un host externo sin decisión explícita. |
| C4 · Continuidad y entrega | Reinstalación, upgrade hacia adelante con artefactos de esta serie, retirada conservadora y backup/restauración. | OPS-01/02/07, REL-01/02 | Comparar SID/GUID/VMID/CA y datos sintéticos; aceptar el instalable exacto y sus hashes. Solo después: tag y Latest. No instalar ni migrar la serie 0.0.x. |

### Qué significa PVE «de cluster» en el primer corte

Un **nodo PVE único** con su configuración nativa de nodo (`pmxcfs` y vistas `pvesh`), almacenamiento y `pct` verificados. Usar rutas/recursos nativos de PVE para inspección, no crear otra base de estado de cluster ni depender de que `/cluster/resources` devuelva algo para declarar el guest sano. No ejecutar alta de peers, Corosync multi-nodo, quorum compartido, migración o HA. Tener dos instancias de laboratorio para comparar tampoco constituye un cluster. Si después se pide clustering real, identidad, red, almacenamiento compartido y quorum se aprueban aparte.

## Semántica de publicación

`release/0.2.0-beta.1` es una rama temporal para integrar cambios trazables. `v0.2.0-beta.1` es el tag reservado para los bytes aceptados. Primera familia MSI `0.2.1`, separada del legado. El candidato puede existir en un borrador; `/releases/latest` se mueve **una vez** al publicar los assets exactos verificados como release regular cuyo nombre deja claro beta. No subir un ejecutable provisional, ni sustituir assets ya descargados. Pages publica solo documentación de `main`, nunca el contenido ejecutable de esta rama.
