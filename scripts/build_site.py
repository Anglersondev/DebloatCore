#!/usr/bin/env python3
"""Gera o site público (GitHub Pages) em docs/. Uso: python3 scripts/build_site.py

O texto fica em scripts/site_content.py. A versão vem de AppIdentity.swift.
"""
import html
import json
import re
from pathlib import Path

from site_content import FAQ, GUIDES, HOME, UI

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs"
BASE = "https://anglersondev.github.io/DebloatCore/"
REPO = "https://github.com/Anglersondev/DebloatCore"
UPDATED = "2026-12-22"

identity = (ROOT / "Sources/MacVeyraCore/Identity/AppIdentity.swift").read_text()
VERSION = re.sub(r"\.0$", "", re.search(r'version = "([^"]+)"', identity)[1])
TAG = f"v{VERSION}-build{re.search(r'updateSequence = (\d+)', identity)[1]}"
DMG = f"{REPO}/releases/download/{TAG}/DebloatCore-{VERSION}.dmg"
RELEASE = f"{REPO}/releases/tag/{TAG}"


def path_of(lang, key):
    slug = GUIDES[key][lang]["slug"] + "/" if key else ""
    return ("pt/" if lang == "pt" else "") + slug


def plain(text):
    return html.unescape(re.sub(r"<[^>]+>", "", text))


