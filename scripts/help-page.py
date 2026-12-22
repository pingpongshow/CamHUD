"""Turns the documentation into one page for the app's Help menu."""
import html, os, re, sys
docs, out = sys.argv[1:3]
pages = ["guide.md", "gauges.md", "layouts.md", "data-files.md"]
def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"!\[([^\]]*)\]\(([^)]+)\)", r'<img alt="\1" src="\2">', s)
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", lambda m: f'<a href="#{m[2][:-3]}">{m[1]}</a>' if m[2] in pages else f'<a href="#{key}-{m[2][1:]}">{m[1]}</a>' if m[2][0] == "#" else m[1], s)
    return re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
body, nav = [], []
for page in pages:
    lines, i, key = open(os.path.join(docs, page), encoding="utf-8").read().split("\n"), 0, page[:-3]
    body.append(f'<section id="{key}">')
    while i < len(lines):
        l = lines[i]
        if l.startswith("```"):
            j = i + 1
            while not lines[j].startswith("```"): j += 1
            body.append("<pre>" + html.escape("\n".join(lines[i + 1:j])) + "</pre>"); i = j + 1
        elif m := re.match(r"(#+) (.*)", l):
            n, a = len(m[1]), f"{key}-{re.sub('[^a-z0-9]+', '-', m[2].lower())}"
            if n == 1: nav.append(f'<a class="top" href="#{key}">{m[2]}</a>')
            elif n == 2: nav.append(f'<a href="#{a}">{m[2]}</a>')
            body.append(f'<h{n} id="{a}">{inline(m[2])}</h{n}>'); i += 1
        elif l.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"): rows.append([c.strip() for c in lines[i].strip("|").split("|")]); i += 1
            body.append("<div class=wide><table><tr>" + "".join(f"<th>{inline(c)}</th>" for c in rows[0]) + "</tr>" + "".join("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in r) + "</tr>" for r in rows[2:]) + "</table></div>")
        elif re.match(r"- |\d+\. ", l):
            tag = "ul" if l[0] == "-" else "ol"; items = []
            while i < len(lines) and re.match(r"- |\d+\. ", lines[i]): items.append(re.sub(r"^(- |\d+\. )", "", lines[i])); i += 1
            body.append(f"<{tag}>" + "".join(f"<li>{inline(x)}</li>" for x in items) + f"</{tag}>")
        else:
            if l.strip(): body.append(f"<p>{inline(l)}</p>")
            i += 1
    body.append("</section>")
css = """:root{color-scheme:light dark}body{font:16px/1.55 -apple-system,sans-serif;margin:0;display:grid;grid-template-columns:230px minmax(0,1fr)}
nav{position:sticky;top:0;height:100vh;overflow:auto;padding:24px 16px;box-sizing:border-box;border-right:1px solid #8884;font-size:14px}nav a{display:block;color:inherit;text-decoration:none;padding:3px 8px;opacity:.8}nav a:hover{opacity:1}nav .top{font-weight:600;margin-top:14px;opacity:1}
main{max-width:860px;padding:24px 40px 80px}img{max-width:100%;border-radius:8px}section+section{border-top:1px solid #8884;margin-top:48px}table{border-collapse:collapse;font-size:14px}th,td{text-align:left;vertical-align:top;padding:7px 14px 7px 0;border-bottom:1px solid #8883}.wide{overflow-x:auto}code,pre{font-family:ui-monospace,monospace;font-size:.88em;background:#8882;border-radius:4px}code{padding:1px 4px}pre{padding:12px;overflow-x:auto}a{color:#c56a00}
@media(max-width:760px){body{display:block}nav{position:static;height:auto;border:0}main{padding:16px}}"""
open(out, "w", encoding="utf-8").write(f'<!DOCTYPE html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>CamHUD guide</title><style>{css}</style><nav>{"".join(nav)}</nav><main>{"".join(body)}</main></html>')
