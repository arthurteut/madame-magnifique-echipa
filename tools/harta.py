#!/usr/bin/env python3
"""Face datele hărții vizuale (harta.js) din docs/HARTA_SISTEMULUI.md.

Textul și desenul pleacă din același fișier: stările, pașii, RACI și listele se citesc din Markdown,
iar tools/harta/legaturi.json spune numai unde stă fiecare casetă și ce rând citește fiecare legătură.
Dacă un rând a fost redenumit, scriptul se oprește și spune care.

    python3 tools/harta.py DOSAR     scrie DOSAR/harta.js și DOSAR/index.html
"""
import json, pathlib, re, sys

from harta_desen import LAT, TEL, aseaza

RAD = pathlib.Path(__file__).resolve().parent.parent
# pe ecran apar numele clare; codurile rămân în fișier și în bază
NUME = [(r'AE \+ CB2B', 'Comenzi B2B'), (r'PP \+ B', 'Artizani'), (r'SP \+ DP|SP', 'Șef secție'), ('CB2B|AE', 'Comenzi B2B'), ('GM', 'Manager'),
        ('EC', 'Contabilitate'), ('RL', 'Responsabil magazin'), ('DEP|GD', 'Depozit'), ('LOG', 'Livrator'), ('ADM', 'Administrativ'), ('DP', 'Coordonator producție')]
STARI = {'live': 1, 'gata de pornire': 2, 'în lucru': 3, 'urmează': 4, 'legătură lipsă': 0, 'azi: manual': 5}


def curat(t):
    return re.sub(r'\[([^\]]+)\]\((https?:[^)]+)\)', r'\1', t.replace('`', '').replace('**', '')).strip()


def sus(t):
    return t[:1].upper() + t[1:]


def celule(rand):
    return [c.strip() for c in rand.strip().strip('|').split('|')]


def citeste(text):
    """{cheia capitolului: {titlu, text, tabele: [{cap, randuri}]}}"""
    cap, acum = {}, None
    linii = re.sub(r'<!--.*?-->\n?', '', text).splitlines()
    i = 0
    while i < len(linii):
        l = linii[i]
        m = re.match(r'#{2,3} (?:(\d(?:\.\d)?)\.? )?(.+)', l)
        if m:
            acum = cap[m[1] or m[2]] = {'titlu': curat(m[2]), 'text': [], 'tabele': []}
        elif l.startswith('|'):
            bloc = []
            while i < len(linii) and linii[i].startswith('|'):
                bloc.append(celule(linii[i]))
                i += 1
            for r in bloc:
                if len(r) != len(bloc[0]):
                    sys.exit(f'Rând cu alt număr de coloane: {r}')
            acum['tabele'].append({'cap': [curat(c) for c in bloc[0]], 'randuri': bloc[2:]})
            continue
        elif l.strip() and acum:
            acum['text'].append(l)
        i += 1
    return cap


def stari(celula):
    return [STARI[x] for x in re.findall(r'`\[([^\]]+)\]`', celula) if x in STARI]


def flux(celula):
    """Starea unei legături: 0 lipsește, 3 o face un om, 1 curge acum, 2 așteaptă."""
    s = stari(celula)
    return 0 if 0 in s else 3 if 5 in s else 1 if 1 in s else 2


