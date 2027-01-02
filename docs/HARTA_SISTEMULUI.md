# Harta sistemului Madame Magnifique

Sursa unică pentru roluri, fluxuri și starea reală a modulelor. Prima versiune: 30 decembrie 2026, verificată în baza live (numai citire).

Depozitul este public. Aici se scriu roluri, nu nume de oameni sau conturi. Nu se scriu cifre financiare, clienți, furnizori, chei sau probleme de acces încă deschise.

## Cum se citește

| Marcaj | Înseamnă |
|---|---|
| `[live]` | merge acum, verificat în baza live |
| `[gata de pornire]` | construit și instalat, dar oprit, în probă sau fără date |
| `[în lucru]` | se scrie specificația sau codul; nu este în live |
| `[urmează]` | cerut, neînceput |
| `[legătură lipsă]` | două părți există, dar nu comunică |
| `[azi: manual]` | pasul îl face un om |
| `[țintă: automatizat]` | același pas, după ce legătura este construită și aprobată |
| `de_stabilit` | lipsește o decizie, o sursă sau o valoare; nu se ghicește |

<!-- început: principiile de arhitectură -->
## 0. Principiile de arhitectură: backend forță, frontend foarte simplu

Cerute de conducere la 31 decembrie 2026, obligatorii pentru orice modul nou. Platforma prelucrează și corelează datele singură. Complexitatea rămâne în motor; pe ecran apar numai rezultatul și o acțiune de 1–2 apăsări.

### Regula supremă: sistemul conduce, oamenii îl operează

Adăugată de conducere la 31 decembrie 2026. Are întâietate față de restul capitolului.

- Orice regulă, rutină și prag se leagă de rol, nu de nume.
- Un om nou poate lucra urmând numai ecranul, pas cu pas.
- Disciplina se ține prin blocaje tehnice:

| Blocajul | Starea, 31 decembrie 2026 |
|---|---|
| Fără document-mamă nu există mișcare | parțial `[live]`: marfa nu pleacă fără numărul bonului |
| Fără rețetă și cod nu există producție | `[urmează]` |
| Fără monetar și PV ziua nu se închide Verde | `[live]`, pornit la toate cele trei magazine din 31 decembrie 2026 (0090) |
| Fără poza obligatorie nu se poate bifa Done | parțial `[live]`: standardul produsului și livrarea la client cer poză, dar acceptă un motiv scris în locul ei; pașii din fișe care cer poză se pot bifa fără ea; blocarea la vitrină și produse este `[gata de pornire]`, pe live, pornește pe 7 ianuarie 2027 (0092), [PR 19](https://github.com/arthurteut/madame-magnifique-echipa/pull/19) |

### 0.1 Contabilul ultra-atent

| Obligația | Starea, 31 decembrie 2026 |
|---|---|
| Trasabilitate 100%: nicio mișcare fără document-mamă; rupturile dau bon de corecție | parțial `[live]`: marfa nu pleacă fără numărul bonului, bonurile de corecție au loc în bază; legătura la fiecare mișcare `[urmează]` |
| Potrivire în trei la recepție: comandă, cantitate numărată, factură sau aviz; diferențele intră în carantină | parțial `[live]`: comandat față de primit, cu diferența scrisă pe document; factura și carantina `[urmează]` |
| Rețetar versionat, cod unic; fără legătură în nomenclator nu se produce și nu se vinde | `[urmează]`; structura rețetelor este draft |
| Stoc teoretic = intrări − ieșiri, alertă la abatere față de numărare | `[urmează]`; depinde de trecerea gestiunii (5.3) |
| Nicio valoare 0 presupusă; lipsa este `de_stabilit`; orice corecție lasă urmă: cine, când, de ce | `[live]` în ecranele noi; regulă pentru tot ce urmează |

### 0.2 Managerul operațional

| Obligația | Starea, 31 decembrie 2026 |
|---|---|
| Planificare pe orizontul H: prognoză și minim de vitrină | `[gata de pornire]`, oprită la toate magazinele (5.1) |
| Detectarea blocajelor: capacitate, ingrediente, livrări | parțial `[live]`: capacitatea fără maxime și livrările neconfirmate; ingredientele `[urmează]` |
| Auto-rutare pe rol; la `GM` ajunge numai galben sau roșu care cere decizie | parțial `[live]`: digest la 18:00, roșu cel mult 3 pe zi; anunțurile vechi pe fiecare pas nu respectă încă regula |
| Învață din Modifică și Respinge, cu motiv | `[în lucru]`: motivul se păstrează; folosirea lui `[urmează]` |
| **Urmărirea checklisturilor și rutinelor**: pas cu pas, la ora lor; pașii săriți sau întârziați dau memento rolului responsabil, numai la pașii marcați critici | parțial `[live]`: ora pe pas și mementoul cu 10 minute înainte, numai la cei 27 de pași critici (0100), [PR 20](https://github.com/arthurteut/madame-magnifique-echipa/pull/20); ceilalți se urmăresc fără mesaj; după termen, memento la rol și semnul „sărit” `[gata de pornire]`, pe live, pornește singur pe 7 ianuarie 2027 (0091), [PR 16](https://github.com/arthurteut/madame-magnifique-echipa/pull/16); închiderea are o oră după program până este socotită întârziată |
| **Verificarea standardelor**: produs, calitate, vitrină, igienă, cu dovadă unde standardul o cere; abaterile repetate se semnalează | parțial `[live]`: același pas „nu” de 3 ori în 14 zile, la `GM`; pentru `RL` și `SP`, plus pașii săriți și produsele neconforme, `[gata de pornire]`, pe live, pornește singur pe 7 ianuarie 2027 (0091), [PR 16](https://github.com/arthurteut/madame-magnifique-echipa/pull/16); limitele sunt `de_stabilit` |
| **Responsabilități duse la capăt**: sarcină, PV asistat, bon de corecție, alertă, până la închiderea reală; la `GM` numai ce depășește termenul sau rămâne blocat | `[gata de pornire]`, pornește singur pe 7 ianuarie 2027 (0091): fiecare modul își ține starea, o singură listă le urmărește, [PR 16](https://github.com/arthurteut/madame-magnifique-echipa/pull/16); la contabilitate termenul este de 48 de ore, celelalte termene sunt `de_stabilit` |
| **Progresul tuturor**: pe om, locație și secție; rutina la timp, standarde, sarcini, lecții și teste | parțial `[live]`: scorul locației și progresul propriu; împărțirea pe rol este în bază (0091, 0093), [PR 16](https://github.com/arthurteut/madame-magnifique-echipa/pull/16), dar pe niciun ecran încă; pragurile Verde, Galben, Roșu sunt `de_stabilit` |

Accesul la progres: omul îl vede numai pe al lui, `RL` echipa magazinului său, `SP` secția sa, `GM` ansamblul. Niciun alt rol. `[live]` din 31 decembrie 2026 (0093); în tură, omul vede și fișa locului în care lucrează. Cine este liber sau are locația închisă nu apare ca întârziat.

### 0.3 Frontend simplu

Omul de pe tură nu calculează și nu caută. Vede pasul curent și un singur indicator al zilei, apoi apasă Done, Aprobă, Modifică și motiv sau Respinge și motiv. Fără rapoarte stufoase.

**Un singur pas odată**, regulă permanentă, cerută de conducere la 31 decembrie 2026. Pe orice ecran unde omul completează sau bifează apare un singur lucru odată: o sumă, o poză sau o alegere. Apasă Done și apare următorul. Sus se văd locația, data și „pasul X din Y”. Sub câmp scrie ce se completează și de pe ce hârtie. Omul se poate întoarce să corecteze, iar ce a scris nu se pierde, nici dacă se închide telefonul. `[live]` din 31 decembrie 2026 la închiderea zilei, recepția din depozit, documentul nou, bonul fiscal al cumpărăturilor, predarea, „Dau din stoc”, rebut, cererea la depozit, stocul și hotărârile din comanda magazinului (care rămâne oprită la toate magazinele), [PR 35](https://github.com/arthurteut/madame-magnifique-echipa/pull/35) și [PR 36](https://github.com/arthurteut/madame-magnifique-echipa/pull/36). `[live]` din aceeași seară: restul foilor din depozit (numărătoarea, împărțirea cererilor, comanda la furnizor, cumpărăturile, produsele și minimele, „De dat șoferului”, corectura, verificarea contabilității) și cele 15 locuri completate de echipă (magazin, laborator, fabrică, șofer, verificarea documentelor la contabilitate), [PR 39](https://github.com/arthurteut/madame-magnifique-echipa/pull/39). `[live]` din 1 ianuarie 2027: cele 13 locuri de birou și conducere (comenzi și catalog B2B, WhatsApp, clienți, evenimente, livrări, contabilitate, hotărâri, comanda magazinelor, mesaje, contacte și conturi, ghid și standarde, P&L și bonusuri, regulile închiderii), [PR 40](https://github.com/arthurteut/madame-magnifique-echipa/pull/40).

### 0.4 Când sună telefonul

| Ce se întâmplă | Rolul responsabil | `GM` |
|---|---|---|
| Pas critic aproape de termen sau trecut de el; restul se urmăresc fără mesaj | un mesaj pe fișă înainte `[live]` și unul după `[gata de pornire]`, din 7 ianuarie 2027, numai cui este în tură | nimic |
| Sarcină sau problemă cu termenul depășit | un mesaj pe zi `[gata de pornire]` | un rând în digestul de la 18:00 |
| Proces-verbal de casă sau bon de corecție, peste 48 de ore în zile lucrătoare (0094) | memento la `EC` înainte de termen și zilnic după el `[gata de pornire]`, din 7 ianuarie 2027 | Roșu pe „Firma azi”, fără sume și fără alertă pe loc |
| Blocat, cu motiv | rămâne pe ecran | un rând în digestul de la 18:00 |
| Stoc 0 critic, pierdere peste prag, locație închisă neanunțat | rolul locației | roșu, cel mult 3 pe zi |
<!-- sfârșit: principiile de arhitectură -->

## 1. Roluri și drepturi

Regula: P&L complet are numai `GM`. `EC` vede numai ce are de corectat, fără valori. Toate celelalte roluri au zero P&L.

| Rol | Ce ține | P&L | Ce vede în plus | Starea ecranului propriu |
|---|---|---|---|---|
| `GM` | Conducere, decizii, aprobări | Complet, 4+1 și consolidat | Tot | `[live]` |
| `AE + CB2B` | Suport executiv, comenzi B2B, evenimente | Zero | Comenzi, clienți B2B, calendar, livrări, sarcinile primite de la GM | `[live]` din 31 decembrie 2026 |
| `RL` | Un magazin: echipă, comenzi, stoc, documente | Zero | Numai magazinul propriu | `[live]` din 31 decembrie 2026 |
| `SP` Brutărie | Producția secției, semifabricate, rebut, predare | Zero | Numai cantități | `[live]` din 31 decembrie 2026 |
| `SP` Patiserie | Producția secției, semifabricate, rebut, predare | Zero | Numai cantități | `[live]` din 31 decembrie 2026 |
| `SP` Cofetărie | Producția secției | Zero | Numai cantități | `[urmează]` partea proprie, cu specificație draft; ecranul comun al fabricii este `[live]` |
| `DEP` (în bază: `GD`) | Depozit, achiziții, documente primare | Zero | Stoc, recepții, necesare; totalul facturii, fără marje | `[live]` din 31 decembrie 2026 |
| `LOG` | Livrări, transferuri, cumpărături de teren | Zero | Numai opririle și cumpărăturile proprii | `[live]` din 31 decembrie 2026 |
| `EC` | Verificarea și corectarea datelor contabile | Zero valori | Numai `status_sursa ≠ ok`, `de_stabilit` și bonurile de corecție; în ecranul nou: și documentele contabile oficiale | `[live]` din 31 decembrie 2026; deschide toate documentele contabile |

Dreptul la P&L este verificat de baza de date, nu de pagină `[live]`: `GM` primește varianta completă, `EC` pe cea de control, coordonatorul de producție (`DP`) numai cantități, ceilalți nimic. Restul coloanei „Ce vede în plus” este ținta. Diferențele față de ea se urmăresc în specificația fiecărui rol, nu aici.

Roluri care lucrează în ecranele de mai sus: `BRT`, `PBR`, `PPT`, `PCF` în secții, `PP + B` (artizani) în secții și magazine, `V` și `BAR` în magazine. `BRT` vede numai secția lui, fără bani și fără alt loc `[live]`. `ADM` (administrativ, contabilitate internă) intră în fluxul facturilor și folosește același ecran de contabilitate ca `EC` `[live]`, fără statul de plată, D112 și extrasele de cont, cu P&L zero.

## 2. Fluxurile dintre roluri

### 2.1 Comenzile magazinelor

| Pas | Cine | Azi | Țintă |
|---|---|---|---|
| Comanda magazinului | `RL` | `[azi: manual]` ecranul „Comenzi” din portal, de 2–3 ori pe săptămână, înainte de fiecare livrare; vânzătorul face numai inventarul de seară și îi dă cifrele lui `RL` | `[țintă: automatizat]` 2–3 comenzi pe săptămână, din recomandarea sistemului; `[gata de pornire]`, oprită la toate magazinele, vezi 5.1 |
| Aprobă, modifică sau respinge, cu motiv | `RL` | nu există | `RL` decide singur; `GM` numai vede, nu aprobă și nu blochează; `[gata de pornire]` |
| Planul ajunge la secții | sistemul → `SP` | `[azi: manual]` | `[țintă: automatizat]` decizia `RL` intră direct în planul secției, o singură dată, cu notificare; `[gata de pornire]` |
| Secția confirmă sau refuză cu motiv | `SP` | `[azi: manual]` ecranul „Comenzi” | la fel; `RL` primește răspunsul |

### 2.2 Comenzile B2B și evenimentele

| Pas | Cine | Azi | Țintă |
|---|---|---|---|
| Înregistrare, inclusiv ce preia `GM` | `AE + CB2B` | modul `[live]`, nefolosit în decembrie; `[azi: manual]` în afara lui | toate comenzile prin `CB2B` |
| Răspunsul de capacitate, înainte de promisiune | `SP`, apoi `GM` la depășire | răspunsul secției `[live]` | alertă de capacitate `[live]`, dar nu poate suna fără maxime, care sunt `de_stabilit`; vezi 2.8 C |
| Preț nou sau reducere | `GM` aprobă | `[azi: manual]` | preț propus de `CB2B`, aprobat de `GM`; valoarea se calculează din prețuri aprobate `[live]`; lista de prețuri este goală |
| Confirmarea scrisă a clientului | `AE + CB2B` | `[azi: manual]` | text scris de portal, copiat și trimis de om; se confirmă numai după răspunsul clientului și, unde se cere, după avansul scris în portal; o comandă schimbată se confirmă din nou, iar dacă totalul crește se cere diferența de avans, unde se aplică `[live]` |
| Pregătit, pe secție | `SP`, artizani | `[azi: manual]` | Done pe secție `[live]` |
| Livrare, cu numele celui care primește | `LOG` | modul `[live]` | aceeași listă de opriri, cu semnătură; după un eveniment, clientul este întrebat cum a fost `[live]` |
| Facturare și scadență | `ADM`, apoi `EC` | `[azi: manual]`, `[legătură lipsă]` | `[țintă: automatizat]` predare din comandă; starea clientului și blocajul la restanță, vezi 2.8 B `[urmează]` |

### 2.3 Producția

| Pas | Cine | Azi | Țintă |
|---|---|---|---|
| Program special, 1–6 ianuarie 2027 | `SP`, `PP + B`, `LOG` | magazinele sunt închise, scris în program `[live]`; livrările către clienții B2B continuă; pe 4–6 ianuarie patiseria se pregătește și pleacă la clienți direct de la Peciu; producția și șoferii nu vin la trainingul din 4–6 ianuarie, la care rămân magazinele, artizanii, depozitul și administrativul | din 7 ianuarie, programul normal |
| Planul zilei, magazine și clienți | `SP` | `[azi: manual]` | `[țintă: automatizat]` fără dublare; pagina Plan este `[live]`, comenzile magazinelor intră în ea din decizia `RL` `[gata de pornire]`; ora-limită B2B `[în lucru]` și evenimentele ca a treia sursă `[urmează]`, vezi 2.8 |
| Sarcinile secției, Done | oricine e în tură | `[azi: manual]` | `[live]`; rămâne scris cine a apăsat |
| Realizat față de plan | secția | nu se înregistrează | `[live]`; fără date apare gri |
| Semifabricate și minime | secția | nu se înregistrează | `[live]`; lista și minimele sunt `de_stabilit`; termenul fiecărui semifabricat, într-un singur loc și arătat pe pagina Stoc a secției, `[live]` din 1 ianuarie 2027, [PR 41](https://github.com/arthurteut/madame-magnifique-echipa/pull/41), migrarea 0104; primul termen l-a hotărât `GM` la 1 ianuarie 2027, cele lipsă rămân `de_stabilit`, iar valorile stau numai în bază; lista patiseriei are două rânduri, aluatul și piesele formate; sarcina pentru aluat este oprită până confirmă `SP` zilele |
| Lista de creme, cumpărături și fișa artizanului | `SP`, `PP + B` | modul oprit `[gata de pornire]` | pornire cel devreme pe 11 ianuarie 2027; șarjele din 31 decembrie (pentru 4 ianuarie) și din 4 ianuarie (pentru 5–6 ianuarie) sunt deja scrise în bază; termenul de păstrare al cremelor este `de_stabilit` |
| Rebut, pe loc | cine îl constată | modul `[live]`, nefolosit | cost în P&L: `[legătură lipsă]` `rebut` → `rez` |

### 2.4 Transferurile interne

| Pas | Cine | Azi | Țintă |
|---|---|---|---|
| Bonul de transfer | cine predă | `[azi: manual]` în Gesto | rămâne în Gesto; portalul îl citește `[țintă: automatizat]`, azi `[legătură lipsă]` |
| Predarea, pe numărul bonului | `SP` sau `DEP` | `[azi: manual]` | un singur tabel de predări pentru fabrică, depozit și șoferi `[live]` |
| Preluarea | `LOG` | `[azi: manual]` | Done la ridicare `[live]` |
| Primirea | `RL` | `[azi: manual]` | Done al magazinului; cine aduce nu confirmă primirea `[live]`; reamintire la 30 de minute după predare `[live]` |
| Diferență sau deteriorare | `LOG` sau `RL` | `[azi: manual]` | semnal către cine a trimis marfa `[live]` |

Niciun produs nu pleacă fără bon. În consolidat, transferurile interne se elimină la ambele capete.

### 2.5 Aprovizionarea: două fluxuri, fără dubluri

| Pas | Furnizor cu livrare proprie | Cumpărături prin șofer |
|---|---|---|
| Cererea | `RL` și `SP` trimit necesarul la `DEP` | la fel, aceeași listă |
| Alegerea căii | `DEP` | `DEP`; șoferul nu adaugă singur produse |
| Comanda | `DEP` comandă la furnizor | `DEP` alocă șoferului: Cerut → Alocat → Cumpărat |
| Primirea | `DEP` numără și apasă Done | `LOG` apasă Done pe produs |
| Documentul | factura sau avizul | poza bonului, pentru `DEP` |
| Azi | `[azi: manual]` | `[azi: manual]` |
| Țintă | `[țintă: automatizat]` | `[țintă: automatizat]` |
| Starea structurii comune | `[live]` din 31 decembrie 2026 | `[live]` din 31 decembrie 2026 |

Același produs nu poate fi deschis pe ambele căi fără un motiv scris.

### 2.6 De la documentul primar la P&L 4+1

Sunt două trasee separate. Contabilitatea (`EC`, cu `ADM`) verifică actele și se oprește la luna verificată. P&L-ul îl calculează sistemul, din cifrele trecute de validarea automată (2.7), și îl vede numai `GM`. `EC` nu îl calculează, nu îl primește și nu îl vede.

| Pas | Cine | Azi | Țintă |
|---|---|---|---|
| Documentele primare în SoftPro | `DEP` și `RL` | `[azi: manual]` | `de_stabilit`; nu există legătură cu SoftPro `[legătură lipsă]` |
| Balanța, jurnalele de TVA, statele de plată, bilanțul anual | `EC` le întocmește în SoftPro, `ADM` ajută; statele de plată numai `EC` | `[azi: manual]`, în afara portalului | întâi încărcare de mână `[live]`, apoi folder de export sau API `[țintă: automatizat]` |
| Extrasele de cont, pe fiecare cont | numai `EC`, de la bancă | `[azi: manual]`, în afara portalului | încărcare de mână `[live]`, apoi import `[țintă: automatizat]` |
| Declarațiile cu recipisa și dovezile de plată | `EC` sau `ADM`, din SPV și bancă; D112 numai `EC` | `[azi: manual]`, în afara portalului | încărcare de mână `[live]`, apoi preluare din SPV `[țintă: automatizat]` |
| Fișa de inventar, recepțiile, transferurile | `EC` sau `ADM`, din Gesto, lămurite cu `RL` / `SP` | `[azi: manual]` | încărcare de mână `[live]`, apoi citire directă din Gesto `[țintă: automatizat]` |
| Validarea și închiderea lunii | `EC` sau `ADM`, iar extrasele și salariile numai `EC`; redeschide numai `GM`, cu motiv | `[azi: manual]` | cinci pași, câte un Done `[live]`; semnalarea este automată, validarea rămâne la om |
| Facturile din SPV | `ADM` / `DEP` | `[azi: manual]` | propunere de import, validată de om `[urmează]` |
| Recepția în portal | `DEP`, `RL` | modul oprit `[gata de pornire]` | poză, linii citite, cantitate numărată de om |
| Vânzările din Gesto | sistemul | `[live]`, numai citire: zilele încheiate, iar azi și orele cam la 15 minute în program | la fel |
| Verificatorul (gatekeeper) | sistemul, apoi `EC` | `[live]` la vânzări; fără surse de cost | bon de corecție de cel mult 3 rânduri |
| P&L 4+1 | sistemul | motor instalat, nerulat `[gata de pornire]`; lipsesc costurile | patru unități și consolidatul |
| Break-even și ROI | sistemul | zilele deschise `[live]`; investițiile lipsesc | `[urmează]` |

Cele patru unități: (1) Porumbescu, (2) Fructus și Fructus Cafe, (3) Dumbrăvița și Perla, (4) B2B și Evenimente. Plus consolidatul.

<!-- început: validarea automată -->
### 2.7 Validarea automată: Contabilul ultra-atent

Specificație cerută de conducere la 31 decembrie 2026. Stratul stă între toate sursele și `EC`, respectiv P&L 4+1. Nimic nu îl ocolește. Gesto ține gestiunea, SoftPro ține contabilitatea; din afară vin facturile din SPV ANAF, extrasele bancare și poza bonului. Starea: `[în lucru]`, draft neverificat, [PR 22](https://github.com/arthurteut/madame-magnifique-echipa/pull/22), migrarea 0095, neaplicată pe live. Azi ajung în bază numai vânzările din Gesto; pentru toate celelalte surse legătura lipsește, deci verificarea se face de mână.

| Ce intră | Ce se verifică | Dacă nu trece | Starea |
|---|---|---|---|
| Transferul, din Gesto | ieșirea este egală cu intrarea, legate de numărul bonului | bon de corecție | `[în lucru]` |
| Recepția, din Gesto | comanda, numărătoarea și factura sau avizul se potrivesc | carantină și bon de corecție | `[în lucru]` |
| Rebutul, din Gesto | are produs, cantitate și motiv; costul numai din rețetar versionat | costul rămâne `de_stabilit` | `[în lucru]` |
| Vânzarea, din Gesto | are bon, locație, dată și sumă | bon de corecție | `[în lucru]`; zilele vândute se verifică deja |
| Producția și semifabricatele, din Gesto | au rețetă versionată și cod unic în nomenclator | bon de corecție | `[în lucru]` |
| Inventarul, din Gesto | se compară cu stocul teoretic | bon de corecție | `[în lucru]` |
| Costurile, din SoftPro | au centru de cost | `de_stabilit` | `[în lucru]` |
| Salariile, din SoftPro | au perioadă și sumă | bon de corecție | `[în lucru]` |
| Facturile, din SPV ANAF | sunt legate de recepție și de scadență | alertă cu 3 zile înainte de termen | `[în lucru]` |
| Extrasele bancare | se compară cu plățile, încasările și scadențele | bon de corecție | `[în lucru]` |
| Plățile din casă | au poza bonului | blocat sau bon de corecție | `[în lucru]` |
| Închiderea zilei | cardul și numerarul se potrivesc | proces-verbal asistat, la `EC` | `[live]` la închiderea zilei, din 31 decembrie 2026; fără înregistrări încă |
| Bonul de corecție | `EC` îl rezolvă în 48 de ore | Roșu la `GM` | `[gata de pornire]`: termenul, numai în zile lucrătoare, este pe live și pornește singur pe 7 ianuarie 2027 (0094); bonurile automate vin cu 0095 `[în lucru]` |

- Validarea nu corectează și nu inventează. Ce trece merge în P&L 4+1 sau în ecrane. Ce lipsește este `de_stabilit`, niciodată 0. Un P&L nu devine „verificat” cât timp are bonuri deschise; legătura cu motorul P&L nu este făcută încă.
- `EC` întocmește balanța, salariile și notele în SoftPro și semnalează în Gesto; nu modifică direct în portal. În pagina „Bonuri de corecție” (`#/validare`), un bon are cel mult 3 rânduri: `EC` corectează la sursă și apasă Done, iar baza verifică din nou. „Diferența rămâne” cere motiv. `GM` numai citește, `ADM` nu intră. Planificatorul laboratorului citește de aici starea stocului și a comenzii: un stoc `de_stabilit` sau cu bon de corecție deschis nu intră în planificare, iar o comandă cu bon deschis nu se planifică automat. Rebutul are cost numai din rețeta cu versiune, valabilă în ziua lui.
- P&L 4+1 complet: numai `GM`. `RL` vede starea zilei și procesele-verbale ale magazinului său. `SP` nu vede bani la rebut. `EC` vede marje sau P&L numai cu drept dat explicit; azi nu are.
- Pe ecran și în notificări apar numele clare, `[live]` din 31 decembrie 2026 (0096), [PR 33](https://github.com/arthurteut/madame-magnifique-echipa/pull/33): Responsabil magazin (`RL`), Șef secție (`SP`), Depozit (`DEP`), Livrator (`LOG`), Contabilitate (`EC`), Administrativ (`ADM`), Comenzi B2B (`CB2B`), Artizan (`PP + B`), Manager (`GM`). Codurile rămân în bază, iar drepturile nu s-au schimbat.
<!-- sfârșit: validarea automată -->

<!-- început: regulile B2B și evenimente -->
### 2.8 Regulile B2B și Evenimente: ora-limită, restanțe, capacitate

Cerut de conducere la 31 decembrie 2026. Starea: `[urmează]`, specificație draft, neverificat; numai ora-limită (etapa 1) este `[gata de pornire]`, [PR 31](https://github.com/arthurteut/madame-magnifique-echipa/pull/31), migrarea 0098, pe live din 31 decembrie 2026, oprită la toate secțiile până când `GM` aprobă prima oră; până atunci planul se citește ca înainte. Ce scrie la „Există azi” este verificat în baza live la 31 decembrie 2026, numai citire. Procentele de avans nu se scriu aici.

**Planul zilei are trei surse de cerere:** magazinele, clienții B2B și evenimentele. Azi pagina Plan arată două coloane, magazine și clienți; evenimentele primesc coloana lor.

#### A. Ora-limită pentru comenzile B2B

| Ce | Regula |
|---|---|
| CE | La ora-limită, comenzile B2B se închid, iar cele confirmate intră în planul secției, pe produs și cantitate `[gata de pornire]`; desfacerea pe rețete `[urmează]` |
| CÂND | O valoare pe secție: „cu câte zile înainte” și „ora”. 16:00 este exemplu; valorile sunt `de_stabilit`. Brutăria începe noaptea, iar Cofetăria montează cu zile înainte, deci o singură oră nu ajunge |
| CINE | `SP` sau `AE + CB2B` propune ora secției, `GM` o aprobă. Fără oră aprobată, secția rămâne `de_stabilit` și merge ca azi |
| CUM SE VERIFICĂ | Baza refuză la minut o comandă după oră. Suma din plan este egală cu suma comenzilor confirmate; diferența apare ca bon de corecție |

- Există azi: o singură oră-limită, 19:00 în ziua dinainte, comună pentru magazine, clienți și B2B. Ea numai marchează comanda „târzie”, nu o oprește. Ora B2B trebuie separată, altfel se mută și ora magazinelor.
- Există azi: comanda B2B intră în plan imediat ce este scrisă, chiar neconfirmată. Regula nouă lasă în plan numai ce au confirmat și secția, și clientul.
- Comanda neconfirmată la ora-limită nu intră în plan. `AE + CB2B` este anunțat înainte de oră (cu cât înainte: `de_stabilit`) și alege altă zi sau anulează.
- După ora-limită, o comandă nouă sau o cantitate schimbată nu mișcă planul până nu răspunde secția: `SP` spune Se poate / Nu se poate, cu motiv. La refuz rămâne cantitatea din plan. O comandă anulată sau un rând scos iese din plan imediat, cu urmă în istoric.
- Clientul cu contract și program zilnic: portalul știe că are program, dar nu are cantitățile lui. Până atunci `AE + CB2B` scrie comanda fiecărei zile.
- Rețete: Patiseria are legate de rețetă o parte din produsele active; Brutăria și Cofetăria, niciunul. Produsul fără rețetă intră în plan cu cantitatea lui și cu „rețeta: `de_stabilit`”, vizibil la `SP`. Blocajul „fără rețetă nu există producție” pornește pe secție, după ce toate produsele ei active au rețetă.

#### B. Clientul B2B restanțier

Starea clientului are trei valori, niciodată ghicite:

| Starea | Când | Ce se întâmplă cu o comandă nouă |
|---|---|---|
| la zi | toate facturile cu scadența trecută au plata găsită, iar extrasul acoperă scadența | trece |
| restanțier | există o factură emisă, cu scadența trecută, extrasul acoperă scadența și plata nu apare | blocată; numai `GM` deblochează, cu motiv |
| `de_stabilit` | lipsește factura, scadența sau extrasul, ori plata este parțială sau neclară | trece, marcată galben; `EC` primește de lămurit starea clientului (hotărât de conducere, 31 decembrie 2026) |

- SPV arată factura emisă și scadența ei, când este scrisă pe factură. Nu arată plata. Plata vine din extrasul bancar sau din evidența încasărilor, cu tot cu numerar, compensări și stornări.
- Există azi: nimic din acest lanț. Nu există tabel pentru facturile emise către clienți, codul fiscal și termenul de plată nu sunt în fișa clientului, extrasele nu sosesc. Validarea automată (2.7) pregătește liniile de bancă și facturile furnizorilor, nu pe cele emise. Formatul extrasului este `de_stabilit`, de la `EC`.
- `EC` răspunde de stare și rezolvă neclaritățile prin bon de corecție. `AE + CB2B` vede numai starea, fără sume. `GM` deblochează cu Aprobă + motiv; propunere: pentru o singură comandă, nu pe termen nelimitat.
- Blocajul oprește numai comenzile noi. Comenzile deja confirmate rămân în plan și apar galben la `GM`.
- `de_stabilit`: zilele de îngăduință după scadență; dacă blocajul oprește și programul zilnic; cine anunță clientul înainte de blocare.
- Pornire în două trepte: întâi starea se vede și nu blochează; blocajul pornește după ce `EC` confirmă că stările sunt corecte.

#### C. Evenimente și Candy Bar

| Pas | Cine | Ce face | Există azi |
|---|---|---|---|
| 1. Cererea | `AE + CB2B` | dată, loc, produse, cantități; un singur lucru pe ecran | calendarul și comanda există, dar nu se leagă între ele; Candy Bar nu este în catalog |
| 2. Capacitatea | sistemul, apoi `SP` | verifică fiecare zi de pregătire, nu numai ziua evenimentului | calculul există, fără niciun maxim; în plus, citește modulul zilnic oprit și trebuie mutat pe Planul zilei. Fără maxim, `SP` răspunde de mână |
| 3. Oferta | `AE + CB2B`, `GM` la preț nou | text din prețuri aprobate, cu avansul și termenul de plată | textul există; lista de prețuri este goală |
| 4. Documentul de avans | `ADM` | portalul pregătește datele, omul emite documentul | portalul nu emite facturi; programul de emitere este `de_stabilit` |
| 5. Plata avansului | `EC` | confirmă încasarea după extras și apasă Done | `AE + CB2B` scrie azi suma, fără dovadă din bancă |
| 6. Data blocată | sistemul | verifică din nou capacitatea și ocupă locul în plan | lipsește; până la plată, cererea apare „în așteptare” și nu ține locul |
| 7. Cu 48 de ore înainte | sistemul → `DEP`, `LOG`, `SP` | lista: platouri, suporturi, clești, etichete de alergeni; Done pe fiecare rând | lipsește; alergenii nu sunt scriși la niciun produs, iar inventarul de platouri și suporturi nu există |
| 8. Diferența de plată | sistemul → client | reminder cu suma rămasă | lipsește; mesajele în afara firmei sunt oprite. Până la aprobarea canalului, portalul scrie textul, iar `AE + CB2B` îl trimite |

- Factură sau proformă: o factură fiscală de avans emisă înainte de plată face TVA exigibilă la emitere, iar dacă clientul nu plătește, se stornează. Propunere: proformă întâi, factura fiscală de avans după încasare. `EC` confirmă.
- „Data blocată” se citește așa: evenimentul își ocupă capacitatea; ziua nu se închide pentru alte comenzi.
- Un eveniment confirmat cu mai puțin de 48 de ore înainte primește lista imediat.
- `de_stabilit`: procentul în intervalul cerut și cine îl alege; cât așteaptă o cerere neplătită; ce se întâmplă dacă diferența nu este plătită; restituirea avansului la anulare; canalul, textul și acordul clientului pentru reminder; cine pregătește fiecare rând din listă.
- 48 de ore pot fi prea puține pentru ca un transfer să apară în extras; termenul reminderului rămâne o valoare separată de cel al listei.

#### D. Ordinea construcției

| Etapa | Ce | Ce trebuie înainte |
|---|---|---|
| 1 | Ora-limită B2B pe secție și numai comenzile confirmate în plan `[în lucru]` | orele de la `SP`; lista de prețuri, ca să se poată confirma comenzi |
| 2 | Capacitatea citită din Planul zilei | maximul pe zi, de la fiecare `SP` |
| 3 | Evenimente: legătura cu comanda, coloana din plan, lista de la 48 de ore | etapa 2; alergenii de la `SP`; catalogul Candy Bar |
| 4 | Starea clientului, numai vizibilă, apoi blocajul | facturile emise și extrasele, prin 2.7 |
| 5 | Reminderul automat către client | canal, text și acord aprobate de `GM` |
<!-- sfârșit: regulile B2B și evenimente -->

## 3. RACI rezumat și „Pe cine anunț”

<!-- început: RACI · se modifică numai de cine lucrează la ghidul rolurilor -->

Confirmată de conducere pe 31 decembrie 2026. Rolul din dreapta săgeții află sau este întrebat. Vine din „Ghidul rolului meu și Pe cine anunț”; nu se face altă matrice.

| Rol | Execută (R) | Răspunde (A) | Dacă apare X → anunț pe Y (C / I) | Regula de aur |
|---|---|---|---|---|
| `GM` | Citesc „Firma azi” și deschid doar ce e galben sau roșu; Răspund la deciziile care mă așteaptă; Daily Check cu magazinele și cu secțiile; Fișele de rol, evaluarea și bonusurile | Prețurile și discounturile; Ce produse intră și ies din gamă; Plățile și investițiile peste plafon; Angajările, evaluările și despărțirile; Depozitul, expediția și rutele, până numim un singur om | Lipsesc azi și e ceva de aprobat → GM; Am primit direct o comandă de la un client → CB2B; Schimb o rețetă sau scot un produs → SP + RL; Am aprobat un preț sau o reducere → RL + CB2B; Un magazin se închide sau își schimbă programul → RL + LOG | Decid ce numai eu pot decide. Restul are un om și un termen. |
| `AE + CB2B` | Duc la capăt sarcinile primite de la conducere; Trec în portal fiecare comandă, și pe cele luate de conducere; Confirm cu clientul, după răspunsul secției; Pregătesc clientul nou: date de facturare, preț, scadență; Întreb clientul cum a fost | Orice comandă de client are un singur drum și un singur răspuns | O sarcină nu se poate termina la timp → GM; Cineva îmi cere cifre, salarii sau bonusuri → GM; Clientul cere alt preț sau o reducere → GM; Secția nu poate face comanda → GM; Se confirmă un eveniment → SP + LOG; Clientul schimbă ora sau adresa → LOG; Un client întârzie cu plata → ADM | Nicio livrare promisă până nu spune „da” secția. |
| `RL` | Închid ziua: Raportul Z, monetar, proces-verbal la orice diferență; Număr stocul de prăjituri; Scriu rebutul pe loc și fac procesul-verbal; Fac turele săptămânii următoare; Trimit necesarul lunar | Comanda magazinului este decizia mea; Magazinul e la standard: deschidere, închidere, igienă, temperaturi; Marfa primită e cea de pe bon; Casa zilei e închisă corect; Inventarul și pierderile | URGENT: S-a stricat un utilaj și oprește lucrul → GM; Clientul cere mai mult decât pot oferi eu → GM; Nu am om pentru o tură → GM; Marfa lipsește sau nu e cea de pe bon → LOG + DEP; Produsul primit are o problemă de calitate → SP; Se termină consumabilele sau ambalajele → DEP; Un client vrea o comandă mare sau un eveniment → CB2B | Standardul pe care îl accept este standardul pe care îl primesc. |
| `SP + DP` | Duc planul secției și scriu realizatul; Răspund la comenzile clienților: se poate sau nu; Scriu rebutul pe loc; Predau marfa numai cu bon de transfer; Număr semifabricatele; Țin la zi rețetele, gramajele și normele de pierdere; Fac degustarea de control | Ordinea și igiena secției; Producția secției mele: la timp și la standard | Se termină un ingredient → DEP; Marfa pleacă târziu sau incompletă → LOG + RL; Nu putem face o comandă de client → CB2B; URGENT: S-a stricat un cuptor sau alt utilaj → GM; Lipsește un om din tură → GM; Un lot nu e la standard și nu pleacă → RL + CB2B | Facem planul la standard și scriem ce a ieșit cu adevărat. |
| `DEP` | Primesc marfa: cantitate, stare, aviz sau factură; Trec documentele primare pentru SoftPro; Comand la furnizori ce e sub minim; Fac o singură listă de cumpărături pentru șoferi; Eliberez marfa numai pe bon | Transferul Peciu Nou – Fructus ajunge întreg; Stocul de pe raft e cel din evidență; Stocul de siguranță și comenzile la furnizori | URGENT: Un ingredient critic ajunge la zero → GM + SP; Marfa nu se potrivește cu factura → EC + ADM; Furnizorul nu livrează la timp → SP + ADM; Lipsește un aviz sau o factură → EC; E nevoie de o cumpărătură azi → LOG | Nimic nu intră fără document și nimic nu iese fără bon. |
| `LOG` | Ridic marfa numai cu bon de transfer; Duc marfa la ora din listă; Cumpăr numai ce e pe listă; Fac poză la bonul de cumpărături, când îl am | Marfa din mașina mea, de la ridicare până la predare | URGENT: Mașina nu poate pleca → GM + DEP; Întârzii la un magazin → RL; Întârzii la un client → CB2B; Marfa e gata, dar nu are bon → SP + DEP; Lipsește marfă sau s-a stricat pe drum → RL + SP; Nu găsesc un produs de pe listă → DEP | Nu plec fără bon și nu las marfa fără confirmare. |
| `EC` | Verific rândurile neclare și „de stabilit”; Trimit bonul de corecție; Reconciliez Gesto cu SoftPro; Verific plusurile și minusurile de inventar; Închid luna și depun declarațiile | Niciun rând neclar nu rămâne fără om și termen | URGENT: O declarație sau o închidere poate întârzia → GM; Lipsește un document sau o factură → ADM; O recepție din depozit nu se potrivește → DEP; Inventarul unui magazin nu se potrivește → RL | Nu ghicesc o cifră: o cer celui care are documentul. |

Reguli de anunțare deja cerute sau hotărâte:

| Dacă apare | Anunță | Cum |
|---|---|---|
| Comandă mare sau oră fără capacitate confirmată | `AE + CB2B` → `SP`, apoi `GM` | înainte de orice promisiune |
| Preț nou sau reducere | `AE + CB2B` → `GM` | cere aprobare |
| Client B2B nemulțumit | `AE + CB2B` → `GM` | imediat |
| Tură peste 10 ore (galben) sau 12 ore (roșu) în fabrică | sistemul → `GM` | în digestul de la 18:00 `[live]` |
| Lipsă sau deteriorare la predare | `LOG` → `RL`, `SP` sau `GM` | la predare `[live]` |
| Linie contabilă neclară | verificatorul → `EC` | bon de corecție |

<!-- sfârșit: RACI -->

## 4. Starea pe rol

Fiecare rol are secțiunea lui, cu data ei. Cine schimbă un ecran modifică numai secțiunea acelui rol.

<!-- început: GM -->
### 4.1 GM

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/Rjk12G2XxSzU6Q5k9FC784) · [PR 2](https://github.com/arthurteut/madame-magnifique-echipa/pull/2)

| Modul | Stare |
|---|---|
| Ecranul „Firma azi”, etapa 1, migrarea 0071 | `[live]` migrarea și pagina |
| Prezența în magazine, vânzările ultimei zile încheiate, zilele deschise | sursele `[live]` |
| Digestul de la 18:00 | `[live]` |
| Alertele critice, cel mult 3 pe zi | `[gata de pornire]` verificarea rulează, dar nu poate suna fără praguri |
| Raportul de la 20:43 | `[urmează]`; azi `GM` primește deschiderea la 10:00, digestul la 18:00 și bilanțul la 21:30 |
| Pe „Acum”: nota zilei scrisă de `RL` și mersul oamenilor în Academia; pagina „Cifre” cu vânzările de azi și orele | `[live]` din 31 decembrie 2026, [PR 17](https://github.com/arthurteut/madame-magnifique-echipa/pull/17), migrările 0085–0087 |
| Scadențar, P&L, break-even, ROI, evaluări | `[urmează]`; pe ecran apar „Nu știm” |

`de_stabilit`: ingredientele critice; pragul pierderii zilnice; minutele după care o locație este „închisă neanunțat”; cine introduce scadențele până pornește SPV; investițiile și costurile lunare; dacă raportul de la 20:43 înlocuiește bilanțul de la 21:30.
<!-- sfârșit: GM -->

<!-- început: AE + CB2B -->
### 4.2 AE + CB2B

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/K6ca5ytNPf2NTP7RUehAQ1)

| Modul | Stare |
|---|---|
| Rolul `AE` fără drept de administrare și fără acces la cifre (migrarea 0072) | `[live]` |
| Comanda B2B, răspunsul secțiilor, livrarea | `[live]`, nefolosite în decembrie |
| Calendarul de evenimente | `[gata de pornire]`, gol |
| Ecranul „Azi”, stările comenzii, confirmarea, Done pe secții, sarcinile de la GM | `[live]` din 31 decembrie 2026, [PR 5](https://github.com/arthurteut/madame-magnifique-echipa/pull/5), migrarea 0073 |
| Avansul la confirmarea comenzii B2B | `[live]` regula: clienții cu contract și program zilnic nu plătesc avans, nici la comenzile suplimentare; plătesc firmele fără contract și evenimentele ocazionale. Contractul și programul zilnic stau în condițiile clientului, le scrie `AE + CB2B` și sunt valabile pe loc; `GM` vede numai lista clienților fără avans. La un client fără răspuns, `AE + CB2B` este întrebat înainte de confirmarea comenzii, iar avansul se cere numai dacă răspunsul este nu. Un client B2B nu poate fi trecut ca o comandă de client la magazin. Limită: secțiile văd comanda înainte de avans și o pot pregăti |
| Avansul la comanda unui client din magazin | `[live]` din 31 decembrie 2026, migrarea 0084. Vânzătorul spune prețul și încasează avansul la casă. Portalul întreabă numai dacă a luat avansul, Da sau Nu; la Nu, motivul este obligatoriu. Comanda pleacă la secții în ambele cazuri; rămâne scris cine a răspuns și când |
| Lista de prețuri, valoarea comenzii, capacitatea | `[gata de pornire]` structura este pe live, fără valori |
| Predarea la facturare | `[legătură lipsă]` |
| Comanda din portal și avizul din Gesto | `[legătură lipsă]` |
| Ora-limită B2B, clientul restanțier, evenimente și Candy Bar | ora-limită `[gata de pornire]`, pe live, oprită la toate secțiile; restul `[urmează]`, specificație draft, vezi 2.8 |

`de_stabilit`: lista de prețuri B2B; maximul pe zi al fiecărei secții; datele de facturare ale clienților; de când trec toate comenzile prin portal; ora-limită pe secție; vezi și 2.8.
<!-- sfârșit: AE + CB2B -->

<!-- început: RL -->
### 4.3 RL

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/3epR3pryt3KXXkTEwR5z6w)

| Modul | Stare |
|---|---|
| Agenda cu activitățile din teren, bifă și memento | `[live]` |
| Pontajul QR în magazine | `[live]` |
| Ecranul „Azi, Săptămâna, Lună” și alarmele de weekend | `[live]` din 31 decembrie 2026, [PR 4](https://github.com/arthurteut/madame-magnifique-echipa/pull/4), migrarea 0074 |
| Comanda trimisă din portal bifează singură sarcina | `[live]` |
| Programul: `RL` schimbă numai turele din magazinul lui, inclusiv ale artizanilor de acolo; turele din laboratoare le pun șefii de producție | `[live]` din 31 decembrie 2026, migrarea 0074 |
| Comanda magazinului din aplicație | `[gata de pornire]` 2–3 comenzi pe săptămână, din recomandare; vezi 5.1 |
| Închiderea zilei: monetar pe cupiuri și proces-verbal la orice diferență | `[live]`, pornită la toate cele trei magazine din 31 decembrie 2026; prima închidere adevărată este în aceeași zi, încă fără înregistrări. Un singur lucru pe ecran, apoi Done. [PR 18](https://github.com/arthurteut/madame-magnifique-echipa/pull/18), migrarea 0090: `RL` sau vânzătorul de pe tură scrie cardul, Raportul Z, banii pe bancnote și monede și predarea foliei; baza compară și deschide singură procesul-verbal; `EC` îl lămurește; `GM` pune numai regulile și nu vede sumele. Cardul din Vectron, automat: `de_stabilit` |
| Recepția, în locul caietului cu produse primite | `[gata de pornire]` oprită |
| Avize, inventar și stocul prăjiturilor din Gesto | `[urmează]` tabelele sunt în 0074; citirea nu este scrisă |
| Rebutul și cererea către depozit, scrise de pe telefon, un singur lucru pe ecran | `[live]` din 31 decembrie 2026, [PR 24](https://github.com/arthurteut/madame-magnifique-echipa/pull/24). Rebutul: produs, cantitate, motiv; ajunge în anexa bonului de consum, fără valori în bani. Cererea: pentru când, produs, cantitate, termen; ajunge la `DEP`. Fără migrare și fără drepturi noi |
| Rapoartele de vânzări scrise de mână | `[live]` din 31 decembrie 2026: cel zilnic, trimis seara, nu se mai face; la cel săptămânal și la cel lunar, `RL` citește cifrele din portal și scrie cel mult trei măsuri la „Nota zilei” |
| SoftPro | `[legătură lipsă]`; cele trei operațiuni rămân la `RL`, `[azi: manual]`, cu Done, până există legătura; hotărât de conducere la 31 decembrie 2026, se așteaptă furnizorul |

`de_stabilit`: listele cu minime pentru furnizori și consumabile; calea de citire din SoftPro; magazinul la care pornește întâi recepția.
<!-- sfârșit: RL -->

<!-- început: SP Brutărie și Patiserie -->
### 4.4 SP: Brutărie și Patiserie

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/RZkbkZpbVU2MFhaUd2osEm)

| Modul | Stare |
|---|---|
| Ecranul fabricii: Azi, Stoc, Plan, Rebut, Predare | `[live]` din 31 decembrie 2026, [PR 10](https://github.com/arthurteut/madame-magnifique-echipa/pull/10), migrarea 0076 |
| Tableta comună a secției: Done cu numele omului din tură | `[live]`; Done cere pontaj pe secție |
| Rolul `BRT` vede laboratorul Peciu Nou și deschide ecranul fabricii | `[live]` |
| Fiecare șef de producție vede și apasă numai în secția lui | `[live]`; întrebările de capacitate la comenzile clienților ajung numai la șeful secției |
| Laminare și formare numai marți și vineri | `[live]` |
| „Batch nou”, pas cu pas, din ecranul Patiseriei și din Academia | `[live]` din 1 ianuarie 2027, [PR 42](https://github.com/arthurteut/madame-magnifique-echipa/pull/42), migrarea 0105: fișa de lucru dă mărimea, cantitățile și limitele ca reper, iar termenul la congelator vine din lista de semifabricate; jurnalul ține rebutul la formare (cantitate și motiv, fără bani), ora intrării în congelator și poza tăvii; conținutul fișei rămâne intern; niciun drept nou |
| Calitatea în laborator (`#/calitate`), Patiserie și Brutărie | `[live]` din 1 ianuarie 2027, încă nefolosită, [PR 43](https://github.com/arthurteut/madame-magnifique-echipa/pull/43), migrarea 0106: checklistul zilei, jurnalul de batch al brutăriei și abaterile; `SP` află pe loc, `GM` după 24 de ore, prin digestul de la 18:00; `SP` și echipa văd numai secția lor, `GM` vede, restul nu intră; limitele, frigiderele și orele sunt `de_stabilit` |
| Semnalul de oboseală: galben de la 10 ore, roșu de la 12 | `[live]`; gri fără pontaj |
| Pontajul QR la laboratorul Peciu Nou | `[gata de pornire]` coduri existente, niciun pontaj |
| Turele de la redeschidere, 7–10 ianuarie | lipsesc din orar, la toate locațiile |
| Plan din comenzile magazinelor | `[gata de pornire]` din decizia `RL`, prin PR 12; vezi 5.1 |

`de_stabilit`: zilele lucrătoare ale oamenilor (numai `SP` Patiserie are marți și vineri); lista și minimele pentru aluaturi, foi și baze; programul turei de patiserie în zilele fără laminare; cine produce și livrează pe 1–3 ianuarie; turele de lucru ale producției și ale șoferilor din 4–6 ianuarie (trainingul lor a fost scos din orar).
<!-- sfârșit: SP Brutărie și Patiserie -->

<!-- început: SP Cofetărie -->
### 4.5 SP: Cofetărie

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/AMiaEZeqaJQyYDozCRurxj), draft neverificat.

| Modul | Stare |
|---|---|
| Ecranul secției | `[urmează]` partea proprie, cu specificație draft; cele cinci pagini comune ale fabricii, ca la 4.4, sunt `[live]` |
| Sarcinile secției | `[live]` din 31 decembrie 2026, cu Done. Luni, miercuri, vineri: glazurare 08:00–11:30 și tarte, înainte de plecare; luni și miercuri: blaturi și inserturi 12:00–15:00; marți și joi: montare 08:00–15:00, vineri 12:00–15:00; marți și vineri: ganache pentru decor; luni–vineri: curățenie 15:00–16:00 |
| Ritmul secției | torturile odată cu monoporțiile; choux-urile se umplu în ziua livrării; comenzile de client cu 1–2 zile înainte; stocul congelat se ține `[azi: manual]` |
| Trimiterea la magazine | luni, miercuri, vineri, zile confirmate de `GM` pe 30 decembrie 2026; se confirmă la Predare, cu bonul de transfer |
| Termenul la congelator | `[urmează]` prăjiturile montate se țin de pe o săptămână pe alta; pe ecran, prag propus de 7 zile, de confirmat de `SP` |
| Contul secției | `[live]` din 31 decembrie 2026: numai rolul `SP`, numai secția Cofetărie; celelalte două conturi `SP` păstrează `DP` |
| Fiecare șef de producție vede și apasă numai în secția lui | `[live]`, ca la 4.4 |
| Pontajul QR la Laboratorul Fructus | `[live]`, fără tură planificată |
| Planul în avans și „De montat” | `[urmează]` cod nou: max(0, minimul congelat + ce se cere până la următoarea montare − stocul congelat); ce lipsește este `de_stabilit`, nu 0 |
| Felul „montat, congelat”, valabilitatea numărării pe produs, predarea către magazinul din aceeași clădire | `[urmează]` cod nou; la predarea în aceeași clădire este nevoie de bon, dar nu de șofer (de confirmat) |
| Decizia `RL` despre comandă, către secție | `[gata de pornire]`, PR 12: decizia intră direct în planul secției, și pentru zilele viitoare |
| Sortimentele secției în portal | `[legătură lipsă]`; fără ele nu există plan de cofetărie |

`de_stabilit`: sortimentele active; minimele congelate; cât iese la o montare; unitatea pentru blaturi și inserturi; cine face cremele; turele din 7–10 ianuarie; primirea directă la magazinul Fructus, fără șofer.
<!-- sfârșit: SP Cofetărie -->

<!-- început: DEP -->
### 4.6 DEP

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/RvuaBprdMmhVgh918ctdRn). În portal, codul rolului rămâne `GD`.

| Modul | Stare |
|---|---|
| Ecranul depozitului și cele două fluxuri de aprovizionare | `[live]` din 31 decembrie 2026, [PR 13](https://github.com/arthurteut/madame-magnifique-echipa/pull/13), migrarea 0077 |
| Necesarul de la `RL` și `SP`, lista de cumpărături pentru `LOG` | `[live]` `RL` și `SP` cer la `#/necesar`; ce acoperă stocul merge la predare, restul îl dă `DEP` o singură dată, la furnizor sau la șofer; baza refuză dublarea |
| Predarea cu bon către fabrică și magazine | `[live]` cere numărul bonului; tabelul comun este `fabrica_predari` |
| Recepția mărfii în portal | `[gata de pornire]` oprită, fără facturi |
| Stocul depozitului și minimele | `[urmează]`; lista pornește goală, prima numărare o face `DEP` |
| Validarea documentelor introduse de `DEP` | `[live]` la `#/documente`: `DEP` și `RL` introduc, `EC` validează; `ADM` vede fără poze și fără drept de validare; cine a introdus un document nu îl validează |
| Reamintirea din 25 pentru `RL` | `[live]` numai o listă la `DEP`, cu cine nu a trimis; mesajul automat nu este pornit |
| SoftPro | `[legătură lipsă]`; numărul documentului se scrie de mână `[azi: manual]` |

`de_stabilit`: lista de articole cu unități și minime; accesul la SoftPro.
<!-- sfârșit: DEP -->

<!-- început: LOG -->
### 4.7 LOG

Stare la 31 decembrie 2026. [Specificația](https://claude.ai/artifact/4FHt3EfkkdeMS9Xrzsoyvn)

| Modul | Stare |
|---|---|
| Lista de livrări existentă | `[live]`, folosită rar |
| Ecranul șoferului, etapa 1: ridicare, predare, transfer, primire confirmată de magazin | `[live]` din 31 decembrie 2026, [PR 7](https://github.com/arthurteut/madame-magnifique-echipa/pull/7), migrarea 0075 |
| Diferență sau rebut la predare; semnalare pentru mașină | `[live]` |
| Cumpărături de teren | `[live]` Cerut → Alocat → Cumpărat; `LOG` le vede ca pas în ecranul lui, cu poza bonului |
| Alertele la livrări | `[live]` din 31 decembrie 2026, [PR 14](https://github.com/arthurteut/madame-magnifique-echipa/pull/14), migrarea 0088, verificare la 5 minute: magazinul primește reamintirea la 30 de minute după predare; biroul B2B află de livrările întârziate la clienți și de datele lipsă pentru a doua zi; primirea neconfirmată și lipsa șoferului intră în rezumatul de la 18:00 |
| Turele livratorilor (`#/turele-echipei`) | `[live]` din 31 decembrie 2026, [PR 38](https://github.com/arthurteut/madame-magnifique-echipa/pull/38), migrarea 0103: un livrator ales de `GM` pune și scoate turele rolului `LOG` pentru următoarele două săptămâni, pas cu pas; nu vede și nu schimbă turele altor roluri; cine primește o tură este anunțat |
| Alertele de ITP și revizie | `de_stabilit`: zilele de avertizare și datele mașinilor |
| Bonurile de transfer din Gesto către portal | `[legătură lipsă]`; citirea este pregătită în 0075, oprită |
| Lista mașinilor, cu ITP și revizie | `[legătură lipsă]`; nu există în sistem |

Pașii, azi și după etapa 1:

| Pas | Azi | După etapa 1 | Unde se scrie |
|---|---|---|---|
| Ridicare din laborator, depozit sau magazin | `[azi: manual]` | Șoferul bifează ce ia și scrie numărul bonului; fără bon baza refuză plecarea | `livrari`, `fabrica_predari` |
| Predare la magazin | `[azi: manual]` | Un Done al șoferului | `livrari` |
| Confirmarea primirii | `[azi: manual]` | Omul din magazin, pe „Acum” sau la `#/marfa`; „Ce ai primit” confirmă singur | `fabrica_predari.primit_la` |
| Transfer între locuri | `[azi: manual]` | Pornit de magazin sau laborator, cu numărul bonului | `livrari` (fel transfer) |
| Livrare la client B2B | `[azi: manual]` | Cine a primit, poză sau motiv; starea B2B devine „în livrare” | `livrari`, `cmd_comenzi` |
| Diferență sau rebut | `[azi: manual]` | Se scrie din oprire; o văd locul, cine a trimis marfa și, la clienți, biroul | `log_diferente`, `rebut_linii` |
| Semnal de la mașină | `[azi: manual]` | Problemă, ITP, revizie; îl închide biroul | `log_masina_semne` |
| Numărul bonului din Gesto | `[azi: manual]` | `[țintă: automatizat]`, pregătit în bază, oprit | `horeca.gesto_documente` |
| Lista de cumpărături | `[azi: manual]` | Pas în ecranul șoferului, cu poza bonului | `aprov_linii` |

Fără P&L, marje sau salarii.

`de_stabilit`: lista mașinilor cu datele de ITP și revizie; cu câte zile înainte se anunță ITP și revizia.
<!-- sfârșit: LOG -->

<!-- început: EC -->
### 4.8 EC

Stare la 31 decembrie 2026. Ecranul și migrarea 0082 sunt pe live, [PR 11](https://github.com/arthurteut/madame-magnifique-echipa/pull/11). Accesul la documente, pe rol, este și el `[live]`.

| Modul | Stare |
|---|---|
| Dreptul de control, fără valori din P&L | `[live]` în baza de date |
| Bonurile de corecție, cel mult 3 rânduri | `[gata de pornire]`; niciun bon emis, pentru că lipsesc sursele de cost |
| Ecranul „Azi / Închidere / Documente” | `[live]` (`#/contabilitate`) |
| Registrul documentelor contabile și locul privat pentru fișiere | `[live]`, migrarea 0082; încă gol |
| Jurnalul deschiderilor | `[live]`, citit numai de `GM` |
| Starea lunii în ecranul conducerii | `[live]`: gri, galben, verde |
| SoftPro, banca și SPV către portal | `[legătură lipsă]`; `[azi: manual]` → `[țintă: automatizat]` |

Pașii lunii, fiecare cu un singur Done:

| Pas | Se poate bifa când | Azi | Țintă |
|---|---|---|---|
| 1. Balanța | balanța și jurnalele de TVA sunt validate | `[azi: manual]` | `[țintă: automatizat]` preluarea |
| 2. Extrasele | fiecare cont activ are extrasul lunii | `[azi: manual]` | `[țintă: automatizat]` preluarea |
| 3. Salarii și D112 | statul de plată, recipisa și dovada plății sunt validate | `[azi: manual]` | `[țintă: automatizat]` preluarea |
| 4. Inventare | fiecare magazin are fișa lămurită cu `RL` / `SP` | `[azi: manual]` | `[țintă: automatizat]` preluarea |
| 5. Lună închisă | pașii 1–4 sunt gata și verificatorul nu are nimic deschis | `[azi: manual]` | anunțul către `GM` este automat |

Reguli:

- Stările unui document: Încărcat, În verificare, Validat. Versiunea înlocuită rămâne în istoric.
- Ecranul îl văd numai `EC`, `ADM` și `GM`. Celelalte roluri au zero acces. Hotărât la 31 decembrie 2026: `EC` deschide toate cele 17 feluri de documente; `ADM` deschide 14, fără statul de plată, D112 și extrasele de cont. De aceea pasul 2, pasul 3 și lista conturilor bancare le lucrează numai `EC`; restul îl pot face amândoi (încarcă, validează, bifează). `GM` vede tot. Niciunul dintre `EC` și `ADM` nu vede ecranul P&L și marjele.
- Facturile introduse de `DEP` le validează mai departe numai `EC`.
- O lună închisă nu se schimbă pe tăcute. O lună la care P&L-ul nu a trecut prin verificator apare „nerulat”, nu curată.
- „Luna închisă” din contabilitate este alt lucru decât luna închisă a punctelor din joc.
- Raportarea semestrială nu se cere pentru 2026; bilanțul este anual.

`de_stabilit`: perioada de TVA și lista declarațiilor, confirmate de `EC` sau `ADM`; lista conturilor bancare; inventarul laboratoarelor; copia de siguranță a fișierelor; cum se face preluarea din SoftPro.
<!-- sfârșit: EC -->

## 5. Module comune

<!-- început: module comune -->

Stare la 31 decembrie 2026.

| Modul | Stare | Ce urmează |
|---|---|---|
| Pontaj QR, orar, fișe, agendă, Academia, mesaje | `[live]` | pontaj și ture la toate locurile |
| „Ghidul rolului meu”, cu „Pe cine anunț” | `[live]` din 31 decembrie 2026, [PR 6](https://github.com/arthurteut/madame-magnifique-echipa/pull/6), migrarea 0078; matricea din capitolul 3 este confirmată de conducere | un singur `GM` răspunde în ghid: `[live]`, [PR 15](https://github.com/arthurteut/madame-magnifique-echipa/pull/15), migrarea 0089; drepturile de acces nu s-au schimbat |
| Ajutorul de la primul task | `[în lucru]`, [PR 44](https://github.com/arthurteut/madame-magnifique-echipa/pull/44), fără migrare, nepublicat | la prima folosire a unui ecran arată unde apeși și cum te întorci la „Acum”; o dată pe om și pe fel de task, ținut minte în telefon; se reia din meniu cu „Arată-mi pașii de aici”; `GM` nu îl vede. Urmează: publicarea, după acordul conducerii |
| Accesul pe roluri | `[live]` din 2 ianuarie 2027, [PR 45](https://github.com/arthurteut/madame-magnifique-echipa/pull/45), migrarea 0107 | vânzările în lei se trimit numai conducerii și responsabilului, pentru magazinul lui. La Bonus, echipa primește creșterea în procente, treptele, fondul și suma proprie. Ziua locației nu trimite încasări. Lista clienților B2B și adresele se citesc numai de birou; secțiile, magazinele și șoferii primesc clientul din comandă sau din livrare |
| Comanda magazinelor | `[azi: manual]` în ecranul „Comenzi” din portal, folosit rar | decizia `RL` din recomandarea de la 5.1 intră direct în planul secțiilor; unde nu este pornită rămâne ecranul „Comenzi” |
| Modulul zilnic cu plecare la 19:00 și propunerea lui (`cmag`) | oprit pe live din 31 decembrie 2026, migrarea 0083; nu a trimis nicio comandă, nimic nu s-a șters | nu se mai pornește |
| Recomandarea de comandă pentru magazine | `[gata de pornire]` pagina și migrarea 0083 sunt pe live din 31 decembrie 2026, PR 12; oprită la toate magazinele | prima pornire: 4 ianuarie 2027, Patiseria, într-un singur magazin; zilele de livrare la Brutărie și Patiserie; detalii la 5.1 |
| Planificatorul laboratorului | `[live]` din 31 decembrie 2026, fără înregistrări încă, [PR 32](https://github.com/arthurteut/madame-magnifique-echipa/pull/32), migrarea 0099; detalii la 5.6 | propune `SP` ordinea și mutările, pe secție și stație, niciodată pe nume; `SP` acceptă sau modifică, cu motiv; stocul și comanda vin verificate din 2.7; azi stocurile din Gesto nu ajung în bază, deci sunt `de_stabilit` |
| Lanțul producției | `[gata de pornire]` oprit | după comenzi, cel devreme pe 11 ianuarie 2027 |
| „Comenzile clienților” | `[în lucru]`, ascuns | lipsesc funcțiile din bază |
| Vânzări din Gesto | `[live]`, numai citire: zilele încheiate, noaptea; azi și orele, cam la 15 minute în program, migrarea 0085 | pentru „Cifre” la `GM`, bilanțul de seară și scorul magazinelor. O zi necitită este „nu știm”, nu zero. `RL` și vânzătorii nu mai scriu încasările |
| Nota zilei | `[live]` din 31 decembrie 2026, migrarea 0086 | `RL` scrie, `GM` o vede pe „Acum” ca necitită până apasă „Am citit”, fiecare `GM` separat; fără notificare pe telefon |
| Mesaj important | `[live]` din 31 decembrie 2026, [PR 21](https://github.com/arthurteut/madame-magnifique-echipa/pull/21), migrarea 0097 | `GM` trimite din „Mesaje” către un loc, toată firma sau oameni și roluri alese; mesajul stă cu roșu pe „Acum” până la „Am citit”, iar `GM` vede cine a confirmat |
| Academia la conducere | `[live]` din 31 decembrie 2026, migrarea 0087 | numai `GM` vede, pe „Acum”, intrările, lecțiile deschise și terminate și testele din ultimele 7 zile |
| Rebut în cantități | `[live]`, fără înregistrări | folosire în teren |
| Bilanțul de seară și zilele închise | `[legătură lipsă]`; într-o zi închisă scrie „încasări nescrise” | să țină cont de programul magazinelor |
| Rebut în bani (`rebut` → `rez`) | `[legătură lipsă]` | cost pe produs |
| Costul rețetelor și prețul simulat | `[în lucru]` structură și script probate local, nimic pornit | aprobarea; detalii la 5.2 |
| SPV → recepție | `[urmează]` | propunere validată de om |
| SoftPro | `[legătură lipsă]` | `de_stabilit` |
| Trecerea gestiunii din SoftPro în Gesto | `[în lucru]` variantă aleasă de `GM`, nimic pornit încă | în paralel din 11 ianuarie 2027; verificarea din 28 ianuarie; detalii la 5.3 |
| Paznicul rapoartelor și zilele oprite din Gesto | `[live]` paznicul și zilele din Gesto, migrarea 0079, și martorul din GitHub; raportul de diferență este `[în lucru]` | ecranul raportului de diferență; detalii la 5.4 |
| Meniul conducerii, orarul unic, Utilizatori | `[live]` din 31 decembrie 2026, [PR 17](https://github.com/arthurteut/madame-magnifique-echipa/pull/17); meniul `GM` începe cu „Acum”, fără „Azi” și fără „Încasări și nota zilei”; orarul are formă de telefon, iar „Câți oameni pe oră” duce în orar | fără acces nou pentru alte roluri; `de_stabilit`: filtrul conturilor care nu au intrat niciodată |
| Structura bazei în depozit, migrările 0057–0070 | `[în lucru]`, [PR 1](https://github.com/arthurteut/madame-magnifique-echipa/pull/1) | îmbinare; nu se rulează pe live, obiectele există deja acolo |

Structurile noi: pe live sunt 0071–0079, 0081, 0082, 0083 (recomandarea de comandă și oprirea modulului zilnic), 0084, 0085 (vânzările de azi din Gesto), 0086 (nota zilei la `GM`), 0087 (Academia la `GM`), 0088 (alertele la livrări), 0089 (un singur `GM` în ghid), 0090 (închiderea zilei cu monetar), 0091 (urmărirea rutinelor, pornește pe 7 ianuarie 2027), 0092 (Done numai cu poză la vitrină și produse, pornește pe 7 ianuarie 2027), 0093 (fiecare vede numai echipa lui), 0097 (mesajul important), 0094 (termenele contabilității, pornesc pe 7 ianuarie 2027), 0096 (numele clare ale rolurilor), 0098 (ora-limită B2B, oprită la toate secțiile), 0099 (planificatorul laboratorului), 0100 (remindere numai la pașii critici), 0101 (ora închiderii din ziua respectivă), 0102 (fișele magazinului), 0103 (turele livratorilor), 0104 (termenul semifabricatelor), 0105 (jurnalul de batch al Patiseriei), 0106 (calitatea în laborator) și 0107 (accesul pe roluri). Ecranele noi încă nu au înregistrări, de aceea pașii din capitolul 2 rămân `[azi: manual]` până la prima folosire.

<!-- sfârșit: module comune -->

<!-- început: recomandarea de comandă -->
### 5.1 Recomandarea de comandă pentru magazine

Stare la 31 decembrie 2026: `[gata de pornire]`, [PR 12](https://github.com/arthurteut/madame-magnifique-echipa/pull/12), migrarea 0083, pagina `#/recomandari`, pe live. Pornirea se face pe magazin și secție; acum este oprită peste tot. Prima pornire: 4 ianuarie 2027, Patiseria, într-un singur magazin; celelalte magazine și secții scriu comanda în „Comenzi”.

- Ce face: la fiecare comandă, de 2–3 ori pe săptămână, propune magazinului cantitatea pe produs pentru zilele până la livrarea următoare. La Cofetărie: luni, miercuri și vineri, confirmat de `GM` pe 30 decembrie 2026.
- Prognoza: aceeași zi a săptămânii 50%, trend 20%, săptămâna trecută 15%, anul trecut 10% (inactiv până la 18 iunie 2027), meteo 5%. Ponderea unui factor lipsă se împarte proporțional la ceilalți. Ajustarea de personal este separată și oprită, până există criteriul pentru vânzătoarea top.
- Recomandarea: cel mai mare dintre necesarul de vitrină și max(0, prognoza + buffer − stoc − marfa pe drum). Necesarul de vitrină este max(0, minimul de vitrină − stoc − marfa pe drum), numai dacă minimul este setat. Dacă lipsește stocul sau marfa pe drum, rezultatul este `de_stabilit` și aprobarea este blocată.
- Bufferul: îl adaugă numai `RL`, ca procent sau cantitate, cu motiv obligatoriu; se salvează separat. +15% este doar o sugestie.
- Cine: `RL` decide și răspunde (R și A): aprobă, modifică cu motiv sau respinge cu motiv. `GM` vede aceeași pagină, numai citire, și nu blochează. Pagina se deschide din Agenda `RL`; tot acolo `RL` scrie stocul și minimul de vitrină. Agenda are și rândul „Comanda de brutărie și patiserie”, de 2–3 ori pe săptămână `[live]`; zilele și ora sunt `de_stabilit`.
- Legătura cu secțiile: decizia `RL` → comanda magazinului → planul secției, o singură dată, și pentru zilele viitoare, fără modulul zilnic. Cofetăria nu poate porni până nu există lista sortimentelor. Prognoza Gesto → portal, meteo, evenimente, anul trecut: toate `[legătură lipsă]`.
- `de_stabilit`, de la `RL`, `SP` și `LOG`: zilele de livrare la Brutărie și Patiserie, rotunjirile la bax sau tavă, minimul de vitrină pe produs și magazin, maximele secțiilor, lista sortimentelor Cofetăriei, criteriul pentru vânzătoarea top, sursele pentru stoc, meteo și evenimente.
<!-- sfârșit: recomandarea de comandă -->

<!-- început: costul rețetelor -->
### 5.2 Costul rețetelor și prețul simulat

Stare la 30 decembrie 2026: structura și scriptul sunt livrate și probate local, așteaptă aprobarea. Nimic nu este pornit.

| Pas | Cine | Azi | Țintă | Stare |
|---|---|---|---|---|
| Facturile din SPV / SoftPro | `EC` | `[azi: manual]`, în SoftPro | script cu mod de probă, apoi import în carantină, acceptat de om | `[în lucru]` |
| Cod de furnizor → materie primă, cu unitatea ei | `DEP` propune, `EC` confirmă (de aprobat) | `[legătură lipsă]` | o singură dată pe cod și unitate | `[în lucru]` |
| Rețetele din Gesto | `GM` aprobă corecțiile | la o parte din rețete, gramele sunt încă scrise pe kg | cele sigure sunt corectate în Gesto pe 30 decembrie 2026, după aprobarea `GM`; restul le corectează un om, după confirmarea șefului de secție | `[în lucru]` |
| Randamentul și metoda de lucru pe șarjă | `SP` măsoară și confirmă | `[legătură lipsă]` | rețeta reală, cu pierderea păstrată; metoda (utilaj sau manual) după mărimea șarjei, cu pragul în `horeca.parametri` | `[în lucru]` |
| Costul pe produs | calculat | estimare | din facturi, numai când rețeta e completă | `[în lucru]` |
| Scumpirile peste prag | `GM`, un singur mesaj galben la 18:00 | `[legătură lipsă]` | automat | `[în lucru]` |
| Prețul simulat | numai `GM`; prețul se schimbă de om în casele de marcat | `[legătură lipsă]` | simulare | `[în lucru]` |
| Diferențele de facturi și rebutul la cost | `EC` și `GM`; `EC` fără marje și prețuri de vânzare | `[legătură lipsă]` | în ecranul `EC` | `[în lucru]` |
| Stocul rămas în SoftPro până la inventarul zero | `EC` | `[legătură lipsă]` | jurnal care nu se modifică | `[în lucru]` |

Reguli: o singură sursă a costului pe produs, `horeca.costuri_estimate`; pragurile numai în `horeca.parametri`; un cost lipsă rămâne `de_stabilit`, niciodată zero; sistemul nu scrie nimic automat în Gesto; o corecție de rețetă se face numai după aprobarea `GM`.
<!-- sfârșit: costul rețetelor -->

<!-- început: trecerea gestiunii -->
### 5.3 Trecerea gestiunii din SoftPro în Gesto

Stare la 30 decembrie 2026: `[în lucru]`, variantă aleasă de `GM` pe 30 decembrie; nimic pornit încă.

- Decis: din 11 ianuarie 2027 gestiunea se lucrează în Gesto în paralel, iar SoftPro rămâne oficial; decizia finală pe 28 ianuarie; trecerea oficială pe 1 februarie, după inventarul din 31 ianuarie.
- Avize, producție și consum din rețete în Gesto: `[live]`.
- Facturi SPV către Gesto: `[gata de pornire]`; primirea este activată, lista era goală pe 30 decembrie; lipsește autorizarea.
- Recepția de la furnizori în Gesto: `DEP`, validată de `EC`; `[azi: manual]`, în SoftPro.
- Inventarul de pornire la laboratoare și depozit: `DEP` cu `SP`, verificat de `ADM`; `[urmează]`.
- Recepții, consum și inventare din Gesto către SoftPro: `[legătură lipsă]`, `de_stabilit`.
- Rămân în SoftPro: note contabile, TVA, declarații, SAF-T, salarii, mijloace fixe, plăți.
- Revenire: până la 31 ianuarie SoftPro are toate documentele; între 1 și 5 februarie se pornește de la inventarul din 31 ianuarie; după aceea, numai la început de lună.

`de_stabilit`: pragul diferențelor de inventar; acordul scris al `EC`; programul de duminică la laboratoare.
<!-- sfârșit: trecerea gestiunii -->

<!-- început: rapoartele -->
### 5.4 Rapoartele și zilele din Gesto

Stare la 30 decembrie 2026. Migrarea 0079 este aplicată pe baza live, cu aprobarea `GM`; codul ei este în [PR 8](https://github.com/arthurteut/madame-magnifique-echipa/pull/8), îmbinat în ramura de lucru pe 31 decembrie 2026.

- Livrarea rapoartelor: un paznic verifică în fiecare minut dacă rapoartele au pornit și au ajuns pe telefon și anunță `GM` cu „Nelivrat”. `[live]`
- Cine ce primește: rezumatele de la 11:00, 15:00 și 21:00 merg la responsabili; `GM` primește deschiderea la 10:00, rezumatul zilei la 18:00 și bilanțul la 21:30. `[live]`
- Martor din afara bazei: GitHub întreabă de trei ori pe zi dacă, în ultimele 24 de ore, paznicul a mers și alertele lui au ajuns; dacă nu, trimite e-mail. `[live]`; dacă GitHub are o pană, întrebarea poate veni cu ore întârziere.
- Zilele din Gesto: bună, închisă, carantină, de lămurit, eroare sau necitită. Numai zilele folosibile intră în medii și propuneri. `[live]`
- Ziua oprită se anunță la 18:00 din prima zi și se reamintește la 7 zile; baza verifică din oră în oră. `[live]`
- Raportul de diferență: `GM` vede diferența, `EC` numai cauza, celelalte roluri nimic. Funcția este pe baza live, dar nu are încă ecran. `[în lucru]`
<!-- sfârșit: rapoartele -->

<!-- început: închiderea zilei -->
### 5.5 Închiderea zilei la magazin

Specificația conducerii din 31 decembrie 2026. Starea: `[live]`, [PR 18](https://github.com/arthurteut/madame-magnifique-echipa/pull/18), migrarea 0090, pagina `#/inchidere`. Este pornită la toate cele trei magazine din 31 decembrie 2026, încă fără înregistrări; `GM` o poate opri pe magazin. Închide `RL` sau vânzătorul de pe tură. Publicată pe 31 decembrie 2026, verificarea se confirmă separat, [PR 34](https://github.com/arthurteut/madame-magnifique-echipa/pull/34), migrarea 0101: la vânzătorul de pe tură, rândul de pe „Acum” apare cu o oră înainte de închiderea din ziua respectivă, cu excepțiile din program; nu se dă niciun acces nou.

- Cardul: `RL` scrie totalul din Vectron și pe cel de pe POS; sistemul le compară.
- Numerarul: `RL` scrie numerarul din Raportul Z și câte bancnote și monede are; sistemul face totalul și scade fondul magazinului, pus de `GM`.
- Orice diferență deschide un proces-verbal asistat. Dacă diferențele de la card și numerar sunt apropiate și de semn opus, se deschide unul singur, cu motivul „inversiune” ales dinainte.
- Procesul-verbal: motive după tipul diferenței, suma pe fiecare motiv și restul neexplicat, socotit de sistem. La „Plată din casă”, poza bonului este obligatorie.
- Dovezi obligatorii: poza Raportului Z și poza bonului la „Plată din casă”. La monetar nu se cere poză, hotărât de conducere la 31 decembrie 2026.
- Verde numai dacă ambele comparații se potrivesc și nu lipsește nimic; altfel Galben. `RL` poate pleca, dar ziua nu se închide pe tăcute.
- Procesul-verbal ajunge la `EC`. După 48 de ore nerezolvat este Roșu la `GM`; termenul, numai în zile lucrătoare, este pe live și pornește singur pe 7 ianuarie 2027 `[gata de pornire]`, migrarea 0094, [PR 20](https://github.com/arthurteut/madame-magnifique-echipa/pull/20).

De lămurit cu prioritate, toate `de_stabilit`: zilele de livrare pe magazin, minimul de vitrină, sortimentul activ și bucățile pe montare la Cofetărie, fondul de casă și toleranța pe magazin, sursa automată pentru totalul de card din Vectron.
<!-- sfârșit: închiderea zilei -->

<!-- început: planificatorul laboratorului -->
### 5.6 Planificatorul laboratorului

Specificația conducerii din 31 decembrie 2026. Starea: `[live]` din 31 decembrie 2026, fără înregistrări încă, [PR 32](https://github.com/arthurteut/madame-magnifique-echipa/pull/32), migrarea 0099, pagina `#/planificator`. `SP` hotărăște; `GM` numai vede. Nicio sumă de bani pe pagină.

- Intră comenzile din planul Fabricii, cu ora-limită B2B (0098), minimul de vitrină din comanda magazinului (0083), stocul și bonurile de corecție (0095, după ce este pornită).
- Ordinea: B2B cu livrare în 24 de ore, B2B mai târziu, evenimentele, magazinele, apoi magazinele de la care se poate muta. Dependențele dintre proceduri se respectă, iar o șarjă începută nu se mută. Cu [PR 43](https://github.com/arthurteut/madame-magnifique-echipa/pull/43), `[live]`: nici batch-ul început nu se mută, zilele confirmate se respectă, iar maiaua trebuie hrănită în ziua aceea; maiaua nu are stoc folosibil în Gesto.
- Contează capacitatea declarată de `SP`; cea observată din Gesto numai se arată. Peste ea apar un semnal și o propunere de mutare; nimic nu se mută automat. Fără minim de vitrină nu se propune mutarea.
- Stocul insuficient, necunoscut sau cu bon deschis este un conflict separat, hotărât de `SP`.
- Iese ordinea acceptată, cu mutările, în ecranul fabricii. `RL` află ce vine mai târziu. Istoricul nu se modifică.
- Procedurile de laborator au cel mult 10 pași, cu un singur câmp pe ecran.

Legăturile care lipsesc azi:

| Ce lipsește | Starea |
|---|---|
| Stocul, rețetele și producția din Gesto | `[legătură lipsă]` |
| Restanțele clienților B2B | `[legătură lipsă]` |
| Evenimente și Candy Bar | `[legătură lipsă]` |
| Cremele și aluaturile ca șarje separate | `[legătură lipsă]` |

`de_stabilit`: capacitatea pe zi a secției, pașii și duratele procedurilor, oamenii și echipamentul, de la `SP`; minimul de vitrină, de la `RL`; stocul din Gesto și vechimea lui acceptată; pragul de echipament la limita exactă.
<!-- sfârșit: planificatorul laboratorului -->

<!-- început: fișele magazinului -->
### 5.7 Fișele magazinului

Starea: `[live]` din 31 decembrie 2026, încă nefolosite; prima zi cu magazinele deschise este 7 ianuarie 2027, [PR 37](https://github.com/arthurteut/madame-magnifique-echipa/pull/37), migrarea 0102. Scriu `V` sau `PP + B` din tură și `RL`; `GM` numai vede. Trei fișe, câte un singur lucru pe ecran.

- Curățenia: sarcinile zilnice, plus cele săptămânale și lunare, împărțite pe zilele deschise. Zonele le spune `RL`; fără răspuns rămân `de_stabilit`. Ce este deja în fișa de deschidere sau de închidere nu se cere a doua oară.
- Recepția pâinii: cât scrie pe aviz, cât s-a găsit, în bucăți. Diferența ajunge la `RL` și la `SP` Brutărie.
- Bonul de patiserie: cât s-a făcut și cât este pe bonul din Gesto. Diferența ajunge la `RL`.
- La `GM`, diferențele apar numai în rezumatul zilei.
- „Degustare” devine motiv lângă rebut: iese pe același bon de consum, dar nu se numără ca rebut.
- `[legătură lipsă]`: citirea automată a avizului și a bonului din Gesto. Azi cantitățile se scriu de mână.
<!-- sfârșit: fișele magazinului -->

## 6. Standardele Operaționale Madame Magnifique

<!-- început: standarde operaționale -->

Stare la 30 decembrie 2026. [Documentul complet](https://claude.ai/artifact/U5eJFsfwFNYq2ZC6eJNKP5). Propunere livrată conducerii, nimic pornit. „Da” este butonul **Done**. „Nu” este semnul discret „!”, care spune ce faci și anunță rolul potrivit. Standardul nu ține loc de training. Un prag are o singură sursă; ecranele îl citesc de acolo, iar fără valoare confirmată arată `de_stabilit`.

| Standard | Verificare | Cine, când | Unde | La „Nu” anunță | Marcaj |
|---|---|---|---|---|---|
| 1. Produs | arată ca în poza-etalon | `RL`, dimineața | pagina Standarde | `DP` | `[azi: manual]` |
| 1. Produs | gramaj între minim și maxim | `SP`, înainte de plecarea mărfii | ecranul fabricii, Predare | `GM` | `[azi: manual]` |
| 2. Vitrină și experiență | vitrina plină, în ordinea expirării, cu etichetă | `V`, înainte de deschidere | Task-urile zilei | `PP+B` din tură; altfel `RL` | `[azi: manual]` |
| 2. Vitrină și experiență | zona de la casă curată și liberă | `V`, înainte de deschidere | Task-urile zilei | `RL` | `[azi: manual]` |
| 2. Vitrină și experiență | prăjiturile ajung până la închidere | `RL`, 17:00 | Agenda | `LOG` | `[țintă: automatizat]` |
| 3. Recepție și transfer | marfa are document, cantitate și temperatură bune | `V`, la sosire | fișa de deschidere | `RL` | `[azi: manual]` |
| 3. Recepție și transfer | nota de transfer e completă | `LOG`, la încărcare | ecranul șoferului | `DP`, iar la depozit `DEP` | `[țintă: automatizat]` |
| 3. Recepție și transfer | marfa de la furnizor corespunde facturii, are lot și termen | `DEP`, la livrare | ecranul depozitului | `EC` | `[azi: manual]` |
| 3. Recepție și transfer | cumpărătura are bonul pozat | `LOG`, la cumpărare | lista de cumpărături | `DEP` | `[azi: manual]` |
| 4. Depozitare | temperaturile scrise pe foaie și în limită, la magazin | `V`, la deschidere | cifrele pe hârtie; o bifă în fișa de deschidere | `RL` | `[azi: manual]` |
| 4. Depozitare | temperaturile scrise pe foaie și în limită, la laborator | `SP`, la începutul turei | foaia laboratorului; `de_stabilit` dacă există | `GM` | `[azi: manual]` |
| 4. Depozitare | marfa nouă în spate, pe zona ei, etichetată | `V`, la depozitare | Task-urile zilei | `RL` | `[azi: manual]` |
| 4. Depozitare | crud și finit separate, nimic pe podea, chimicale în dulapul lor | `SP`, la predarea turei | ecranul fabricii, Predare | `GM` | `[azi: manual]` |
| 4. Depozitare | loc fix și stoc peste minim | `DEP`, la numărare | ecranul depozitului | nimeni; intră pe lista de cumpărături | `[țintă: automatizat]` |
| 5. Curățenie și ordine | chiuveta și mesele goale | `SP`, la predarea turei | ecranul fabricii, Predare | `GM` | `[azi: manual]` |
| 5. Curățenie și ordine | curățenia zilnică | `V`, la închidere | Task-urile de seară | `RL` | `[azi: manual]` |
| 5. Curățenie și ordine | curățenia săptămânală și lunară | `RL` | Agenda | `GM` | `[azi: manual]` |
| 6. Ritm și praguri | nicio tură peste pragul roșu | `SP` | semnal automat | `GM` | `[țintă: automatizat]` |

### Pragurile

| Prag | Valoare | Hotărăște | Citește |
|---|---|---|---|
| Tură lungă, galben / roșu | 10 ore / 12 ore, hotărât | `GM` | `GM`, `SP`, `RL` |
| Frigider, vitrina de cofetărie, congelator | `de_stabilit`; recomandat cel mult +4 °C, respectiv −18 °C | `GM` | `RL`, `SP`, `DEP`, `V`, `BAR` |
| Vitrina de patiserie, frigiderul de băuturi | `de_stabilit` | `GM` | `RL`, `SP`, `V`, `BAR` |
| Gramaj, termen la raft, poză-etalon | `de_stabilit` | `GM`, la propunerea `SP` | `RL`, `SP` |
| Prăjituri la 17:00 | `de_stabilit` | `GM` | `RL`, `V`, `BAR` |
| Pierdere pe zi | `de_stabilit` | `GM` | `GM` |
| Locație închisă neanunțat | `de_stabilit` | `GM` | `GM`, `RL` |
| Livrare neconfirmată | `de_stabilit` | `GM` | `LOG`, `RL`, `DEP` |
| ITP și revizie | `de_stabilit` | `GM` | `LOG`, `DEP` |
| Ingrediente critice, cu minim | `de_stabilit` | `GM`, la propunerea `DEP` | `GM`, `DEP`, `SP` |
| Minime de semifabricate | `de_stabilit` | `SP` | `SP`, `GM` |

<!-- sfârșit: standarde operaționale -->

## 7. Diferențe de lămurit

<!-- început: diferențe -->

| Ce spune regula sau cererea | Ce este în realitate |
|---|---|
| `vanz` → `cmag` lipsește | Modulul zilnic care o conținea este oprit. O înlocuiește recomandarea de la 5.1, `[gata de pornire]`; decide `RL`. |
| Raport de seară la 20:43 | Nu există. La 21:00 pleacă un rezumat către responsabili, iar la 21:30 un bilanț către `GM`. |
| `EC` este intern | O cerere ulterioară vorbește de contabilitate externă pentru validarea lunară. `de_stabilit`. |
| `EC` nu vede valori | Documentele contabile oficiale conțin sume. `EC` le deschide pe toate, `ADM` fără statul de plată, D112 și extrasele de cont; P&L-ul și marjele rămân închise. |
| `DEP` | În baza de date rolul se numește `GD`. Este același rol. |
| Trei secții `SP` | Toate au acum specificație; cea pentru Cofetărie este draft. |
| Comanda B2B intră în plan după ora-limită | Azi intră imediat, chiar neconfirmată; ora-limită numai o marchează târzie. Vezi 2.8. |

<!-- sfârșit: diferențe -->

## 8. Cum se actualizează

1. Declanșator: o specificație schimbată, o migrare SQL sau un PR nou.
2. Modifică numai secțiunea ta dintre marcajele `început` și `sfârșit`, în același PR cu schimbarea, și data ei.
3. Dacă se schimbă un pas dintre două roluri, corectează și rândul lui din capitolul 2.
4. Scrie `[live]` numai după ce ai verificat în baza live. O structură probată local rămâne `[în lucru]`.
5. Verifică regula de la început: fără nume, conturi, cifre financiare, clienți, furnizori, chei sau probleme de acces deschise.
6. Fă aceeași modificare în copia din Google Drive, `HARTA_SISTEMULUI_Madame_Magnifique`. Se editează același document, ca linkul să rămână valabil; nu se creează altul.
7. Fără acces la Drive, spune o singură dată, la final, că documentul trebuie actualizat manual.
8. Reface harta vizuală: `python3 tools/harta.py DOSAR` (circa două minute), apoi publică `harta.js` în aceeași pagină. Este un singur desen, cu fiecare casetă o singură dată; liniile se așază singure. Desenul citește stările și textele numai din acest fișier; dacă un rând a fost redenumit, scriptul se oprește și spune care.
