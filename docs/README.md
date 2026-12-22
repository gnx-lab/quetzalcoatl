# Quetzalcóatl

Nodo privado para operar Quetzal desde Windows. El proyecto conserva la instalación Windows, el control local privilegiado, una WSL2 dedicada, HTTPS administrado y workloads con Quadlets. El MVP reduce eso a Debian 13, Proxmox en WSL y un solo stack Quetzal en LXC. No hay instalador beta aceptado: **KVM dentro del LXC sigue siendo bloqueante**.

| Leer | Para qué |
| --- | --- |
| [Proyecto 360° en GitHub Pages](https://gnx-lab.github.io/quetzalcoatl/) | MVP actual, edición lean anterior, inventario filtrable, arquitectura y validación. |
| [MVP](MVP.md) | Alcance y criterios que definen la primera beta. |
| [Qué vamos a construir](CONSTRUCCION.md) | Árbol destino, primer instalable Windows/Trixie, CLI, PVE y cortes incrementales vinculados al registro. |
| [Registro de capacidades](CAPACIDADES.md) | Inventario amplio de 0.0.43, las dependencias Quetzal y su disposición. |
| [Arquitectura](arquitectura.md) · [Datos y seguridad](datos-y-seguridad.md) | Fronteras y responsabilidades de cada capa. |
| [Plan](plan.md) · [Contribuir](CONTRIBUIR.md) | Orden de trabajo, verificación, exportación local y ramas. |
| [Auditoría anterior](auditoria.md) | Resultado de la revisión estática que precedió al diseño. No se distribuye en Pages. |

## Ver el sitio sin conexión

Abre `docs/local/index.html` en un navegador desde el checkout. Las páginas comparten `docs/local/brand.css`; mantén los archivos juntos. El selector identifica el **borrador documental de `release/0.2.0-beta.1`** y enlaza el **MVP lean de `main`** en Pages. No son versiones del instalador. La vista de archivos de GitHub muestra el código.

Si cambiaste las plantillas de `docs/local/src/` o el registro, regenera con `python docs/local/build.py`. Para copiar el sitio completo a una carpeta nueva, ejecuta `python docs/local/build.py --check --export sitio-quetzalcoatl`.
