# Quetzalcóatl

Nodo privado para operar Quetzal desde Windows. El proyecto conserva la instalación Windows, el control local privilegiado, una WSL2 dedicada, HTTPS administrado y workloads con Quadlets. El MVP reduce eso a Debian 13, Proxmox en WSL y un solo stack Quetzal en LXC. No hay instalador beta aceptado: **KVM dentro del LXC sigue siendo bloqueante**.

| Leer | Para qué |
| --- | --- |
| [Proyecto 360° en GitHub Pages](https://gnx-lab.github.io/quetzalcoatl/) | MVP actual, edición lean anterior, inventario filtrable, arquitectura y validación. |
| [MVP](MVP.md) | Contrato de construcción, controles, pruebas y publicación. |
| [Registro de capacidades](CAPACIDADES.md) | Inventario amplio de 0.0.43, las dependencias Quetzal y su disposición. |
| [Arquitectura](arquitectura.md) · [Datos y seguridad](datos-y-seguridad.md) | Fronteras y responsabilidades de cada capa. |
| [Plan](plan.md) · [Contribuir](CONTRIBUIR.md) | Orden de trabajo, verificación, exportación local y ramas. |
| [Auditoría anterior](auditoria.md) | Resultado de la revisión estática que precedió al diseño. No se distribuye en Pages. |

## Ver el sitio sin conexión

```sh
python docs/local/build.py --export sitio-quetzalcoatl
```

La ruta de salida debe ser nueva. Abre `sitio-quetzalcoatl/index.html`. El selector enlaza el **MVP lean de `main`** y el **borrador de `release/0.2.0-beta.1`**; no son versiones instalables. La otra edición se consulta en Pages.

Para refrescar el borrador después de actualizar la rama, ejecuta el workflow `Documentation Pages` en `main`. Publica los HTML generados y los recursos estáticos de la rama bajo `/beta/`, sin ejecutarla ni publicar un instalador.
