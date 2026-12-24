#!/usr/bin/env python3
"""Construiește index.html din src/template.html (+ logo-ul).

Pagina nu mai conține date: după logare, le citește din Supabase, iar fiecare
utilizator primește doar ce îi permite rolul (Row Level Security).

Utilizare:
    python3 tools/pagina.py
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

if __name__ == "__main__":
    sablon = (ROOT / "src" / "template.html").read_text(encoding="utf-8")
    logo = (ROOT / "src" / "logo.svg").read_text(encoding="utf-8")
    # /*INCLUDE fisier*/ din șablon se înlocuiește cu src/fisier (interfața nouă stă în fișiere separate).
    import re
    sablon = re.sub(r"/\*INCLUDE ([\w.-]+)\*/", lambda m: (ROOT / "src" / m[1]).read_text(encoding="utf-8"), sablon)
    (ROOT / "index.html").write_text(sablon.replace("<!--LOGO-->", logo), encoding="utf-8")
    print("index.html scris.")

# Verifică sintaxa scriptului din pagină (dacă există node): o greșeală aici înseamnă pagină albă pentru toată echipa.
try:
    import re as _re, subprocess as _sp, tempfile as _tf, shutil as _sh
    if _sh.which('node'):
        _js = max(_re.findall(r'<script(?![^>]*src)[^>]*>(.*?)</script>', open('index.html', encoding='utf-8').read(), _re.S), key=len)
        with _tf.NamedTemporaryFile('w', suffix='.js', delete=False, encoding='utf-8') as _f: _f.write(_js)
        _r = _sp.run(['node', '--check', _f.name], capture_output=True, text=True)
        import collections as _co
        _dub = [k for k, v in _co.Counter(_re.findall(r'^(?:async )?function (\w+)\(', _js, _re.M)).items() if v > 1]
        if _dub: print('EROARE: funcții cu același nume (a doua o înlocuiește pe prima):', ', '.join(_dub)); raise SystemExit(1)
        print('Sintaxa scriptului: OK.' if _r.returncode == 0 else 'EROARE DE SINTAXĂ în scriptul paginii:\n' + _r.stderr[:800])
        if _r.returncode: raise SystemExit(1)
except SystemExit: raise
except Exception as _e: print('Sintaxa nu s-a putut verifica:', _e)
