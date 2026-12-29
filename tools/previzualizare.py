#!/usr/bin/env python3
"""Construiește previzualizare/index.html: pagina reală, într-un singur fișier, cu date inventate în memorie.

Fără Supabase, fără config.js și fără nicio cerere în rețea. Fonturile și fotografiile sunt cele ale portalului, puse în pagină. Datele stau în tools/previzualizare_date.js.
Se rulează după tools/pagina.py:
    python3 tools/previzualizare.py
"""
import base64
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CSP = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; form-action 'none'; base-uri 'none'"
STIL = """
  .demo-bara { position: sticky; top: 0; z-index: 60; display: flex; align-items: center; gap: 6px; height: 44px; padding: 0 12px; background: var(--negru); color: #a1a1a8; font-size: .85rem; }
  .demo-bara b { margin-right: auto; white-space: nowrap; font-weight: 500; } .demo-bara :is(button, select) { height: 34px; min-height: 34px; padding: 0 10px; border: 0; border-radius: 10px; background: #232326; color: #fff; font-size: .85rem !important; }
  .demo-bara button { white-space: nowrap; } .demo-bara button:enabled { background: #fff; color: var(--ink); } .demo-bara button:disabled { border: 0; background: none; padding: 0 2px; opacity: 1; } .demo-bara select { flex: 0 1 164px; min-width: 0; padding: 0 6px; }
  header.top, .filterbar { top: 44px !important; } .meniu-lat:not(.deschis) { top: 120px !important; height: calc(100vh - 120px); } :is(#cdUndo, #clUndo) .ac-undo { top: calc(108px + env(safe-area-inset-top)); }
  @media screen and (max-width: 900px) { body.are-bara-jos:has(#acum) #toast { top: calc(108px + env(safe-area-inset-top)); } body.are-bara-jos #app:not(.hidden) { min-height: calc(100vh - 44px); min-height: calc(100dvh - 44px); } }
  .cd-sursa::after { content: ' · cifre demo, inventate'; } #clopotel { display: none !important; }
  .demo-qr { display: grid; place-items: center; width: 132px; height: 132px; margin: 4px auto 16px; border: 6px solid var(--ink); background: #fff; font: 600 1.6rem 'Montserrat', sans-serif; }
"""
# Fonturile portalului (Montserrat și Roboto, licențe libere), puse în pagină: previzualizarea nu cere nimic din rețea.
LITERE = {"latin": "U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD",
          "latin-ext": "U+0100-02BA, U+02BD-02C5, U+02C7-02CC, U+02CE-02D7, U+02DD-02FF, U+1D00-1DBF, U+1E00-1E9F, U+1EF2-1EFF, U+2020, U+20A0-20AB, U+20AD-20C4, U+2113, U+2C60-2C7F, U+A720-A7FF"}


def data(cale, fel):
    return f"data:{fel};base64," + base64.b64encode(cale.read_bytes()).decode()


def fonturi():
    return "  /* Montserrat: Copyright 2011 The Montserrat Project Authors; Roboto: Copyright 2011 The Roboto Project Authors; Bebas Neue: Copyright 2010 Dharma Type; Nunito Sans: Copyright 2016 The Nunito Sans Project Authors. SIL Open Font License 1.1, https://openfontlicense.org; textul întreg: tools/fonturi/OFL-*.txt */\n" + "".join(f"  @font-face {{ font-family: '{f}'; font-weight: {g}; font-display: block; src: url({data(ROOT / 'tools' / 'fonturi' / f'{f.replace(" ", "")}-{s}.woff2', 'font/woff2')}) format('woff2'); unicode-range: {u}; }}\n"
                   for f, g in (("Montserrat", "400 600"), ("Roboto", "300 500"), ("Bebas Neue", "400"), ("Nunito Sans", "400 700")) for s, u in LITERE.items())


BARA = '<div class="demo-bara" role="region" aria-label="Previzualizare"><b>Date inventate</b><button type="button" id="demoOra" disabled></button><select id="demoRol" aria-label="Rolul încercat"></select></div>'


def schimba(text, vechi, nou, de_cate_ori=1):
    """Înlocuiește exact: dacă pagina s-a schimbat și locul nu mai e, construirea se oprește, nu iese o previzualizare stricată."""
    if text.count(vechi) != de_cate_ori:
        sys.exit(f"EROARE: am găsit de {text.count(vechi)} ori, nu de {de_cate_ori}: {vechi[:80]}")
    return text.replace(vechi, nou)


def main():
    h = (ROOT / "index.html").read_text(encoding="utf-8")
    poze = {p.stem: data(p, "image/jpeg") for p in sorted((ROOT / "assets" / "img").glob("*.jpg"))}
    date = (ROOT / "tools" / "previzualizare_date.js").read_text(encoding="utf-8")
    h = re.sub(r'<script src="[^"]+"></script>\n?', "", h)
    h = re.sub(r'<link rel="(?:manifest|apple-touch-icon|preconnect|stylesheet)"[^>]*>\n?', "", h)
    h = re.sub(r'<link href="https?:[^>]*>\n?', "", h)
    h = re.sub(r'<img src="assets/img/([\w-]+)\.jpg"', lambda m: f'<img src="{poze[m[1]]}"', h)
    h = schimba(h, "const FOTO = { ", "const FOTO = { centru: 'croissant', parc: 'patiserie-logo', gara: 'franzela', laborator: 'paine-cos', ")
    h = schimba(h, "const IMG = n => `assets/img/${n}.jpg`;", "const POZE_DEMO = " + json.dumps(poze) + ";\nconst IMG = n => POZE_DEMO[n];")
    h = schimba(h, "function route() {\n", "function route() {\n  if (DEMO.pagina()) return;\n")
    h = schimba(h, "async function scaneaza(ce) {", "async function scaneaza(ce) {\n  return DEMO.qr(ce);")
    h = h.replace("location.replace('#", "DEMO.mergi('#").replace("history.replaceState(", "DEMO.inlocuieste(")
    h = h.replace("'serviceWorker' in navigator", "false")   # fără notificări și fără sw.js
    h = re.sub(r"<title>(.*?)</title>", r"<title>Previzualizare · date inventate</title>", h, count=1)
    h = re.sub(r"(<head>|<meta charset=[^>]*>)", lambda m: m[0] + f'\n<meta http-equiv="Content-Security-Policy" content="{CSP}">', h, count=1)
    i = h.rindex("</style>", 0, h.index("</head>\n<body>"))
    h = h[:i] + fonturi() + STIL + h[i:]
    h = schimba(h, "</head>\n<body>", "</head>\n<body>\n" + BARA + "\n<script>\n" + date.replace("</script", "<\\/script") + "</script>")
    ramase = re.findall(r'<(?:script|link|img|iframe)[^>]+(?:src|href)="(?!data:|\$|#)[^"]+"', h)
    if ramase:
        sys.exit("EROARE: au rămas fișiere din afară: " + ", ".join(ramase[:5]))
    out = ROOT / "previzualizare" / "index.html"
    out.parent.mkdir(exist_ok=True)
    out.write_text(h, encoding="utf-8")
    print(f"previzualizare/index.html scris ({len(h) // 1024} KB).")


if __name__ == "__main__":
    main()
