# Quetzalcóatl · GNX Lab

- Este repositorio (`gnx-lab/quetzalcoatl`) es dueño de Setup, WSL2, PVE OCI, el LXC del Runtime y la aceptación instalada. `gnx-lab/quetzal` es dueño de Runtime, Access, SDK e invitaciones; `gnx-lab/gnx-hybrid` es dueño del binario `fungi`. No trasladar código ni seguimiento a `gnx-node` o a upstream.
- Los contratos y la evidencia viven en `docs/local/src/`; actualiza el catálogo HTML de capacidades y la validación, no abras un registro paralelo en Markdown. macOS no es requisito del fork ni de B3. Las plataformas vigentes son Linux y Windows.
- B3 requiere Podman y solo los Quadlets de PVE OCI, Caddy y Quetzal. El Runtime corre en su propio LXC. Caddy mantiene el panel administrativo; el invitado usa Fungi con permiso para un visor, sin `device trust`. No restaures Tailscale, stacks heredados, Docker Engine ni una instalación nativa de PVE en WSL.
- Distingue un laboratorio con discos existentes de un Setup candidato bajo su identidad técnica. No declares B3 instalado sin verificar ese recorrido. No borres distribuciones, discos ni estado de laboratorio para demostrar aislamiento.
- Conserva los cambios ajenos y las ramas legacy. No publiques ni cambies de destino por inferencia.
