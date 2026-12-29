"""Validate and export the static documentation, without third-party packages."""

import argparse
from html import escape
from html.parser import HTMLParser
from pathlib import Path
from string import Template
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "src"
PAGES = {
    "index.html": ("Visión general", "Qué hace Quetzalcóatl y cuál es el alcance del nodo privado."),
    "capacidades.html": ("Capacidades", "Inventario de capacidades, su estado y sus límites."),
    "arquitectura.html": ("Arquitectura", "Recorrido desde el instalador Windows hasta el escritorio Quetzal."),
    "validacion.html": ("Validación", "Entrega offline, gates de aceptación y publicación beta."),
    "implementacion.html": ("Implementación", "Árbol, insumos, actualizaciones y activación de workloads."),
    "contribuir.html": ("Contribuir", "Flujo de cambios y contrato documental."),
}
PREVIOUS = "lean-01.html"
MVP_SITE = "https://gnx-lab.github.io/quetzalcoatl/"
EDITIONS = {MVP_SITE: "MVP lean · main", "index.html": "0.2.0-beta.1 · borrador"}
ASSETS = ("brand.css",)
ARCHIVE = "https://github.com/gnx-lab/quetzalcoatl/blob/d4ea7b2f7299002b8de209345fe35c8e77fd6d04/"
LEGACY = "https://github.com/mayas-alas/quetzalcoatl/blob/e4af9d76743e99d8588349f98803a14b89d3fa63/"
REFERENCES = {
    "https://github.com/gnx-lab/quetzalcoatl/pull/2",
    "https://github.com/gnx-lab/quetzal/issues/2",
    "https://github.com/gnx-lab/gnx-hybrid/releases/tag/v0.8.2-rc.2",
    "https://github.com/mayas-alas/quetzal/issues/17",
    "https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie",
    "https://pve.proxmox.com/pve-docs/chapter-pvecm.html",
    "https://learn.microsoft.com/en-us/windows/wsl/wsl-config",
}
STATES = {
    "Verificado": "resultado observado en el alcance indicado",
    "Implementado": "presente en el código; sin aceptación en el entorno objetivo",
    "Prueba decisiva": "el resultado de esta prueba decide si avanzar",
    "Bloqueado": "no se puede aceptar hasta resolver el bloqueante indicado",
    "Base propuesta": "contrato de diseño; no acredita implementación",
    "Histórico": "referencia 0.0.43; no cuenta como avance de la beta",
    "Exploración": "investigación; sin compromiso de entrega",
}


def read(name):
    return (ROOT / name).read_text(encoding="utf-8")


def template(name):
    return (SOURCE / name).read_text(encoding="utf-8")


class Catalog(HTMLParser):
    def __init__(self):
        super().__init__()
        self.areas = {}
        self.states = dict.fromkeys(STATES, 0)
        self.count = 0

    def handle_starttag(self, tag, attributes):
        attrs = dict(attributes)
        if tag == "section" and "data-area" in attrs:
            self.areas[attrs["data-area"]] = None
        if tag == "article" and "feature" in attrs.get("class", "").split():
            state = attrs.get("data-state")
            if state not in STATES:
                raise ValueError(f"Estado desconocido en el catálogo: {state}")
            self.states[state] += 1
            self.count += 1


def selector(label, kind, items):
    controls = [f'<label><input type="radio" name="{kind}" checked> {"Todas" if kind == "area" else "Todos"}</label>']
    rules = []
    for index, item in enumerate(items, 1):
        control = f"filter-{kind}-{index}"
        value = escape(item)
        controls.append(f'<label><input type="radio" name="{kind}" id="{control}"> {value}</label>')
        matching = f'[data-{kind}="{value}"]'
        hidden = (
            f'.group:not({matching}, :has(.feature:target))' if kind == "area" else
            f'.group:not(:has({matching}, .feature:target)), '
            f'#registro:has(#{control}:checked) .feature:not({matching}, :target)'
        )
        rules.append(f"#registro:has(#{control}:checked) {hidden} {{ display: none; }}")
    return f'<fieldset><legend>{label}</legend><div class="choices">{"".join(controls)}</div></fieldset>', rules