def render(lang, key):
    ui, page = UI[lang], GUIDES[key][lang] if key else HOME[lang]
    path = path_of(lang, key)
    up = "../" * path.count("/")
    fill = lambda s: (s.replace("{dmg}", DMG).replace("{release}", RELEASE).replace("{version}", VERSION)
                      .replace("{repo}", REPO).replace("{img}", up + "site/"))
    link = lambda l, k: up + path_of(l, k) or "./"
    url = BASE + path
    author = {"@type": "Person", "name": "Anglerson", "url": "https://anglerson.com.br/",
              "sameAs": ["https://github.com/Anglersondev"]}
    app = {"@type": "SoftwareApplication", "@id": BASE + "#app", "name": "DebloatCore", "url": BASE,
           "description": plain(HOME[lang]["description"]), "applicationCategory": "UtilitiesApplication",
           "operatingSystem": "macOS 14 or later", "processorRequirements": "Apple silicon",
           "softwareVersion": VERSION, "downloadUrl": DMG, "releaseNotes": RELEASE, "isAccessibleForFree": True,
           "inLanguage": ["en", "pt-BR"], "screenshot": BASE + "site/dashboard.webp", "image": BASE + "site/icon.png",
           "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}, "author": author, "sameAs": [REPO]}
    faq = FAQ[lang] if not key else page["faq"]
    graph = [app, {"@type": "FAQPage", "@id": url + "#faq", "inLanguage": ui["code"], "mainEntity": [
        {"@type": "Question", "name": plain(q), "acceptedAnswer": {"@type": "Answer", "text": plain(fill(a))}} for q, a in faq]}]
    if key:
        graph += [{"@type": "TechArticle", "@id": url + "#article", "headline": page["h1"], "description": page["description"],
                   "inLanguage": ui["code"], "datePublished": UPDATED, "dateModified": UPDATED, "author": author,
                   "image": BASE + "site/og.png", "mainEntityOfPage": url, "about": {"@id": BASE + "#app"}},
                  {"@type": "BreadcrumbList", "itemListElement": [
                      {"@type": "ListItem", "position": 1, "name": "DebloatCore", "item": BASE + path_of(lang, None)},
                      {"@type": "ListItem", "position": 2, "name": page["h1"], "item": url}]}]
    else:
        graph.append({"@type": "WebSite", "@id": BASE + "#site", "name": "DebloatCore", "url": BASE, "inLanguage": ["en", "pt-BR"]})
    nav = "".join(f'<a href="{link(lang, k)}"{" aria-current=page" if k == key else ""}>{GUIDES[k][lang]["nav"]}</a>' for k in GUIDES)
    other = "pt" if lang == "en" else "en"
    faq_html = f'<h2 id="faq">{ui["faq"]}</h2>' + "".join(f"<h3>{q}</h3><p>{fill(a)}</p>" for q, a in faq)
    guides = "".join(f'<li><a href="{link(lang, k)}">{GUIDES[k][lang]["h1"]}</a><span>{GUIDES[k][lang]["teaser"]}</span></li>'
                     for k in GUIDES if k != key)
    guides = f'<h2>{ui["guides"]}</h2><ul class="guides">{guides}</ul>'
    cta = (f'<div class="cta"><a class="btn" href="{DMG}">{fill(ui["download"])}</a>'
           f'<a href="{RELEASE}">{ui["notes"]}</a><a href="{REPO}">GitHub</a></div><p class="note">{ui["req"]}</p>')
    crumb = (f'<p class="crumb"><a href="{link(lang, None)}">DebloatCore</a> › {page["nav"]} · '
             f'<time datetime="{UPDATED}">{ui["updated"]}</time></p>') if key else ""
    if key:
        main = (f'{crumb}<div class="hero"><h1>{page["h1"]}</h1><p class="lead">{page["lead"]}</p></div>'
                f'{fill(page["body"])}{faq_html}<h2>{ui["get"]}</h2>{cta}{guides}')
    else:
        main = (f'<div class="hero"><h1>{page["h1"]}</h1><p class="lead">{page["lead"]}</p>{cta}</div>'
                f'{fill(page["body"])}{guides}{faq_html}')
    alternates = "".join(f'<link rel="alternate" hreflang="{code}" href="{BASE}{path_of(l, key)}">'
                         for code, l in (("en", "en"), ("pt-BR", "pt"), ("x-default", "en")))
    title, desc = html.escape(page["title"]), html.escape(page["description"])
    doc = f"""<!DOCTYPE html>
<html lang="{ui['code']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1">
<link rel="canonical" href="{url}">{alternates}
<meta property="og:type" content="{'article' if key else 'website'}">
<meta property="og:site_name" content="DebloatCore">
<meta property="og:locale" content="{'pt_BR' if lang == 'pt' else 'en_US'}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{BASE}site/og.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" type="image/png" href="{up}site/icon.png">
<link rel="stylesheet" href="{up}site/style.css">
<script type="application/ld+json">{json.dumps({"@context": "https://schema.org", "@graph": graph}, ensure_ascii=False).replace("</", "<\\/")}</script>
</head>
<body>
<header>
<a class="brand" href="{link(lang, None)}"><img src="{up}site/icon.png" width="34" height="34" alt="">DebloatCore</a>
<nav aria-label="{ui['menu']}">{nav}<a href="{link(other, key)}" hreflang="{UI[other]['code']}" lang="{UI[other]['code']}">{UI[other]['name']}</a></nav>
</header>
<main{' class="guide"' if key else ''}>
{main}
</main>
<footer><div><p>{ui['footer']}</p><p>{ui['trademark']}</p></div></footer>
</body>
</html>
"""
    target = OUT / path / "index.html"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(doc)
    return url


def llms():
    lines = ["# DebloatCore", "", "> " + plain(HOME["en"]["description"]), "",
             f"- Current version: {VERSION} ({TAG})", f"- Download: {DMG}", f"- Release notes: {RELEASE}", f"- Source code: {REPO}",
             "- Price: free, no account, no telemetry", "- Requirements: Apple silicon (M1 or later), macOS 14 Sonoma or later",
             "- Languages: English, Brazilian Portuguese", "- Developer: Anglerson (https://anglerson.com.br/)", ""]
    for lang, title in (("en", "Guides"), ("pt", "Guias em português")):
        lines += [f"## {title}", ""] + [f"- [{GUIDES[k][lang]['h1']}]({BASE}{path_of(lang, k)}): {GUIDES[k][lang]['description']}" for k in GUIDES] + [""]
    lines += ["## FAQ", ""]
    for q, a in FAQ["en"]:
        lines += [f"### {plain(q)}", "", plain(a.replace("{version}", VERSION)), ""]
    (OUT / "llms.txt").write_text("\n".join(lines))


urls = []
for key in [None, *GUIDES]:
    for lang in ("en", "pt"):
        urls.append((render(lang, key), key))
entries = "".join(
    f"<url><loc>{u}</loc><lastmod>{UPDATED}</lastmod>" + "".join(
        f'<xhtml:link rel="alternate" hreflang="{c}" href="{BASE}{path_of(l, k)}"/>' for c, l in (("en", "en"), ("pt-BR", "pt"))) + "</url>\n"
    for u, k in urls)
(OUT / "sitemap.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
                                 'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' + entries + "</urlset>\n")
llms()
(OUT / ".nojekyll").touch()
print("\n".join(u for u, _ in urls))