def main(dosar):
    text = (RAD / 'docs/HARTA_SISTEMULUI.md').read_text()
    g = json.loads((RAD / 'tools/harta/legaturi.json').read_text())
    cap = citeste(text)

    def rand(cheie, nume):
        gasite = [(t, r) for t in cap[cheie]['tabele'] for r in t['randuri'] if curat(r[0]).startswith(nume)]
        if len(gasite) != 1:
            sys.exit(f'Capitolul {cheie}: rândul „{nume}” apare de {len(gasite)} ori. Corectează tools/harta/legaturi.json.')
        return gasite[0]

    def modul(cheie, r):
        s = stari(r[1])
        nume = curat(r[0])
        return [s[0] if s else 6, nume, curat(r[1])] + ([curat(r[2])] if len(r) > 2 else [])

    def nestabilite(cheie):
        l = [x for x in cap[cheie]['text'] if x.startswith('`de_stabilit`:')]
        return [p.strip() for x in l for p in curat(x)[len('de_stabilit:'):].rstrip('.').split(';')]

    out = {'data': re.search(r'Prima versiune: ([^,]+),', text)[1]}
    datele = re.findall(r'Stare la (\d+ \w+ \d{4})', text)
    luni = 'ianuarie februarie martie aprilie mai iunie iulie august septembrie octombrie noiembrie decembrie'.split()
    out['data'] = max(datele, key=lambda d: (int(d.split()[2]), luni.index(d.split()[1]), int(d.split()[0])))
    out['legenda'] = [[curat(r[0]), curat(r[1])] for r in cap['Cum se citește']['tabele'][0]['randuri']]

    out['casete'] = {}
    for k, c in g['casete'].items():
        stare, detaliu = None, ''
        if len(c) > 3:
            cheie, nume, *col = c[3].split('|')
            t, r = rand(cheie, nume)
            s = [x for cel in ([r[t['cap'].index(col[0])]] if col else r[1:]) for x in stari(cel)]
            stare = s[0] if s else 6
            detaliu = ' '.join(f'{h}: {curat(x)}.' for h, x in zip(t['cap'][1:], r[1:]) if h != 'Cine')
        out['casete'][k] = {'nume': c[0], 'sub': c[1], 'def': c[2], 'stare': stare, 'detaliu': detaliu,
                            'fel': next((f for f, l in g['fel'].items() if k in l.split()), 'd'), 'trepte': g['trepte'].get(k, [])}

    out['roluri'] = {}
    raci_cap = cap['3']['tabele'][0]
    folosite = set()
    for k, r in g['roluri'].items():
        randuri = [rand('1', n)[1] for n in r['tabel']]
        folosite |= {id(x) for x in randuri}
        ra = rand('3', r['raci'])[1]
        lista = lambda c: [p.strip() for p in curat(c).split(';')]
        st = [stari(x[4])[0] for x in randuri]
        out['roluri'][k] = {
            'randuri': [[stari(x[4])[0]] + [curat(y) for y in x] for x in randuri],
            'raci': [lista(ra[1]), lista(ra[2]), lista(ra[3]), curat(ra[4])],
            'stare': [{'titlu': cap[s]['titlu'], 'module': [modul(s, x) for x in cap[s]['tabele'][0]['randuri']],
                       'spec': next(iter(re.findall(r'\[Specificația\]\(([^)]+)\)', '\n'.join(cap[s]['text']))), ''),
                       'nestabilit': nestabilite(s)} for s in r['stare']]}
        out['casete'][k]['stare'] = min(st)
    if len(folosite) != len(cap['1']['tabele'][0]['randuri']):
        sys.exit('Un rol din capitolul 1 nu are loc pe hartă.')
    if len(raci_cap['randuri']) != len(g['roluri']):
        sys.exit('Un rol din capitolul 3 nu are loc pe hartă.')
    out['raciNota'] = curat(cap['3']['text'][0]).split('. ')[0] + '.'

    out['legaturi'], atinse = [], set()
    for a, b, ce, *refs in g['legaturi']:
        for x in (a, b):
            if x not in g['casete']:
                sys.exit(f'Legătura {a} > {b}: caseta {x} nu există.')
        for ref in refs:
            c, nume, *col = ref.split('|')
            atinse.add((c, rand(c, nume)[1][0]))
        c, nume, *col = refs[0].split('|')
        t, r = rand(c, nume)
        if c == '2.5':                    # două căi, câte o coloană; starea stă pe rândul „Azi”
            j = t['cap'].index(col[0])
            s, txt = flux(rand(c, 'Azi')[1][j]), [['', curat(r[j])]]
        else:
            j = t['cap'].index(col[0]) if col else next(i for i, h in enumerate(t['cap']) if h.startswith(('Azi', 'Stare')))
            s = flux(r[j])
            txt = [[h if h in ('Azi', 'Țintă', 'Ce se verifică', 'Dacă nu trece') else '', curat(x)] for h, x in list(zip(t['cap'], r))[1:] if h != 'Cine']
        out['legaturi'].append([a, b, ce, s, curat(r[0]), txt])
    poz = {f'{e[0]}>{e[1]}': i for i, e in enumerate(out['legaturi'])}
    out['trasee'] = {k: [n, [poz[x] for x in l.split()]] for k, (n, l) in g['trasee'].items()}
    if lipsa := set(range(len(poz))) - {i for _, l in out['trasee'].values() for i in l}:
        sys.exit(f"Legături fără traseu: {[out['legaturi'][i][:2] for i in lipsa]}")
    out['desen'] = {k: aseaza(g['asezare'][k], m, out['legaturi'], out['casete']) for k, m in (('lat', LAT), ('tel', TEL)) if k in g['asezare']}

    for cheie in ('2.1', '2.2', '2.3', '2.4', '2.5', '2.6', '2.7'):
        lipsa = [r[0] for r in cap[cheie]['tabele'][0]['randuri']
                 if (cheie, r[0]) not in atinse and curat(r[0]) not in ('Azi', 'Țintă', 'Starea structurii comune')
                 and not curat(r[0]).startswith('Program special')]
        if lipsa:
            sys.exit(f'Capitolul {cheie}: rânduri fără nicio legătură pe desen: {lipsa}')

    out['anunt'] = [[curat(x) for x in r] for r in cap['3']['tabele'][1]['randuri']]
    out['comune'] = [modul('5', r) for r in cap['5']['tabele'][0]['randuri']]
    out['diferente'] = [[curat(x) for x in r] for r in cap['7']['tabele'][0]['randuri']]
    grup = {}
    for std, ce, cine, unde, la, m in cap['6']['tabele'][0]['randuri']:
        # un pas care are numai țintă nu este construit: „urmează”
        grup.setdefault(curat(std), []).append([(stari(m) or [4])[0], sus(curat(ce)), f'{curat(cine)}. {sus(curat(unde))}. ' +
                                                 (f'La „Nu” anunță {curat(la)}' if '`' in la else f'La „Nu”: {curat(la)}')])
    praguri = [[6 if '`de_stabilit`' in v else None, curat(n), curat(v)] for n, v, *_ in cap['Pragurile']['tabele'][0]['randuri']]
    out['standarde'] = list(grup.items()) + [('Praguri', praguri)]

    text = json.dumps(out, ensure_ascii=False, indent=1)
    for cod, nume in NUME:
        text = re.sub(rf'(?<![\w/])(?:{cod})(?![\w/])', nume, text)
    d = pathlib.Path(dosar)
    d.mkdir(parents=True, exist_ok=True)
    (d / 'harta.js').write_text('// Făcut de tools/harta.py din docs/HARTA_SISTEMULUI.md. Nu se editează de mână.\nconst H=' +
                                text + ';\n')
    (d / 'index.html').write_text((RAD / 'tools/harta/index.html').read_text())
    v = [e[3] for e in out['legaturi']]
    print(f"{len(v)} legături: {v.count(1)} curg, {v.count(3)} manuale, {v.count(2)} așteaptă, {v.count(0)} lipsesc")


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else sys.exit(__doc__))
