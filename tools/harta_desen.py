"""Așază harta: fiecare casetă o singură dată, liniile în unghi drept, fără să treacă peste casete sau etichete.

Se folosește din tools/harta.py. Lucrează pe o rețea de pătrățele; fiecare linie își caută singură drumul
cel mai scurt, cu cât mai puține colțuri și încrucișări, apoi își pune eticheta pe un loc liber.
"""
import heapq
import os
import random

DIR = [(1, 0), (0, 1), (-1, 0), (0, -1)]


def latime(t, m):
    return sum(.33 if c in 'il.,\'jtfrI: ' else .86 if c in 'mwMW' else .57 for c in t) * m


def aseaza(a, m, legaturi, nume):
    """a = locurile, m = măsurile. Întoarce casetele, zonele, liniile și etichetele, în puncte."""
    P = m['P']                               # pasul rețelei, în puncte
    W, col, w, h = m['W'], m['col'], m['w'], m['h']
    gol, bara, x0 = m['gol'], m['bara'], m['x0']
    rand, y, zone = [], m['sus'], []
    ies = max(v[1] for v in a.values() if isinstance(v, list)) + 1
    for r in range(ies):
        z = next((z for z in m['zone'] if z[0] == r), None)
        if z:
            if zone:
                zone[-1][2] = y
            zone.append([z[1], y, 0])
            y += m['titlu']
        rand.append(y)
        y += h + gol
    H = y + m.get('jos', 0)
    zone[-1][2] = H
    C = {}
    for k, v in a.items():
        if v == 'stanga':
            C[k] = [0, m['barasus'], bara, H - m['barasus']]
        elif v == 'dreapta':
            C[k] = [W - m['barad'], m['barasus'], m['barad'], H - m['barasus']]
        elif v == 'sus':
            C[k] = [m['mox'], 0, m['mow'], m['moh']]
        else:
            C[k] = [x0 + v[0] * col, rand[v[1]], w + (v[2] - 1 if len(v) > 2 else 0) * col, h]
    nx, ny = W // P + 1, H // P + 1
    zid = {}
    for k, (x, y, l, i) in C.items():
        for gx in range(x // P, (x + l) // P + 1):
            for gy in range(y // P, (y + i) // P + 1):
                zid[gx, gy] = k
    titluri = [(m['titlux'], z[1], latime(z[0], m['mt']) + 10, m['titlu'] - 4) for z in zone] if m['mt'] else []

    zona = lambda k: next(((z[1], z[2]) for z in zone if z[1] <= C[k][1] < z[2]), (0, m['moh']))

    def porti(k, celalalt):
        """Punctele de pe marginea casetei, cu direcția de ieșire. O bară lungă primește linia în dreptul etapei ei."""
        x, y, l, i = (v // P for v in C[k])
        if a[k] in ('stanga', 'dreapta'):
            s, j = zona(celalalt)
            for gy in range(max(y + 1, -(-s // P)), min(y + i, j // P)):
                yield (x + l, gy), 0
                yield (x, gy), 2
            return
        for gx in range(x + 1, x + l):
            yield (gx, y + i), 1
            yield (gx, y), 3
        for gy in range(y + 1, y + i):
            yield (x + l, gy), 0
            yield (x, gy), 2

    def cauta(a_, b, seg, noduri, et):
        """A*: seg = ce muchii sunt ocupate, noduri = ce linii trec prin fiecare punct, et = etichete puse."""
        tx = {p: (d + 2) % 4 for p, d in porti(b, a_) if p not in noduri}
        bx, by, bl, bi = (v // P for v in C[b])
        est = lambda x, y: max(bx - x, 0, x - bx - bl) + max(by - y, 0, y - by - bi)
        q, best, din = [], {}, {}
        for p, d in porti(a_, b):
            if p in noduri:
                continue
            s = (p, d)
            best[s] = 0
            heapq.heappush(q, (est(*p), 0, s))
        while q:
            f, g, s = heapq.heappop(q)
            if best[s] < g:
                continue
            (x, y), d = s
            if s in din and (x, y) in tx:
                dr = [s]
                while dr[-1] in din:
                    dr.append(din[dr[-1]])
                return g, [p for p, _ in dr[::-1]]
            for e in (range(4) if s in din else [d]):
                if (e + 2) % 4 == d:
                    continue
                n = (x + DIR[e][0], y + DIR[e][1])
                if not (0 <= n[0] < nx and 0 <= n[1] < ny):
                    continue
                if n in zid and not (n in tx and tx[n] == e):
                    continue
                if n in et or frozenset(((x, y), n)) in seg:
                    continue
                c = g + 1 + (m['colt'] if e != d else 0)
                if n in noduri:                    # numai încrucișare dreaptă, niciodată colț peste colț
                    if noduri[n] != {(e + 1) % 2}:
                        continue
                    c += m['cruce']
                if n not in tx:
                    for u in (1, 3):
                        v = (n[0] + DIR[(e + u) % 4][0], n[1] + DIR[(e + u) % 4][1])
                        if v in zid or (v in noduri and e % 2 in noduri[v]):
                            c += .6
                t = (n, e)
                # din punctul de încrucișare se merge numai drept
                if (x, y) in noduri and e != d and s in din:
                    continue
                if c < best.get(t, 1e9):
                    best[t] = c
                    din[t] = s
                    heapq.heappush(q, (c + est(*n), c, t))
        return None

    def ocupa(L):
        seg, nod, et = set(), {}, set()
        for i, l in L.items():
            for a_, b_ in zip(l['p'], l['p'][1:]):
                seg.add(frozenset((a_, b_)))
                o = 0 if a_[1] == b_[1] else 1
                nod.setdefault(a_, set()).add(o)
                nod.setdefault(b_, set()).add(o)
            if l['e']:
                x, y, lw, lh = l['e']
                for gx in range(int(-(-(x - 3) // P)), int((x + lw + 3) // P) + 1):
                    for gy in range(int(-(-(y - 2) // P)), int((y + lh + 2) // P) + 1):
                        et.add((gx, gy))
        for x, y, lw, lh in titluri:
            for gx in range(int(x // P), int((x + lw) // P) + 1):
                for gy in range(int(-(-y // P)), int((y + lh) // P) + 1):
                    et.add((gx, gy))
        return seg, nod, et

    def eticheta(i, p, L, nod, et):
        """Locul etichetei: pe linia ei, fără să acopere altceva."""
        t, mm, lh = legaturi[i][2], m['ml'], m['lh']
        lw = latime(t, mm) + m.get('lp', 10)
        best = None
        cut = [(c[0] - 2, c[1] - 2, c[2] + 4, c[3] + 4) for c in C.values()]
        alte = [l['e'] for j, l in L.items() if j != i and l['e']] + titluri
        oc = {q for q in nod}
        n = len(p)
        for k in range(1, n):
            (x1, y1), (x2, y2) = p[k - 1], p[k]
            cx, cy, o = (x1 + x2) * P / 2, (y1 + y2) * P / 2, y1 == y2
            for dx in ([0] if o else [0, -lw / 2 + 9, lw / 2 - 9, -lw / 4, lw / 4]):
                x, y = cx + dx - lw / 2, cy - lh / 2
                if x < 2 or x + lw > W - 2 or y < 0:
                    continue
                if any(x < c[0] + c[2] and c[0] < x + lw and y < c[1] + c[3] and c[1] < y + lh for c in cut + alte):
                    continue
                s = abs(k / n - .5) * 6 + abs(dx) / 12
                for gx in range(int(-(-(x - 1) // P)), int((x + lw + 1) // P) + 1):
                    for gy in range(int(-(-(y - 1) // P)), int((y + lh + 1) // P) + 1):
                        if (gx, gy) in oc:
                            s += 60
                # capetele liniei rămân vizibile
                pr = sum(1 for q in p if x <= q[0] * P <= x + lw and y <= q[1] * P <= y + lh)
                if n - pr < 3 or x < p[-1][0] * P + 7 and p[-1][0] * P - 7 < x + lw and y < p[-1][1] * P + 7 and p[-1][1] * P - 7 < y + lh:
                    s += 25
                if best is None or s < best[0]:
                    best = (s, [x, y, lw, lh])
        return best or (200, None)

    lung = lambda i: abs(C[legaturi[i][0]][0] - C[legaturi[i][1]][0]) + abs(C[legaturi[i][0]][1] - C[legaturi[i][1]][1])
    ordine = sorted(range(len(legaturi)), key=lung)
    zar = random.Random(7)                   # același zar de fiecare dată: aceeași hartă din aceleași date
    toti = range(len(legaturi))

    def pune(i, L, total):
        seg, nod, et = ocupa(L)
        r = cauta(legaturi[i][0], legaturi[i][1], seg, nod, et) or cauta(legaturi[i][0], legaturi[i][1], seg, nod, set())
        if not r:
            total[i] = 900
            return
        s, e = eticheta(i, r[1], L, nod, et)
        L[i], total[i] = {'p': r[1], 'e': e}, r[0] + s

    bun = None
    for tur in range(m['tururi']):           # fiecare tur scoate câteva linii vecine și le așază din nou, mai bine
        if not bun:
            L, total, scoase = {}, {}, list(ordine)
        else:
            L, total = dict(bun[1]), dict(bun[2])
            c = zar.choices(toti, [max(1, total[i] - lung(i) / P) for i in toti])[0]
            pc = {q for q in L[c]['p']} if c in L else set()
            vecine = [i for i in toti if i != c and i in L and any((x + dx, y + dy) in pc for x, y in L[i]['p'] for dx in (-2, 0, 2) for dy in (-2, 0, 2))]
            zar.shuffle(vecine)
            scoase = [c] + vecine[:zar.randint(2, 9)] + zar.sample(toti, 2)
            scoase = list(dict.fromkeys(scoase))
            if zar.random() < .6:
                zar.shuffle(scoase)
            for i in scoase:
                L.pop(i, None)
        for i in scoase:
            pune(i, L, total)
        tot = sum(total.values())
        if bun is None or tot < bun[0]:
            bun = (tot, L, total)
    if len(bun[1]) < len(legaturi):
        raise SystemExit('Harta: nu au loc liniile ' + str([legaturi[i][:2] for i in toti if i not in bun[1]]))
    print(f"  {m['nume']}: {W}x{H}, scor {bun[0]:.0f}, fără etichetă {[legaturi[i][:2] for i, l in bun[1].items() if not l['e']]}")
    linii = []
    for i in range(len(legaturi)):
        p, e = bun[1][i]['p'], bun[1][i]['e']
        c = [p[0]] + [p[k] for k in range(1, len(p) - 1) if (p[k][0] - p[k - 1][0], p[k][1] - p[k - 1][1]) != (p[k + 1][0] - p[k][0], p[k + 1][1] - p[k][1])] + [p[-1]]
        linii.append([[[x * P, y * P] for x, y in c], e and [round(v) for v in e]])
    return {'W': W, 'H': H, 'casete': C, 'zone': [[z[0], z[1], z[2]] for z in zone], 'titlux': m['titlux'], 'linii': linii}


ZONE = ['Comanda', 'Producția', 'Depozitul și livrarea', 'Sursele', 'Validarea', 'Contabilitatea', 'Rezultatul']
TUR = int(os.environ.get("HARTA_TURURI", 400))   # mai puține tururi = mai repede, dar linii mai încurcate
LAT = dict(nume='laptop', P=12, W=1344, col=216, w=120, h=48, gol=48, bara=96, barad=84, x0=192, sus=60, titlu=36, titlux=192, mt=24, jos=24,
           barasus=0, mox=192, mow=888, moh=48, zone=list(zip([0, 2, 4, 6, 7, 8, 9], ZONE)), ml=13.5, lh=20, colt=5, cruce=9, tururi=TUR)
TEL = dict(nume='telefon', P=6, W=372, col=138, w=84, h=42, gol=54, bara=30, barad=24, x0=78, sus=72, titlu=30, titlux=42, mt=19, jos=24,
           barasus=0, mox=78, mow=222, moh=48, zone=list(zip([0, 3, 6, 10, 13, 14, 15], ZONE)), ml=10.5, lh=15, lp=5, colt=6, cruce=12, tururi=TUR)
