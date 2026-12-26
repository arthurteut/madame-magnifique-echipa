# Reguli de lucru pentru acest depozit

- **Notificări la orice funcție nouă.** Orice acțiune care schimbă ceva pentru altcineva (o tură, o comandă,
  o sarcină, o livrare) trimite notificare omului afectat și intră în jurnalul de activitate al șefilor
  (`public.act`, migrarea 0032). La acțiuni în masă pleacă un singur mesaj de om. Cerută de proprietar
  la orarul general (noiembrie 2026), ca regulă pentru tot ce se construiește de acum.
- Conținutul intern (proceduri, cifre, telefoane, liste de sarcini) nu intră în depozit: stă în Supabase.
- Pagina se construiește din `src/template.html` cu `python3 tools/pagina.py`; `index.html` nu se editează de mână.
- **Nicio a doua cale între `profiles` și `roles`.** Funcția `admin-users` citește `profiles … roles(is_admin)`; o tabelă nouă cu chei străine spre amândouă face citirea ambiguă și blochează gestionarea conturilor (s-a întâmplat cu `profile_roles`, reparat în 0040). La tabele de legătură noi, verifică și funcțiile Edge.
- **Identitatea Madame nu se schimbă.** Montserrat și Roboto, cerneală, greige, nisip și auriu, colțuri drepte, logo-ul din antet și pozele din `assets/img` rămân cum sunt. „Mai simplu” înseamnă mai puține lucruri pe ecran, nu alt stil. `src/ecrane.css` conține numai clasele ecranelor noi (`ac-`, `cal-`, `cd-`, `vt-`); nu rescrie culorile, fonturile sau componentele paginilor existente.
- **Structura paginii** (decembrie 2026): trei locuri, atât: Acum (`#/acum`, prima pagină), Calendar, Academia (sus pe calculator, `baraJos` pe telefon). Restul stă sub butonul de meniu din antet (`deschideToate`); pe calculator, paginile de lucru au și meniul din stânga (`meniuLat`), în locația aleasă (`locCurenta` / `puneLoc`). O pagină de lucru nouă se adaugă în `MENIU_PAGINI` și în `meniuLegaturi`, nu în bară. Procedurile nu au intrare proprie: se ajunge la ele din pagina magazinului și din căutare.
- **Regula de aur: un singur card, un singur buton.** La task-uri (pași din fișe și agendă) singurul buton este „Done”: fără „Nu s-a putut”, „Mai târziu” sau linkuri. Doar valorile măsurate au și câmpul lor. Sub buton apare „Cum se face”, din procedura legată de sarcină (`tasks.procedure_code` → `procedure_docs`), iar pe cardurile liniștite „Sfatul zilei”, din procedurile rolului. Nu se scrie conținut nou în cod. Ce are omul de făcut acum hotărăște `src/acum-motor.js` (funcții pure, probate cu `node tools/banc/test_motor.js`); `src/acum.js` doar citește, desenează și salvează. Un fel nou de sarcină intră ca pas în motor, cu probă, nu ca listă nouă pe ecran. Bifa unui coleg nu se suprascrie, iar limitele (ex.: temperaturi) nu se inventează în cod.
- **Previzualizarea** (`previzualizare/index.html`) este pagina reală cu date inventate în memorie, fără rețea, cu pozele din `assets/img` și fonturile din `tools/fonturi`. Se reface după `tools/pagina.py` cu `python3 tools/previzualizare.py` și se probează cu `node tools/banc/test_previzualizare.js`. Datele ei stau în `tools/previzualizare_date.js`: numai nume și cifre inventate.

## Publicare
- Site-ul live se servește din rădăcina ramurii `main`. Sursele stau pe `supabase`; istoriile lor sunt despărțite, iar `CNAME` există numai pe `main`. Nu îmbina ramurile: un merge direct are conflicte și poate atinge domeniul.
- Publici punând pe `main`, într-un singur commit, doar fișierele servite: `index.html`, `manifest.webmanifest`, `sw.js`, `assets/`. `CNAME`, `nou/` și restul rămân. Întoarcere: `git revert` pe acel commit.
- Migrările de care are nevoie pagina se aplică înainte de publicare.
