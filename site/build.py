"""Build the documentation site from the README files into the directory in argv[1]."""
import pathlib
import sys

import markdown

root = pathlib.Path(__file__).resolve().parent.parent
out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)

PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<style>
body {{ max-width: 52rem; margin: 2rem auto; padding: 0 1rem; font: 16px/1.55 system-ui, sans-serif; }}
pre {{ background: #f3f3f3; padding: .8rem; overflow-x: auto; }}
code {{ font-family: ui-monospace, monospace; }}
table {{ border-collapse: collapse; }} td, th {{ border: 1px solid #ccc; padding: .3rem .6rem; }}
nav a {{ margin-right: 1rem; }}
</style></head><body>
<nav><a href="{prefix}index.html">FreeUnit charts</a>{nav}</nav>
{body}
</body></html>
"""


def render(src, dst, title, prefix, nav):
    html = markdown.markdown(src.read_text(), extensions=["fenced_code", "tables"])
    html = html.replace('href="charts/freeunit"', 'href="freeunit/index.html"')
    html = html.replace('href="LICENSE"',
                        'href="https://github.com/freeunitorg/charts/blob/main/LICENSE"')
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(PAGE.format(title=title, body=html, prefix=prefix, nav=nav))


charts = sorted(p.parent.name for p in (root / "charts").glob("*/Chart.yaml"))
nav = "".join(f'<a href="{c}/index.html">{c}</a>' for c in charts)
render(root / "README.md", out / "index.html", "FreeUnit Helm charts", "", nav)
for c in charts:
    render(root / "charts" / c / "README.md", out / c / "index.html",
           f"{c} chart", "../", nav.replace('href="', 'href="../'))
print("built", ["index.html"] + [f"{c}/index.html" for c in charts])
