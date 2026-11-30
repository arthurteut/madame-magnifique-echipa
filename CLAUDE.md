# Reguli de lucru pentru acest depozit

- **Notificări la orice funcție nouă.** Orice acțiune care schimbă ceva pentru altcineva (o tură, o comandă,
  o sarcină, o livrare) trimite notificare omului afectat și intră în jurnalul de activitate al șefilor
  (`public.act`, migrarea 0032). La acțiuni în masă pleacă un singur mesaj de om. Cerută de proprietar
  la orarul general (noiembrie 2026), ca regulă pentru tot ce se construiește de acum.
- Conținutul intern (proceduri, cifre, telefoane, liste de sarcini) nu intră în depozit: stă în Supabase.
- Pagina se construiește din `src/template.html` cu `python3 tools/pagina.py`; `index.html` nu se editează de mână.
- **Nicio a doua cale între `profiles` și `roles`.** Funcția `admin-users` citește `profiles … roles(is_admin)`; o tabelă nouă cu chei străine spre amândouă face citirea ambiguă și blochează gestionarea conturilor (s-a întâmplat cu `profile_roles`, reparat în 0040). La tabele de legătură noi, verifică și funcțiile Edge.
- **Structura paginii** (decembrie 2026): sus rămân doar Magazine, Roluri, Academia, P&L și Admin. Paginile de lucru se deschid din meniul din stânga (`meniuLat`), în locația aleasă (`locCurenta` / `puneLoc`); pe telefon, din bara de jos (`baraJos`). O pagină de lucru nouă se adaugă în `MENIU_PAGINI` și în `meniuLegaturi`, nu în bara de sus. Procedurile nu au intrare proprie: se ajunge la ele din pagina magazinului și din căutare.
