#!/usr/bin/env python3
"""Construiește previzualizare/index.html: pagina reală, într-un singur fișier, cu date inventate în memorie.

Fără Supabase, fără config.js, fără fotografii și fără nicio cerere în rețea. Datele stau în tools/previzualizare_date.js.
Se rulează după tools/pagina.py:
    python3 tools/previzualizare.py
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CSP = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; form-action 'none'; base-uri 'none'"
STIL = """
  .demo-bara { position: sticky; top: 0; z-index: 60; display: flex; align-items: center; gap: 6px; height: 44px; padding: 0 10px; background: #2c2c2e; color: #fff; font-size: .82rem; }
  .demo-bara b { margin-right: auto; white-space: nowrap; font-weight: 600; } .demo-bara :is(button, select) { height: 34px; min-height: 34px; padding: 0 10px; border: 0; border-radius: 10px; background: #48484a; color: #fff; font-size: .82rem !important; }
  .demo-bara button { white-space: nowrap; font-weight: 600; } .demo-bara button:enabled { background: #ffd9a8; color: #3a2006; } .demo-bara button:disabled { background: none; padding: 0 2px; opacity: 1; } .demo-bara select { flex: 0 1 164px; min-width: 0; padding: 0 6px; } .demo-bara :focus-visible { outline-color: #ffd9a8; }
  header.top, .filterbar, .meniu-lat { top: 44px !important; } #cdUndo .ac-undo, body.are-bara-jos:has(#acum) #toast { top: calc(102px + env(safe-area-inset-top)); }
  @media screen and (max-width: 900px) { body.are-bara-jos #app:not(.hidden) { min-height: calc(100vh - 44px); min-height: calc(100dvh - 44px); } }
  .cd-sursa::after { content: ' · cifre demo, inventate'; } #clopotel { display: none !important; }
  .demo-qr { display: grid; place-items: center; width: 132px; height: 132px; margin: 4px auto 16px; border: 6px solid var(--ink); border-radius: 20px; background: #fff; font-size: 1.6rem; font-weight: 700; }
"""
BARA = '<div class="demo-bara" role="region" aria-label="Previzualizare"><b>Date inventate</b><button type="button" id="demoOra" disabled></button><select id="demoRol" aria-label="Rolul încercat"></select></div>'


def schimba(text, vechi, nou, de_cate_ori=1):
    """Înlocuiește exact: dacă pagina s-a schimbat și locul nu mai e, construirea se oprește, nu iese o previzualizare stricată."""
    if text.count(vechi) != de_cate_ori:
        sys.exit(f"EROARE: am găsit de {text.count(vechi)} ori, nu de {de_cate_ori}: {vechi[:80]}")
    return text.replace(vechi, nou)


def main():
    h = (ROOT / "index.html").read_text(encoding="utf-8")
    date = (ROOT / "tools" / "previzualizare_date.js").read_text(encoding="utf-8")
    h = re.sub(r'<script src="[^"]+"></script>\n?', "", h)
    h = re.sub(r'<link rel="(?:manifest|apple-touch-icon|preconnect|stylesheet)"[^>]*>\n?', "", h)
    h = re.sub(r'<link href="https?:[^>]*>\n?', "", h)
    h = re.sub(r'<figure class="lock-photo">.*?</figure>', '<figure class="lock-photo"></figure>', h, flags=re.S)
    h = schimba(h, "const IMG = n => `assets/img/${n}.jpg`;", "const IMG = n => DEMO.img(n);")
    h = schimba(h, "function route() {\n", "function route() {\n  if (DEMO.pagina()) return;\n")
    h = schimba(h, "async function scaneaza(ce) {", "async function scaneaza(ce) {\n  return DEMO.qr(ce);")
    h = h.replace("location.replace('#", "DEMO.mergi('#").replace("history.replaceState(", "DEMO.inlocuieste(")
    h = h.replace("'serviceWorker' in navigator", "false")   # fără notificări și fără sw.js
    h = re.sub(r"<title>(.*?)</title>", r"<title>Previzualizare · date inventate</title>", h, count=1)
    h = re.sub(r"(<head>|<meta charset=[^>]*>)", lambda m: m[0] + f'\n<meta http-equiv="Content-Security-Policy" content="{CSP}">', h, count=1)
    i = h.rindex("</style>", 0, h.index("</head>\n<body>"))
    h = h[:i] + STIL + h[i:]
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
