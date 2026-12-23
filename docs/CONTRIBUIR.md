# Contribuir a Quetzalcóatl

[Primeros pasos](../README.md) · [MVP](MVP.md) · [Registro](CAPACIDADES.md)

## Ramas y PR

Adoptamos el [flujo de Quetzal](https://github.com/mayas-alas/quetzal/blob/caa046c850361344fe6aa436bdb360164138bbbc/CONTRIBUITE.md): **`main` es la única rama activa permanente**. `legacy` es una rama de archivo inmutable, no una base para cambios nuevos. Los borradores históricos [#4](https://github.com/mayas-alas/quetzalcoatl/pull/4) y [#5](https://github.com/mayas-alas/quetzalcoatl/pull/5) conservan sus ramas; no se fusionan contra el árbol documental.

| Prefijo | Trabajo |
| --- | --- |
| `docs/` | Revisión de Markdown o HTML. |
| `feat/`, `fix/` | Capacidad aprobada o corrección; no habilitan runtime en el corte documental. |
| `refactor/`, `perf/`, `test/` | Reorganización, rendimiento o evidencia automatizada, respectivamente. |
| `ci/`, `chore/` | Automatización o mantenimiento aprobado. |
| `release/` | Preparación temporal del candidato, con versión completa sin `v`. `release/0.2.0-beta.1` es la primera rama de construcción. |

Nombres cortos con minúsculas, números y guiones. Abrir cambios nuevos desde `origin/main` o desde la rama de release para un corte de esa beta. Un objetivo por PR: indicar qué se conserva, qué cambia y cómo se comprobó. Usar squash; retirar ramas integradas y podar referencias después. Mantener la rama de release mientras se construye y se acepta el candidato. No forzar `main`, la rama de release ni `legacy`. No borrar ramas con PR o trabajo local sin respaldo y decisión explícita.

Configurar `Hector <hector@email.gnx>` en este repositorio para los commits de mantenimiento de Hector. La identidad de autor no cuenta como firma criptográfica ni da por firmados los instaladores.

```sh
git fetch --prune origin
git switch --no-track -c docs/criterios-lxc origin/main
```

## Contrato de documentación

- `README.md` es la entrada para usuarios; `MVP.md` contiene arquitectura, alcance y aceptación; `CAPACIDADES.md` es la fuente del catálogo; `CONSTRUCCION.md` pertenece a la rama beta y guía la ejecución. Mantener la auditoría como registro histórico. Los HTML y recursos del sitio viven en `docs/local/`.
- Pages describe el proyecto sin depender de referencias externas ni del runtime. Su catálogo se genera del Markdown; no mantener un segundo inventario. El HTML exportado se puede leer sin JavaScript.
- Editar las plantillas `docs/local/src/*.tmpl` y regenerar los HTML con `python docs/local/build.py`; no editar las páginas generadas a mano. `--check --export RUTA_NUEVA` valida el catálogo y los enlaces, comprueba que los HTML están al día y exporta solo páginas y recursos públicos. Abrir `docs/local/index.html` en escritorio y móvil. GitHub Actions valida el PR y despliega desde `main`.
- No añadir runtime, binarios ni workflows de instalación en un PR documental. No publicar credenciales, información de instancias reales ni evidencias con datos privados.

## Marco de congruencia antes de implementar

1. **Identidad:** nombrar el servicio, recurso y dueño efectivos; una demo o un VMID específico no se convierte en producto.
2. **Frontera:** seguir origen, autenticación, operación, estado y fallo. Si el paso exige cambiar el aislamiento del diseño, detener y decidir antes de programar.
3. **Recorrido:** comprobar que README, MVP, ficha y UI describen el mismo paso y versión. Usar un responsable documental por afirmación y enlaces entre capas.
4. **Evidencia:** registrar revisión, artefacto y entorno observado. Verde solo para una prueba concreta; fuente histórica, maqueta y documentación verificada no equivalen a instalador probado.
5. **Entrega:** revisar HTML local y Pages en desktop/móvil; adjuntar capturas sintéticas. La captura prueba presentación, no KVM ni disponibilidad de un servicio.

## Archivo y recuperación del código

`legacy` conserva el árbol de [0.0.43](https://github.com/mayas-alas/quetzalcoatl/tree/e4af9d76743e99d8588349f98803a14b89d3fa63). Los tags `archive/pre-docs/<rama-anterior>` conservan las puntas exactas de las siete ramas auxiliares, incluso si no eran ancestros de `main`. Los tags de archivo no son releases. No se reescribió la historia: mantener `legacy` y tags preserva también acceso al código y binarios históricos.

```sh
git fetch https://github.com/mayas-alas/quetzalcoatl.git refs/heads/legacy
git show FETCH_HEAD:architecture.md
```
