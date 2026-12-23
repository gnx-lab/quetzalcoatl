"""Validate and export the static documentation, without third-party packages."""

import argparse
from collections import defaultdict
from html import escape
from html.parser import HTMLParser
from pathlib import Path
import re
from string import Template
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "src"
PAGES = {
    "index.html": ("Visión general", "Qué hace Quetzalcóatl y cuál es el alcance del nodo privado."),
    "capacidades.html": ("Capacidades", "Inventario de capacidades, su estado y sus límites."),
    "arquitectura.html": ("Arquitectura", "Recorrido desde el instalador Windows hasta el escritorio Quetzal."),
    "validacion.html": ("Validación", "Entrega offline, gates de aceptación y publicación beta."),
}
PREVIOUS = "lean-01.html"
BETA_PREVIEW = "https://gnx-lab.github.io/quetzalcoatl/beta/"
EDITIONS = {"index.html": "MVP lean · main", BETA_PREVIEW: "0.2.0-beta.1 · borrador"}
ASSETS = ("brand.css", "site.js", "logo.webp", "evidencia-desktop.webp", "evidencia-mobile.webp")
STATES = ("Base propuesta", "Prueba decisiva", "Histórico", "Exploración", "Verificado")
HEADER = "| ID | Área | Estado | Capacidad | Comportamiento | Contexto de uso |"


def read(name):
    return (ROOT / name).read_text(encoding="utf-8")


def template(name):
    return (SOURCE / f"{Path(name).stem}.tmpl").read_text(encoding="utf-8")


def catalog():
    rows = [line for line in read("../CAPACIDADES.md").splitlines() if line.startswith("|")]
    if len(rows) < 3 or rows[0] != HEADER or rows[1] != "| --- | --- | --- | --- | --- | --- |":
        raise ValueError("Encabezado inválido en CAPACIDADES.md")
    groups = defaultdict(list)
    seen = set()
    for row in rows[2:]:
        fields = row.split("|")
        if len(fields) != 8 or fields[-1]:
            raise ValueError(f"Fila del registro inválida: {row}")
        key, area, state, name, text, context = (field.strip() for field in fields[1:-1])
        if (not re.fullmatch(r"[A-Z]+-\d{2}", key) or key in seen or state not in STATES
                or not all((area, name, text, context))):
            raise ValueError(f"Capacidad inválida o duplicada: {row}")
        seen.add(key)
        groups[area].append((key, state, name, text, context))
    return groups, len(seen)


def selector(label, kind, items):
    options = [("", "Todas" if kind == "area" else "Todos"), *((item, item) for item in items)]
    buttons = "".join(
        f'<button type="button" data-kind="{kind}" data-value="{escape(value)}" '
        f'aria-pressed="{str(not value).lower()}">{escape(text)}</button>'
        for value, text in options
    )
    return f'<fieldset><legend>{label}</legend><div class="choices">{buttons}</div></fieldset>'


def catalog_html():
    groups, count = catalog()
    sections = []
    for number, (area, features) in enumerate(groups.items(), 1):
        cards = []
        for key, state, name, text, context in features:
            evidence = '<a href="validacion.html#evidencia">Ver captura y prueba →</a>' if key == "REL-03" else ""
            cards.append(
                f'<article class="feature" id="{key.lower()}" data-state="{escape(state)}">'
                f'<p class="eyebrow"><span class="feature-id">{key}</span>'
                f'<span class="state">{escape(state)}</span></p><h4>{escape(name)}</h4>'
                f'<p>{escape(text)}</p><p class="context">{escape(context)}</p>{evidence}</article>'
            )
        sections.append(
            f'<section class="group" data-area="{escape(area)}" aria-labelledby="area-{number}">'
            f'<h3 id="area-{number}">{escape(area)}</h3><div class="tiles">{"".join(cards)}</div></section>'
        )
    filters = selector("Área", "area", groups) + selector("Estado", "state", STATES)
    return Template(template("capacidades.html")).substitute(count=count, groups="\n".join(sections), filters=filters)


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
        content = catalog_html() if name == "capacidades.html" else template(name)
        label = "Corte inicial · archivo" if name == PREVIOUS else EDITIONS[edition]
        files[name] = layout.substitute(title=title, description=description, edition=label,
                                        editions="\n".join(editions), navigation="\n".join(navigation),
                                        content=content)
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
            if url == BETA_PREVIEW:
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