def catalog_html():
    source = template("capacidades.html")
    catalog = Catalog()
    catalog.feed(source)
    catalog.close()
    area, area_rules = selector("Área", "area", catalog.areas)
    state, state_rules = selector("Estado", "state", (name for name, count in catalog.states.items() if count))
    legend = "\n  ".join(
        f'<span data-state="{state}"><strong>{state} ({catalog.states[state]})</strong> · {description}</span>'
        for state, description in STATES.items()
    )
    return (
        Template(source).substitute(count=catalog.count, filters=area + state, legend=legend),
        "<style>\n" + "\n".join(area_rules + state_rules) + "\n</style>",
    )


def render():
    layout = Template(template("layout.html"))
    files = {name: (ROOT / name).read_bytes() for name in ASSETS}
    previous = ("Corte inicial", "Primera edición del rediseño documental lean.")
    for name, (title, description) in {**PAGES, PREVIOUS: previous}.items():
        chapters = {PREVIOUS: previous} if name == PREVIOUS else PAGES
        navigation = []
        for number, (href, (label, _)) in enumerate(chapters.items(), 1):
            current = ' aria-current="page"' if href == name else ""
            navigation.append(f'<a href="{href}"{current}><span>{number:02}</span>{label}</a>')
        edition = PREVIOUS if name == PREVIOUS else "index.html"
        editions = []
        for href, label in EDITIONS.items():
            current = ' aria-current="true"' if href == edition else ""
            editions.append(f'<a href="{href}"{current}>{label}</a>')
        content, styles = catalog_html() if name == "capacidades.html" else (template(name), "")
        label = "Corte inicial · archivo" if name == PREVIOUS else EDITIONS[edition]
        files[name] = layout.substitute(title=title, description=description, edition=label,
                                        editions="\n".join(editions), navigation="\n".join(navigation),
                                        content=content, styles=styles)
    return files


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.links = []

    def handle_starttag(self, tag, attributes):
        values = dict(attributes)
        if "id" in values:
            key = values["id"]
            if key in self.ids:
                raise ValueError(f"ID HTML duplicado: {key}")
            self.ids.add(key)
        self.links.extend(values[name] for name in ("href", "src") if name in values)


def check(files):
    pages = {}
    for filename in (*PAGES, PREVIOUS):
        parser = Links()
        parser.feed(files[filename])
        parser.close()
        pages[filename] = parser
    for filename, parser in pages.items():
        for url in parser.links:
            if url == MVP_SITE or url in REFERENCES or url.startswith((ARCHIVE, LEGACY)):
                continue
            link = urlsplit(url)
            target = link.path or filename
            if (link.scheme or link.netloc or link.query or target not in files
                    or link.fragment and (target not in pages or link.fragment not in pages[target].ids)):
                raise ValueError(f"{filename}: recurso local o ancla inválida: {url}")
    return sum(len(page.links) for page in pages.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verificar que los HTML locales están actualizados")
    parser.add_argument("--export", type=Path, help="directorio nuevo para los archivos públicos")
    args = parser.parse_args()
    try:
        files = render()
        links = check(files)
        for name in (*PAGES, PREVIOUS):
            path = ROOT / name
            if args.check:
                if not path.is_file() or read(name) != files[name]:
                    raise ValueError(f"{name} está desactualizado; ejecuta python docs/local/build.py")
            elif not args.export:
                path.write_text(files[name], encoding="utf-8", newline="\n")
        if args.export:
            args.export.mkdir(parents=True, exist_ok=False)
            for name, text in files.items():
                (args.export / name).write_bytes(text.encode("utf-8") if isinstance(text, str) else text)
    except (ValueError, OSError) as error:
        parser.error(str(error))
    print(f"{len(PAGES) + 1} páginas, {len(ASSETS)} recursos y {links} enlaces locales verificados")


if __name__ == "__main__":
    main()
