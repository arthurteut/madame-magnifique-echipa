# Reguli de lucru pentru acest depozit

- **Notificări la orice funcție nouă.** Orice acțiune care schimbă ceva pentru altcineva (o tură, o comandă,
  o sarcină, o livrare) trimite notificare omului afectat și intră în jurnalul de activitate al șefilor
  (`public.act`, migrarea 0032). La acțiuni în masă pleacă un singur mesaj de om. Cerută de proprietar
  la orarul general (noiembrie 2026), ca regulă pentru tot ce se construiește de acum.
- Conținutul intern (proceduri, cifre, telefoane, liste de sarcini) nu intră în depozit: stă în Supabase.
- Pagina se construiește din `src/template.html` cu `python3 tools/pagina.py`; `index.html` nu se editează de mână.
- **Nicio a doua cale între `profiles` și `roles`.** Funcția `admin-users` citește `profiles … roles(is_admin)`; o tabelă nouă cu chei străine spre amândouă face citirea ambiguă și blochează gestionarea conturilor (s-a întâmplat cu `profile_roles`, reparat în 0040). La tabele de legătură noi, verifică și funcțiile Edge.
- **Structura paginii** (decembrie 2026): trei locuri, atât: Acum (`#/acum`, prima pagină), Calendar, Academia (sus pe calculator, `baraJos` pe telefon). Restul stă sub „…” (`deschideToate`); pe calculator, paginile de lucru au și meniul din stânga (`meniuLat`), în locația aleasă (`locCurenta` / `puneLoc`). O pagină de lucru nouă se adaugă în `MENIU_PAGINI` și în `meniuLegaturi`, nu în bară. Procedurile nu au intrare proprie: se ajunge la ele din pagina magazinului și din căutare.
- **Regula de aur: un singur card, un singur buton.** Ce are omul de făcut acum hotărăște `src/acum-motor.js` (funcții pure, probate cu `node tools/banc/test_motor.js`); `src/acum.js` doar citește, desenează și salvează. Un fel nou de sarcină intră ca pas în motor, cu probă, nu ca listă nouă pe ecran. Bifa unui coleg nu se suprascrie, iar limitele (ex.: temperaturi) nu se inventează în cod.
- **Previzualizarea** (`previzualizare/index.html`) este pagina reală cu date inventate în memorie, fără rețea. Se reface după `tools/pagina.py` cu `python3 tools/previzualizare.py` și se probează cu `node tools/banc/test_previzualizare.js`. Datele ei stau în `tools/previzualizare_date.js`: numai nume și cifre inventate.
