# MVP · `v0.2.0-beta.1`

[Primeros pasos](../README.md) · [Registro](CAPACIDADES.md) · [Contribuir](CONTRIBUIR.md) · [Auditoría histórica](auditoria.md)

**Resultado esperado:** un nodo privado instalable offline en Windows 11 x64. Setup prepara la WSL2 Trixie dedicada; Caddy publica `app.gnx` localmente; Proxmox opera un LXC Trixie no privilegiado con Quetzal. La aceptación exige dos escritorios, control de salida acotado, propiedad de los recursos y conservación de datos en el mantenimiento. El candidato se diseña a partir de las garantías comprobables de 0.0.43; esa versión queda archivada.

## Arquitectura y datos

| Capa | Dueño y resultado | Qué se verifica |
| --- | --- | --- |
| Windows | Burn encadena un MSI. El servicio SCM usa un pipe administrativo tipado. La cuenta dedicada opera una WSL propia verificada por SID, GUID y ruta. | WSL2 y layout se comprueban antes de instalar; autenticación mutua del canal, `status` observacional y parada explícita preservada. |
| WSL2 Debian 13 | Rootfs propio, systemd y Quadlets Caddy/compute. La importación inicial y el resto del payload se verifican por separado tras transferencia local. | Operación offline con los bytes previstos. El userspace Trixie usa el kernel de WSL2; cuenta, manifiestos y configuración no sustituirán la verificación del entorno efectivo. |
| Caddy y confianza | CA persistente del nodo, HTTPS loopback `app.gnx` y origen separado del panel Quetzal. Se comprueba el upstream, el nombre y WebSocket. Windows recibe solo el certificado público de la CA. | Renovación, identidad TLS y retirada de confianza propia. La CRL firmada y su aplicación por el cliente se observan como hechos distintos. |
| Proxmox y LXC | Imagen PVE Trixie propia, un nodo, almacenamiento de directorio y red privada. `pct` opera el guest no privilegiado y su VMID queda ligado a un recibo. | Recuperación idempotente de estado propio. El panel/`pvesh` informa sobre PVE; el arranque del guest y Podman se observan por separado. |
| Quetzal | Runtime con systemd; Access en Quadlet separado. Runtime administra KVM, TAP, firewall, disco y snapshots. | KVM efectivo y dos microVMs dentro del guest real. Contraseñas VNC por sesión, operación del visor y retirada de publicación sin entregar credenciales administrativas. |

La administración SSH autenticada es un mecanismo normal del entorno VM cuando el operador la autoriza. Su identidad y exposición las gobierna el entorno; no es una ficha de producto ni depende de un VMID de laboratorio. La CLI de Quetzalcóatl sigue usando su canal administrativo local.

Persistir por capa: recibos Windows con ACL y protección de secretos; identidad y CA en WSL; VMID/almacenamiento en PVE; discos de sesión en Runtime. Preparar raíces WSL/LXC y OCI sin identidades clonadas. La copia de artefactos usa manifiesto confiable, allowlist, staging privado y verificación; intercambiar datos de usuario es un contrato separado. Conservar respaldo fuera del VHD, probar restauración en un destino autorizado y registrar evidencias sin tokens ni datos de usuarios.

## De la construcción a Latest

| Gate | Evidencia de la propia serie beta |
| --- | --- |
| B0 · Viabilidad | Windows, WSL, imagen PVE y LXC real. Observar KVM/TAP/red/disco y arrancar un primer escritorio desde el guest. Access contra un host externo es un piloto distinto. |
| B1 · Artefactos | Fijar insumos Debian, OCI y Quetzal, firmar layout offline, comprobar su integridad y extraer Burn para contrastar el MSI exacto. Medir espacio de staging. |
| B2 · Windows + WSL | Dos caminos: WSL2 ausente con fallo previo a mutaciones, y WSL2 listo con importación propia. Aceptar setup offline, permisos del pipe, `status`, `start/stop` y HTTPS. |
| B3 · Stack | Dos escritorios independientes bajo la topología aceptada; propiedad y estado conservados, salida temporal observable y revocación de acceso por servicio. |
| B4 · Mantenimiento | Reinstalar, actualizar candidatos de la misma familia, retirar publicación propia y restaurar un respaldo de datos sintéticos. |
| B5 · Publicación | Tag `v0.2.0-beta.1` en la revisión aceptada y GitHub Latest para esos mismos archivos. Nombre beta, flags de release pública y firma comprobada. Pages es independiente. |

Primer incremento: **Setup/MSI, preflight WSL2 y raíz dedicada**. El preflight y la importación pueden avanzar antes de cerrar KVM en PVE/LXC. Después: Caddy y un nodo PVE propio, Quetzal en el LXC y mantenimiento. La rama `release/0.2.0-beta.1` contiene el árbol destino, CLI y detalle de cortes. La numeración interna MSI propuesta es `0.2.1` para beta.1, con familia propia. Los binarios se mantienen fuera del árbol Git; una actualización publicada usa otro tag si cambian los bytes.

## Qué entra en la primera topología

Un host Windows, una WSL2 propia, un PVE, un LXC y un stack Quetzal. El paquete Linux x86_64 publicado por Quetzal se fija y verifica en el manifiesto del candidato; las observaciones previas de Quetzal sirven de línea base, no acreditan esta topología. Clustering multi-nodo, stacks de demostración, reset destructivo y migración desde 0.0.43 se conservan como contexto de alcance, fuera de este corte.
