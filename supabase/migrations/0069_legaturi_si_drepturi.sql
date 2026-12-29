-- Vederi, chei străine, indecși, declanșatoare, RLS și drepturi
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0069_legaturi_si_drepturi există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

-- Valori implicite care depind de funcții.
alter table horeca.achizitii alter column organization_id set default horeca.org_curenta();
alter table horeca.agent_memory_rules alter column organization_id set default horeca.org_curenta();
alter table horeca.alerte_checklist alter column organization_id set default horeca.org_curenta();
alter table horeca.analize alter column organization_id set default horeca.org_curenta();
alter table horeca.arh_elemente alter column organization_id set default horeca.org_curenta();
alter table horeca.arh_proiecte alter column organization_id set default horeca.org_curenta();
alter table horeca.arh_puncte alter column organization_id set default horeca.org_curenta();
alter table horeca.arh_roluri alter column organization_id set default horeca.org_curenta();
alter table horeca.balanta alter column organization_id set default horeca.org_curenta();
alter table horeca.cheltuieli alter column organization_id set default horeca.org_curenta();
alter table horeca.comenzi_furnizori alter column organization_id set default horeca.org_curenta();
alter table horeca.cost_personal alter column organization_id set default horeca.org_curenta();
alter table horeca.cunostinte alter column organization_id set default horeca.org_curenta();
alter table horeca.decizii_supervizor alter column organization_id set default horeca.org_curenta();
alter table horeca.documente_gestiune alter column organization_id set default horeca.org_curenta();
alter table horeca.error_decision_log alter column organization_id set default horeca.org_curenta();
alter table horeca.importuri alter column organization_id set default horeca.org_curenta();
alter table horeca.incasari alter column organization_id set default horeca.org_curenta();
alter table horeca.mapari alter column organization_id set default horeca.org_curenta();
alter table horeca.miscari_stoc alter column organization_id set default horeca.org_curenta();
alter table horeca.payload_supervizor alter column organization_id set default horeca.org_curenta();
alter table horeca.pl_linii alter column organization_id set default horeca.org_curenta();
alter table horeca.pl_rulari alter column organization_id set default horeca.org_curenta();
alter table horeca.project_leads alter column organization_id set default horeca.org_curenta();
alter table horeca.rapoarte_agenti alter column organization_id set default horeca.org_curenta();
alter table horeca.retete alter column organization_id set default horeca.org_curenta();
alter table horeca.stocuri alter column organization_id set default horeca.org_curenta();
alter table horeca.totaluri_control alter column organization_id set default horeca.org_curenta();
alter table horeca.vanzari alter column organization_id set default horeca.org_curenta();
alter table horeca.wa_arhive alter column organization_id set default horeca.org_curenta();
alter table horeca.wa_arhive_blocuri alter column organization_id set default horeca.org_curenta();
alter table horeca.wa_comenzi alter column organization_id set default horeca.org_curenta();
alter table horeca.wa_mesaje alter column organization_id set default horeca.org_curenta();

-- Vederi.
create view horeca.arh_de_lucru with (security_invoker=true) as
SELECT p.id AS proiect_id,
    p.organization_id,
    l.id AS lead_id,
    l.sursa,
    l.cerere,
    l.este_test,
    p.entry_point,
    p.stare,
    l.creat_la,
    ( SELECT count(*) AS count
           FROM horeca.arh_elemente e
          WHERE (e.proiect_id = p.id)) AS elemente
   FROM (horeca.arh_proiecte p
     JOIN horeca.project_leads l ON ((l.id = p.lead_id)))
  WHERE ((p.stare = 'draft_neverificat'::text) AND ((p.entry_point = 'de_clasificat'::text) OR (NOT (EXISTS ( SELECT 1
           FROM horeca.arh_elemente e
          WHERE (e.proiect_id = p.id))))));

create view horeca.location_schedule with (security_invoker=true) as
SELECT l.organization_id,
    l.id AS location_id,
    'saptamanal'::text AS tip,
    h.weekday AS zi_saptamana,
    NULL::date AS zi,
    'deschis'::text AS stare,
    h.opens AS deschide,
    h.closes AS inchide,
    ''::text AS motiv,
    false AS specific
   FROM (horeca.locatii l
     JOIN space_hours h ON ((h.space_id = l.portal_space_id)))
  WHERE (l.activa AND (NOT (h.weekday = ANY (COALESCE(l.zile_inchise, '{}'::integer[])))))
UNION ALL
 SELECT l.organization_id,
    l.id AS location_id,
    'exceptie'::text AS tip,
    (EXTRACT(isodow FROM z.zi))::integer AS zi_saptamana,
    z.zi,
    z.stare,
    z.deschide,
    z.inchide,
    z.motiv,
    (z.locatie_id IS NOT NULL) AS specific
   FROM (horeca.zile_program z
     JOIN horeca.locatii l ON (((l.organization_id = z.organization_id) AND l.activa AND ((z.locatie_id IS NULL) OR (z.locatie_id = l.id)))));

create view horeca.returnate_pe_agent with (security_invoker=true) as
SELECT organization_id,
    agent,
    count(*) AS verificate,
    count(*) FILTER (WHERE (status = 'respins'::text)) AS returnate,
    round(((100.0 * (count(*) FILTER (WHERE (status = 'respins'::text)))::numeric) / (count(*))::numeric), 1) AS returnate_pct
   FROM horeca.rapoarte_agenti r
  WHERE ((status = ANY (ARRAY['aprobat'::text, 'respins'::text])) AND (NOT ((status = 'respins'::text) AND horeca.date_lipsa(audit) AND (NOT (EXISTS ( SELECT 1
           FROM horeca.error_decision_log e
          WHERE ((e.organization_id = r.organization_id) AND (e.raport_id = r.id))))))))
  GROUP BY organization_id, agent;

create view horeca.v_coduri with (security_invoker=true) as
SELECT l.organization_id,
    l.id AS locatie_id,
    c.sursa,
    c.cod_sursa,
    c.um_sursa,
    c.articol_id,
    c.factor_um,
    (c.locatie_id = l.id) AS propriu
   FROM (horeca.locatii l
     JOIN horeca.coduri_sursa c ON (((c.organization_id = l.organization_id) AND ((c.locatie_id = l.id) OR ((c.locatie_id IN ( SELECT f.id
           FROM horeca.locatii f
          WHERE ((f.organization_id = l.organization_id) AND (f.tip = 'firma'::text)))) AND (NOT (EXISTS ( SELECT 1
           FROM horeca.coduri_sursa p
          WHERE ((p.organization_id = l.organization_id) AND (p.locatie_id = l.id) AND (p.sursa = c.sursa) AND (p.cod_sursa = c.cod_sursa) AND (p.um_sursa = c.um_sursa))))))))));

create view horeca.v_coduri_nemapate with (security_invoker=true) as
WITH x AS (
         SELECT vanzari.organization_id,
            vanzari.locatie_id,
            vanzari.sursa,
            vanzari.cod_sursa,
            vanzari.denumire_sursa,
            'buc'::text AS um,
            vanzari.valoare_fara_tva AS v
           FROM horeca.vanzari
          WHERE (vanzari.tip_linie = ANY (ARRAY['vanzare'::text, 'retur'::text]))
        UNION ALL
         SELECT achizitii.organization_id,
            achizitii.locatie_id,
            achizitii.sursa,
            achizitii.cod_sursa,
            achizitii.denumire_sursa,
            achizitii.um,
            achizitii.valoare_fara_tva
           FROM horeca.achizitii
        UNION ALL
         SELECT stocuri.organization_id,
            stocuri.locatie_id,
            stocuri.sursa,
            stocuri.cod_sursa,
            stocuri.denumire_sursa,
            stocuri.um,
            0
           FROM horeca.stocuri
        )
 SELECT organization_id,
    locatie_id,
    sursa,
    cod_sursa,
    um,
    max(denumire_sursa) AS denumire,
    sum(v) AS valoare
   FROM x
  WHERE (NOT (EXISTS ( SELECT 1
           FROM horeca.v_coduri c
          WHERE ((c.organization_id = x.organization_id) AND (c.locatie_id = x.locatie_id) AND (c.sursa = x.sursa) AND (c.cod_sursa = x.cod_sursa) AND (c.um_sursa = x.um)))))
  GROUP BY organization_id, locatie_id, sursa, cod_sursa, um;

create view horeca.v_diferente_control with (security_invoker=true) as
WITH v AS (
         SELECT s.organization_id,
            s.locatie_id,
            s.data_business AS zi,
            sum(s.valoare_cu_tva) AS cu,
            sum(s.valoare_fara_tva) AS fara,
            count(DISTINCT s.bon_id) AS bonuri
           FROM (horeca.vanzari s
             JOIN horeca.locatii l ON (((l.organization_id = s.organization_id) AND (l.id = s.locatie_id) AND (l.baza_venituri = 'linii'::text))))
          WHERE (s.tip_linie = ANY (ARRAY['vanzare'::text, 'retur'::text]))
          GROUP BY s.organization_id, s.locatie_id, s.data_business
        UNION ALL
         SELECT s.organization_id,
            s.locatie_id,
            s.data_business,
            sum(s.valoare_cu_tva) AS sum,
            sum((s.valoare_cu_tva - s.tva)) AS sum,
            count(*) AS count
           FROM (horeca.documente_gestiune s
             JOIN horeca.locatii l ON (((l.organization_id = s.organization_id) AND (l.id = s.locatie_id) AND (l.baza_venituri = 'documente'::text))))
          WHERE (s.tip = 'vanzare'::text)
          GROUP BY s.organization_id, s.locatie_id, s.data_business
        )
 SELECT t.organization_id,
    t.locatie_id,
    t.data,
    t.sursa,
    t.indicator,
    t.valoare AS asteptat,
    x.gasit,
    (COALESCE(x.gasit, (0)::numeric) - t.valoare) AS diferenta
   FROM ((horeca.totaluri_control t
     LEFT JOIN v ON (((v.organization_id = t.organization_id) AND (v.locatie_id = t.locatie_id) AND (v.zi = t.data))))
     CROSS JOIN LATERAL ( SELECT
                CASE t.indicator
                    WHEN 'vanzari_cu_tva'::text THEN v.cu
                    WHEN 'vanzari_fara_tva'::text THEN v.fara
                    ELSE (v.bonuri)::numeric
                END AS gasit) x)
  WHERE (abs((COALESCE(x.gasit, (0)::numeric) - t.valoare)) > 0.50);

create view horeca.v_facturi_duble with (security_invoker=true) as
SELECT organization_id,
    furnizor_cui,
    factura_nr,
    count(DISTINCT ROW(locatie_id, nir_nr)) AS niruri,
    sum(valoare_fara_tva) AS valoare
   FROM horeca.achizitii
  WHERE (tip_linie = 'intrare'::text)
  GROUP BY organization_id, furnizor_cui, factura_nr
 HAVING (count(DISTINCT ROW(locatie_id, nir_nr)) > 1);

create view horeca.v_vanzari_la_zi with (security_invoker=true) as
SELECT l.organization_id,
    l.id AS locatie_id,
    l.nume,
    z.z AS ultima_zi_incheiata,
    COALESCE((min(d.zi) FILTER (WHERE ((j.zi IS NULL) OR (j.stare = ANY (ARRAY['eroare'::text, 'carantina'::text, 'de_lamurit'::text])))) - 1), z.z) AS la_zi_pana_la,
    max(d.zi) FILTER (WHERE (j.stare = 'incarcata'::text)) AS ultima_zi_cu_vanzari,
    count(*) FILTER (WHERE ((j.zi IS NULL) OR (j.stare = 'eroare'::text))) AS zile_lipsa,
    count(*) FILTER (WHERE (j.stare = 'carantina'::text)) AS zile_oprite,
    count(*) FILTER (WHERE (j.stare = 'de_lamurit'::text)) AS zile_de_lamurit,
    max(j.verificat_la) AS ultima_citire
   FROM ((((horeca.locatii l
     JOIN horeca.surse_autoritare s ON (((s.organization_id = l.organization_id) AND (s.locatie_id = l.id) AND (s.raport = 'vanzari_zi'::text) AND (s.sursa = 'gesto'::text))))
     CROSS JOIN LATERAL ( SELECT horeca.gv_zi_incheiata(l.organization_id, l.id) AS z) z)
     CROSS JOIN LATERAL ( SELECT (z.z - i.i) AS zi
           FROM generate_series(0, 89) i(i)) d)
     LEFT JOIN horeca.vanzari_auto_zile j ON (((j.organization_id = l.organization_id) AND (j.locatie_id = l.id) AND (j.zi = d.zi))))
  WHERE (l.activa AND (z.z IS NOT NULL))
  GROUP BY l.organization_id, l.id, l.nume, z.z;


-- Chei străine și excluderi.
alter table horeca.achizitii add constraint achizitii_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.achizitii add constraint achizitii_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.agent_memory_rules add constraint agent_memory_rules_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.agent_memory_rules add constraint agent_memory_rules_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.alerte_checklist add constraint alerte_checklist_organization_id_apel_payload_id_fkey FOREIGN KEY (organization_id, apel_payload_id) REFERENCES horeca.payload_supervizor(organization_id, id) ON DELETE SET NULL (apel_payload_id);
alter table horeca.alerte_checklist add constraint alerte_checklist_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.alerte_checklist add constraint alerte_checklist_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.alias_locatii add constraint alias_locatii_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.analize add constraint analize_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.angajati add constraint angajati_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.angajati add constraint angajati_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table horeca.api_tokens add constraint api_tokens_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.aprovizionare add constraint aprovizionare_organization_id_articol_id_fkey FOREIGN KEY (organization_id, articol_id) REFERENCES horeca.articole(organization_id, id) ON DELETE CASCADE;
alter table horeca.aprovizionare add constraint aprovizionare_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.arh_elemente add constraint arh_elemente_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id);
alter table horeca.arh_elemente add constraint arh_elemente_proiect_id_fkey FOREIGN KEY (proiect_id) REFERENCES horeca.arh_proiecte(id) ON DELETE CASCADE;
alter table horeca.arh_elemente add constraint arh_elemente_strat_fkey FOREIGN KEY (strat) REFERENCES horeca.arh_straturi(cod);
alter table horeca.arh_proiecte add constraint arh_proiecte_lead_id_fkey FOREIGN KEY (lead_id) REFERENCES horeca.project_leads(id) ON DELETE CASCADE;
alter table horeca.arh_proiecte add constraint arh_proiecte_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id);
alter table horeca.arh_puncte add constraint arh_puncte_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id);
alter table horeca.arh_puncte add constraint arh_puncte_proiect_id_fkey FOREIGN KEY (proiect_id) REFERENCES horeca.arh_proiecte(id) ON DELETE CASCADE;
alter table horeca.arh_puncte add constraint arh_puncte_strat_fkey FOREIGN KEY (strat) REFERENCES horeca.arh_straturi(cod);
alter table horeca.arh_roluri add constraint arh_roluri_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id);
alter table horeca.arh_roluri add constraint arh_roluri_proiect_id_fkey FOREIGN KEY (proiect_id) REFERENCES horeca.arh_proiecte(id) ON DELETE CASCADE;
alter table horeca.articole add constraint articole_organization_id_categorie_fkey FOREIGN KEY (organization_id, categorie) REFERENCES horeca.categorii_vanzare(organization_id, cod);
alter table horeca.articole add constraint articole_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.articole add constraint articole_organization_id_produs_in_fkey FOREIGN KEY (organization_id, produs_in) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.balanta add constraint balanta_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.balanta add constraint balanta_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.bonuri_corectie add constraint bonuri_corectie_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.bonuri_corectie add constraint bonuri_corectie_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.categorii_vanzare add constraint categorii_vanzare_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.chei_alocare add constraint chei_alocare_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.cheltuieli add constraint cheltuieli_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.cheltuieli add constraint cheltuieli_organization_id_linie_fkey FOREIGN KEY (organization_id, linie) REFERENCES horeca.linii_pl(organization_id, cod);
alter table horeca.cheltuieli add constraint cheltuieli_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.cheltuieli_planificate add constraint cheltuieli_planificate_organization_id_linie_fkey FOREIGN KEY (organization_id, linie) REFERENCES horeca.linii_pl(organization_id, cod);
alter table horeca.cheltuieli_planificate add constraint cheltuieli_planificate_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.coduri_sursa add constraint coduri_sursa_organization_id_articol_id_fkey FOREIGN KEY (organization_id, articol_id) REFERENCES horeca.articole(organization_id, id);
alter table horeca.coduri_sursa add constraint coduri_sursa_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.comenzi_furnizori add constraint comenzi_furnizori_organization_id_articol_id_fkey FOREIGN KEY (organization_id, articol_id) REFERENCES horeca.articole(organization_id, id);
alter table horeca.comenzi_furnizori add constraint comenzi_furnizori_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.cost_personal add constraint cost_personal_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.cost_personal add constraint cost_personal_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.cote_tva add constraint cote_tva_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.cunostinte add constraint cunostinte_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.decizii_conducere add constraint decizii_conducere_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.decizii_supervizor add constraint decizii_supervizor_organization_id_payload_id_fkey FOREIGN KEY (organization_id, payload_id) REFERENCES horeca.payload_supervizor(organization_id, id) ON DELETE CASCADE;
alter table horeca.documente_gestiune add constraint documente_gestiune_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.documente_gestiune add constraint documente_gestiune_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.documente_gestiune add constraint documente_gestiune_organization_id_partener_locatie_id_fkey FOREIGN KEY (organization_id, partener_locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.employee_shifts add constraint fara_suprapunere EXCLUDE USING gist (organization_id WITH =, angajat_id WITH =, tstzrange(check_in_at, COALESCE(check_out_at, 'infinity'::timestamp with time zone)) WITH &&) WHERE ((status <> 'respins'::text));
alter table horeca.employee_shifts add constraint employee_shifts_organization_id_angajat_id_fkey FOREIGN KEY (organization_id, angajat_id) REFERENCES horeca.angajati(organization_id, id) ON DELETE CASCADE;
alter table horeca.employee_shifts add constraint employee_shifts_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.error_decision_log add constraint error_decision_log_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.error_decision_log add constraint error_decision_log_organization_id_raport_id_fkey FOREIGN KEY (organization_id, raport_id) REFERENCES horeca.rapoarte_agenti(organization_id, id);
alter table horeca.gesto_deschideri add constraint gesto_deschideri_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.gesto_legatura(organization_id) ON DELETE CASCADE;
alter table horeca.gesto_legatura add constraint gesto_legatura_anunta_pe_fkey FOREIGN KEY (anunta_pe) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table horeca.gesto_legatura add constraint gesto_legatura_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.grupe_tva add constraint grupe_tva_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.harta_conturi add constraint harta_conturi_organization_id_linie_fkey FOREIGN KEY (organization_id, linie) REFERENCES horeca.linii_pl(organization_id, cod);
alter table horeca.harta_conturi add constraint harta_conturi_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.harta_locuri_munca add constraint harta_locuri_munca_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.importuri add constraint importuri_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.incasari add constraint incasari_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.incasari add constraint incasari_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.ingrediente_critice add constraint ingrediente_critice_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.ingrediente_critice add constraint ingrediente_critice_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.limite_temperatura add constraint limite_temperatura_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.limite_temperatura add constraint limite_temperatura_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.linii_pl add constraint linii_pl_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.locatii add constraint locatii_organization_id_avize_externe_la_fkey FOREIGN KEY (organization_id, avize_externe_la) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.locatii add constraint locatii_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.location_investments add constraint location_investments_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.location_investments add constraint location_investments_organization_id_location_id_fkey FOREIGN KEY (organization_id, location_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.mapari add constraint mapari_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.miscari_stoc add constraint miscari_stoc_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.miscari_stoc add constraint miscari_stoc_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.miscari_stoc add constraint miscari_stoc_organization_id_locatie_pereche_id_fkey FOREIGN KEY (organization_id, locatie_pereche_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.miscari_zi add constraint miscari_zi_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.miscari_zi add constraint miscari_zi_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON UPDATE CASCADE ON DELETE CASCADE;
alter table horeca.miscari_zile add constraint miscari_zile_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.organization_members add constraint organization_members_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.organization_members add constraint organization_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table horeca.parametri add constraint parametri_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.pasi_critici add constraint pasi_critici_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.pasi_critici add constraint pasi_critici_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.payload_supervizor add constraint payload_supervizor_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.pl_linii add constraint pl_linii_organization_id_rulare_id_fkey FOREIGN KEY (organization_id, rulare_id) REFERENCES horeca.pl_rulari(organization_id, id) ON DELETE CASCADE;
alter table horeca.pl_rulari add constraint pl_rulari_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.pnl_lines add constraint pnl_lines_organization_id_snapshot_id_fkey FOREIGN KEY (organization_id, snapshot_id) REFERENCES horeca.pnl_snapshots(organization_id, id) ON DELETE CASCADE;
alter table horeca.pnl_snapshots add constraint pnl_snapshots_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.pnl_snapshots add constraint pnl_snapshots_organization_id_location_id_fkey FOREIGN KEY (organization_id, location_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.pnl_snapshots add constraint pnl_snapshots_organization_id_production_unit_fkey FOREIGN KEY (organization_id, production_unit) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.produse_sursa add constraint produse_sursa_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.produse_sursa add constraint produse_sursa_produs_id_fkey FOREIGN KEY (produs_id) REFERENCES cmd_produse(id) ON DELETE CASCADE;
alter table horeca.project_leads add constraint project_leads_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id);
alter table horeca.rapoarte_agenti add constraint rapoarte_agenti_organization_id_analiza_id_fkey FOREIGN KEY (organization_id, analiza_id) REFERENCES horeca.analize(organization_id, id) ON DELETE CASCADE;
alter table horeca.rapoarte_agenti add constraint rapoarte_agenti_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.rapoarte_agenti add constraint rapoarte_agenti_organization_id_rulare_id_fkey FOREIGN KEY (organization_id, rulare_id) REFERENCES horeca.pl_rulari(organization_id, id) ON DELETE CASCADE;
alter table horeca.retete add constraint retete_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.retete add constraint retete_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.sectii_laborator add constraint sectii_laborator_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.semnale add constraint semnale_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.stocuri add constraint stocuri_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.stocuri add constraint stocuri_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.surse_autoritare add constraint surse_autoritare_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.tarife_angajati add constraint tarife_angajati_organization_id_angajat_id_fkey FOREIGN KEY (organization_id, angajat_id) REFERENCES horeca.angajati(organization_id, id) ON DELETE CASCADE;
alter table horeca.totaluri_control add constraint totaluri_control_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.totaluri_control add constraint totaluri_control_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.tva_categorii add constraint tva_categorii_organization_id_categorie_fkey FOREIGN KEY (organization_id, categorie) REFERENCES horeca.categorii_vanzare(organization_id, cod) ON DELETE CASCADE;
alter table horeca.vanzari add constraint vanzari_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE CASCADE;
alter table horeca.vanzari add constraint vanzari_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.vanzari_auto_probleme add constraint vanzari_auto_probleme_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.vanzari_auto_rulari add constraint vanzari_auto_rulari_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.vanzari_auto_zile add constraint vanzari_auto_zile_organization_id_import_id_fkey FOREIGN KEY (organization_id, import_id) REFERENCES horeca.importuri(organization_id, id) ON DELETE SET NULL (import_id);
alter table horeca.vanzari_auto_zile add constraint vanzari_auto_zile_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table horeca.wa_arhive add constraint wa_arhive_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.wa_arhive_blocuri add constraint wa_arhive_blocuri_organization_id_arhiva_id_fkey FOREIGN KEY (organization_id, arhiva_id) REFERENCES horeca.wa_arhive(organization_id, id) ON DELETE CASCADE;
alter table horeca.wa_comenzi add constraint wa_comenzi_organization_id_chat_id_fkey FOREIGN KEY (organization_id, chat_id) REFERENCES horeca.wa_conversatii(organization_id, chat_id) ON DELETE CASCADE;
alter table horeca.wa_conversatii add constraint wa_conversatii_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.wa_conversatii add constraint wa_conversatii_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id);
alter table horeca.wa_conversatii add constraint wa_conversatii_responsabil_user_id_fkey FOREIGN KEY (responsabil_user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table horeca.wa_mesaje add constraint wa_mesaje_organization_id_chat_id_fkey FOREIGN KEY (organization_id, chat_id) REFERENCES horeca.wa_conversatii(organization_id, chat_id) ON DELETE CASCADE;
alter table horeca.zile_program add constraint zile_program_organization_id_fkey FOREIGN KEY (organization_id) REFERENCES horeca.organizations(id) ON DELETE CASCADE;
alter table horeca.zile_program add constraint zile_program_organization_id_locatie_id_fkey FOREIGN KEY (organization_id, locatie_id) REFERENCES horeca.locatii(organization_id, id) ON DELETE CASCADE;
alter table public.cmag_comenzi add constraint cmag_comenzi_comanda_id_fkey FOREIGN KEY (comanda_id) REFERENCES cmd_comenzi(id) ON DELETE SET NULL;
alter table public.cmag_comenzi add constraint cmag_comenzi_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.cmag_comenzi add constraint cmag_comenzi_zi_fkey FOREIGN KEY (zi) REFERENCES cmag_zile(zi) ON DELETE CASCADE;
alter table public.cmag_fixa add constraint cmag_fixa_produs_id_fkey FOREIGN KEY (produs_id) REFERENCES cmd_produse(id) ON DELETE SET NULL;
alter table public.cmag_fixa add constraint cmag_fixa_sectie_fkey FOREIGN KEY (sectie) REFERENCES cmd_sectii(cod);
alter table public.cmag_fixa add constraint cmag_fixa_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.cmag_linii add constraint cmag_linii_produs_id_fkey FOREIGN KEY (produs_id) REFERENCES cmd_produse(id) ON DELETE SET NULL;
alter table public.cmag_linii add constraint cmag_linii_sectie_fkey FOREIGN KEY (sectie) REFERENCES cmd_sectii(cod);
alter table public.cmag_linii add constraint cmag_linii_zi_space_id_fkey FOREIGN KEY (zi, space_id) REFERENCES cmag_comenzi(zi, space_id) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.cmag_minim add constraint cmag_minim_produs_id_fkey FOREIGN KEY (produs_id) REFERENCES cmd_produse(id) ON DELETE CASCADE;
alter table public.cmd_clienti add constraint cmd_clienti_pregatit_la_fkey FOREIGN KEY (pregatit_la) REFERENCES spaces(id);
alter table public.cmd_comenzi add constraint cmd_comenzi_pregatit_la_fkey FOREIGN KEY (pregatit_la) REFERENCES spaces(id);
alter table public.cmd_poze add constraint cmd_poze_comanda_id_fkey FOREIGN KEY (comanda_id) REFERENCES cmd_comenzi(id) ON DELETE CASCADE;
alter table public.mesaje add constraint mesaje_semnalare_id_fkey FOREIGN KEY (semnalare_id) REFERENCES semnalari(id) ON DELETE CASCADE;
alter table public.mesaje add constraint mesaje_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON DELETE CASCADE;
alter table public.mesaje add constraint mesaje_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(user_id) ON DELETE CASCADE;
alter table public.mesaje_cuvinte add constraint mesaje_cuvinte_fel_fkey FOREIGN KEY (fel) REFERENCES mesaje_drumuri(fel);
alter table public.mesaje_oameni add constraint mesaje_oameni_mesaj_id_fkey FOREIGN KEY (mesaj_id) REFERENCES mesaje(id) ON DELETE CASCADE;
alter table public.mesaje_oameni add constraint mesaje_oameni_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(user_id) ON DELETE CASCADE;
alter table public.prod_comenzi_umbra add constraint prod_comenzi_umbra_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON DELETE CASCADE;
alter table public.prod_compozitie add constraint prod_compozitie_produs_fkey FOREIGN KEY (produs) REFERENCES prod_produse(cod) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_compozitie add constraint prod_compozitie_semi_fkey FOREIGN KEY (semi) REFERENCES prod_semi(cod) ON UPDATE CASCADE;
alter table public.prod_gata add constraint prod_gata_anulat_de_fkey FOREIGN KEY (anulat_de) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.prod_gata add constraint prod_gata_de_fkey FOREIGN KEY (de) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.prod_gata add constraint prod_gata_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON DELETE CASCADE;
alter table public.prod_produse add constraint prod_produse_produs_id_fkey FOREIGN KEY (produs_id) REFERENCES cmd_produse(id) ON DELETE SET NULL;
alter table public.prod_semi_ingrediente add constraint prod_semi_ingrediente_ingredient_fkey FOREIGN KEY (ingredient) REFERENCES prod_ingrediente(cod) ON UPDATE CASCADE;
alter table public.prod_semi_ingrediente add constraint prod_semi_ingrediente_semi_fkey FOREIGN KEY (semi) REFERENCES prod_semi(cod) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_stoc add constraint prod_stoc_ingredient_fkey FOREIGN KEY (ingredient) REFERENCES prod_ingrediente(cod) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_stoc add constraint prod_stoc_numarat_de_fkey FOREIGN KEY (numarat_de) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.prod_stoc add constraint prod_stoc_semi_fkey FOREIGN KEY (semi) REFERENCES prod_semi(cod) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_surse add constraint prod_surse_ingredient_fkey FOREIGN KEY (ingredient) REFERENCES prod_ingrediente(cod) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_variante add constraint prod_variante_produs_fara_semi_fkey FOREIGN KEY (produs, fara_semi) REFERENCES prod_compozitie(produs, semi) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.prod_variante add constraint prod_variante_produs_semi_fkey FOREIGN KEY (produs, semi) REFERENCES prod_compozitie(produs, semi) ON UPDATE CASCADE ON DELETE CASCADE;
alter table public.rebut_bonuri add constraint rebut_bonuri_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id);
alter table public.rebut_bonuri add constraint rebut_bonuri_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.rebut_linii add constraint rebut_linii_bon_id_fkey FOREIGN KEY (bon_id) REFERENCES rebut_bonuri(id);
alter table public.rebut_linii add constraint rebut_linii_mesaj_id_fkey FOREIGN KEY (mesaj_id) REFERENCES mesaje(id) ON DELETE SET NULL;
alter table public.rebut_linii add constraint rebut_linii_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id);
alter table public.rebut_linii add constraint rebut_linii_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.rec_facturi add constraint rec_facturi_poza_id_fkey FOREIGN KEY (poza_id) REFERENCES rec_poze(id);
alter table public.rec_facturi add constraint rec_facturi_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON UPDATE CASCADE;
alter table public.rec_legaturi add constraint rec_legaturi_produs_fkey FOREIGN KEY (produs) REFERENCES rec_produse(cod) ON UPDATE CASCADE;
alter table public.rec_linii add constraint rec_linii_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES rec_facturi(id) ON DELETE CASCADE;
alter table public.rec_poze add constraint rec_poze_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON UPDATE CASCADE;
alter table public.rec_preturi add constraint rec_preturi_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES rec_facturi(id) ON DELETE CASCADE;
alter table public.rec_raspunsuri add constraint rec_raspunsuri_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES rec_facturi(id) ON DELETE CASCADE;
alter table public.reguli_teren_zile add constraint reguli_teren_zile_de_fkey FOREIGN KEY (de) REFERENCES profiles(user_id) ON DELETE SET NULL;
alter table public.reguli_teren_zile add constraint reguli_teren_zile_space_id_fkey FOREIGN KEY (space_id) REFERENCES spaces(id) ON DELETE CASCADE;

-- Indecși.
CREATE INDEX achizitii_organization_id_cod_sursa_nir_data_idx ON horeca.achizitii USING btree (organization_id, cod_sursa, nir_data DESC);
CREATE INDEX achizitii_organization_id_locatie_id_nir_data_idx ON horeca.achizitii USING btree (organization_id, locatie_id, nir_data);
CREATE INDEX analize_organization_id_tip_id_idx ON horeca.analize USING btree (organization_id, tip, id DESC);
CREATE INDEX arh_elemente_proiect_id_nivel_pozitie_idx ON horeca.arh_elemente USING btree (proiect_id, nivel, pozitie);
CREATE UNIQUE INDEX bonuri_corectie_deschise ON horeca.bonuri_corectie USING btree (organization_id, locatie_id, raport, de_la, pana_la) WHERE (rezolvat_la IS NULL);
CREATE INDEX cheltuieli_organization_id_locatie_id_data_document_idx ON horeca.cheltuieli USING btree (organization_id, locatie_id, data_document);
CREATE INDEX documente_gestiune_organization_id_locatie_id_data_business_idx ON horeca.documente_gestiune USING btree (organization_id, locatie_id, data_business);
CREATE INDEX employee_shifts_organization_id_locatie_id_check_in_at_idx ON horeca.employee_shifts USING btree (organization_id, locatie_id, check_in_at);
CREATE INDEX error_decision_log_organization_id_agent_responsabil_status_idx ON horeca.error_decision_log USING btree (organization_id, agent_sursa, status);
CREATE INDEX error_decision_log_reguli_active ON horeca.error_decision_log USING btree (organization_id, agent_sursa) WHERE (status = 'regula_activa'::text);
CREATE INDEX importuri_organization_id_locatie_id_raport_de_la_pana_la_s_idx ON horeca.importuri USING btree (organization_id, locatie_id, raport, de_la, pana_la, status);
CREATE INDEX incasari_organization_id_locatie_id_data_business_idx ON horeca.incasari USING btree (organization_id, locatie_id, data_business);
CREATE INDEX locatii_geofence_idx ON horeca.locatii USING gist (geofence);
CREATE UNIQUE INDEX locatii_portal_space ON horeca.locatii USING btree (portal_space_id) WHERE (portal_space_id IS NOT NULL);
CREATE INDEX location_investments_loc ON horeca.location_investments USING btree (organization_id, location_id);
CREATE UNIQUE INDEX o_mapare_aprobata ON horeca.mapari USING btree (organization_id, locatie_id, sursa, raport, semnatura) WHERE (status = 'aprobat'::text);
CREATE INDEX miscari_stoc_organization_id_locatie_id_data_idx ON horeca.miscari_stoc USING btree (organization_id, locatie_id, data);
CREATE INDEX organization_members_user_id_idx ON horeca.organization_members USING btree (user_id) WHERE activ;
CREATE INDEX pl_rulari_organization_id_pana_la_de_la_idx ON horeca.pl_rulari USING btree (organization_id, pana_la DESC, de_la);
CREATE INDEX pnl_lines_snapshot ON horeca.pnl_lines USING btree (organization_id, snapshot_id);
CREATE INDEX pnl_snapshots_perioada ON horeca.pnl_snapshots USING btree (organization_id, perioada_start, perioada_end, calculat_la DESC);
CREATE INDEX stocuri_organization_id_locatie_id_data_idx ON horeca.stocuri USING btree (organization_id, locatie_id, data);
CREATE INDEX vanzari_organization_id_locatie_id_data_business_idx ON horeca.vanzari USING btree (organization_id, locatie_id, data_business);
CREATE UNIQUE INDEX vanzari_auto_probleme_deschise ON horeca.vanzari_auto_probleme USING btree (organization_id, cheie) WHERE (inchisa_la IS NULL);
CREATE INDEX vanzari_auto_rulari_timp ON horeca.vanzari_auto_rulari USING btree (organization_id, inceput DESC);
CREATE INDEX wa_comenzi_organization_id_status_id_idx ON horeca.wa_comenzi USING btree (organization_id, status, id);
CREATE INDEX wa_mesaje_organization_id_status_chat_id_trimis_la_idx ON horeca.wa_mesaje USING btree (organization_id, status, chat_id, trimis_la);
CREATE INDEX cmd_clienti_pregatit_la ON public.cmd_clienti USING btree (pregatit_la) WHERE (pregatit_la IS NOT NULL);
CREATE INDEX cmd_comenzi_pregatit_la ON public.cmd_comenzi USING btree (pregatit_la, zi) WHERE (pregatit_la IS NOT NULL);
CREATE INDEX mesaje_dedup ON public.mesaje USING btree (user_id, fel, space_id, created_at DESC);
CREATE INDEX mesaje_om ON public.mesaje USING btree (user_id, created_at DESC);
CREATE INDEX mesaje_oameni_om ON public.mesaje_oameni USING btree (user_id, mesaj_id DESC);
CREATE INDEX prod_gata_viu ON public.prod_gata USING btree (ce, space_id, id DESC) WHERE (anulat_la IS NULL);
CREATE INDEX prod_stoc_ce ON public.prod_stoc USING btree (COALESCE(semi, ingredient), zi DESC, id DESC);
CREATE INDEX rebut_linii_anexa ON public.rebut_linii USING btree (space_id, zi) WHERE (bon_id IS NULL);
CREATE INDEX rebut_linii_loc ON public.rebut_linii USING btree (space_id, bon_id, zi);
CREATE INDEX rebut_linii_mesaj ON public.rebut_linii USING btree (mesaj_id);
CREATE INDEX rebut_linii_produs ON public.rebut_linii USING btree (space_id, cod, zi);
CREATE INDEX rec_facturi_loc ON public.rec_facturi USING btree (space_id, numarat_la);
CREATE INDEX rec_facturi_lucru ON public.rec_facturi USING btree (id) WHERE (cerut > lucrat);
CREATE UNIQUE INDEX rec_facturi_o_data ON public.rec_facturi USING btree (furnizor_cui, upper(regexp_replace(numar, '[^[:alnum:]]'::text, ''::text, 'g'::text)), data_facturii) WHERE ((inchis_ca IS DISTINCT FROM 'nu'::text) AND (inchis_ca IS DISTINCT FROM 'recitire'::text));
CREATE INDEX rec_linii_expira ON public.rec_linii USING btree (expira) WHERE ((expira IS NOT NULL) AND (expira_gata_la IS NULL));

-- Declanșatoare.
CREATE TRIGGER arh_doar_omul_aproba BEFORE UPDATE ON horeca.arh_proiecte FOR EACH ROW EXECUTE FUNCTION horeca.arh_doar_omul_aproba();
CREATE TRIGGER pontaj_geo_decis AFTER UPDATE OF decis_la ON horeca.employee_shifts FOR EACH ROW WHEN ((new.decis_la IS DISTINCT FROM old.decis_la)) EXECUTE FUNCTION pontaj_geo_decis();
CREATE TRIGGER bon_de_corectie AFTER INSERT OR UPDATE OF status, raport_validare ON horeca.importuri FOR EACH ROW EXECUTE FUNCTION horeca.bon_de_corectie();
CREATE TRIGGER limita_schimbata BEFORE UPDATE ON horeca.limite_temperatura FOR EACH ROW EXECUTE FUNCTION horeca.limita_schimbata();
CREATE TRIGGER apara_portalul BEFORE INSERT OR UPDATE ON horeca.locatii FOR EACH ROW EXECUTE FUNCTION horeca.apara_portalul();
CREATE TRIGGER investitie_rata BEFORE INSERT OR UPDATE ON horeca.location_investments FOR EACH ROW EXECUTE FUNCTION horeca.investitie_rata();
CREATE TRIGGER pune_parametrii_alerte AFTER INSERT ON horeca.organizations FOR EACH ROW EXECUTE FUNCTION horeca.pune_parametrii_alerte();
CREATE TRIGGER pune_parametrii_operare AFTER INSERT ON horeca.organizations FOR EACH ROW EXECUTE FUNCTION horeca.pune_parametrii_operare();
CREATE TRIGGER pnl_linii_inchise BEFORE INSERT OR DELETE OR UPDATE ON horeca.pnl_lines FOR EACH ROW EXECUTE FUNCTION horeca.pnl_linii_inchise();
CREATE TRIGGER pnl_poarta BEFORE INSERT OR UPDATE ON horeca.pnl_snapshots FOR EACH ROW EXECUTE FUNCTION horeca.pnl_poarta();
CREATE TRIGGER lead_deschide_proiect AFTER INSERT ON horeca.project_leads FOR EACH ROW EXECUTE FUNCTION horeca.lead_deschide_proiect();
CREATE TRIGGER raport_respins AFTER UPDATE OF status ON horeca.rapoarte_agenti FOR EACH ROW WHEN (((new.status = 'respins'::text) AND ((old.status IS DISTINCT FROM new.status) OR (old.motiv_audit IS DISTINCT FROM new.motiv_audit)) AND ((NOT (new.audit IS DISTINCT FROM old.audit)) OR (NOT horeca.date_lipsa(new.audit))))) EXECUTE FUNCTION horeca.respins_in_registru();
CREATE TRIGGER wa_anunta AFTER INSERT OR UPDATE OF de_verificat ON horeca.wa_comenzi FOR EACH ROW WHEN ((new.status = 'de_confirmat'::text)) EXECUTE FUNCTION horeca.wa_anunta();
CREATE TRIGGER pontaj_in_pl AFTER INSERT OR DELETE OR UPDATE ON public.clockings FOR EACH ROW EXECUTE FUNCTION pontaj_in_pl();
CREATE TRIGGER cmd_client_loc BEFORE INSERT OR UPDATE OF pregatit_la ON public.cmd_clienti FOR EACH ROW EXECUTE FUNCTION cmd_client_loc();
CREATE TRIGGER prod_schimbata AFTER UPDATE OF zi, stare ON public.cmd_comenzi FOR EACH ROW EXECUTE FUNCTION prod_comanda_schimbata();
CREATE TRIGGER cmag_refuz AFTER UPDATE ON public.cmd_linii REFERENCING OLD TABLE AS vechi NEW TABLE AS noi FOR EACH STATEMENT EXECUTE FUNCTION cmag_refuz();
CREATE TRIGGER prod_schimbata AFTER INSERT OR DELETE OR UPDATE ON public.cmd_linii FOR EACH ROW EXECUTE FUNCTION prod_comanda_schimbata();
CREATE TRIGGER mesaj_sters AFTER DELETE ON public.mesaje FOR EACH ROW EXECUTE FUNCTION mesaj_sters();
CREATE TRIGGER proceduri_noi_anunta AFTER INSERT ON public.procedure_docs REFERENCING NEW TABLE AS noi FOR EACH STATEMENT EXECUTE FUNCTION horeca.proceduri_noi_anunta();
CREATE TRIGGER a_roluri_cu_cifre BEFORE INSERT OR DELETE OR UPDATE ON public.profile_roles FOR EACH ROW EXECUTE FUNCTION pazeste_rolurile_cu_cifre();
CREATE TRIGGER pontaj_sincron_acces AFTER INSERT OR DELETE OR UPDATE ON public.profile_spaces FOR EACH ROW EXECUTE FUNCTION pontaj_sincron_acces();
CREATE TRIGGER a_roluri_cu_cifre BEFORE INSERT OR DELETE OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION pazeste_rolurile_cu_cifre();
CREATE TRIGGER pontaj_sincron_acces AFTER INSERT OR UPDATE OF active, role_code ON public.profiles FOR EACH ROW EXECUTE FUNCTION pontaj_sincron_acces();
CREATE TRIGGER rec_de_lucru AFTER UPDATE OF cerut ON public.rec_facturi FOR EACH STATEMENT EXECUTE FUNCTION rec_de_lucru();
CREATE TRIGGER a_roluri_cu_cifre BEFORE INSERT OR DELETE OR UPDATE ON public.role_section_access FOR EACH ROW EXECUTE FUNCTION pazeste_rolurile_cu_cifre();
drop trigger semnalare_anunta on public.semnalari;
CREATE TRIGGER semnalare_anunta AFTER INSERT OR UPDATE ON public.semnalari FOR EACH ROW WHEN ((COALESCE(current_setting('mm.mesaj'::text, true), ''::text) <> 'tacut'::text)) EXECUTE FUNCTION semnalare_anunta();
CREATE TRIGGER fara_pontaj_pus BEFORE INSERT ON public.shifts FOR EACH ROW WHEN (new.fara_pontaj) EXECUTE FUNCTION shifts_fara_pontaj_pazit();
CREATE TRIGGER fara_pontaj_schimbat BEFORE UPDATE ON public.shifts FOR EACH ROW WHEN ((new.fara_pontaj IS DISTINCT FROM old.fara_pontaj)) EXECUTE FUNCTION shifts_fara_pontaj_pazit();

-- Reguli de acces (RLS).
create policy conducerea_citeste on horeca.achizitii for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.achizitii as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.achizitii for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.achizitii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.achizitii for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.agent_memory_rules for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.agent_memory_rules for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.agent_memory_rules for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.agent_memory_rules for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.alerte_checklist for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.alerte_checklist for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.alerte_checklist for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.alias_locatii for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.alias_locatii for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.alias_locatii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.analize for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.analize as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.analize for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.analize for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.angajati for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.angajati for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.angajati as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.angajati for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.aprovizionare for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.aprovizionare for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.aprovizionare for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.arh_elemente for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.arh_elemente for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.arh_elemente for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.arh_proiecte for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.arh_proiecte for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.arh_proiecte for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.arh_proiecte for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.arh_puncte for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.arh_puncte for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.arh_puncte for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.arh_roluri for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.arh_roluri for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.arh_roluri for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy toti_citesc on horeca.arh_straturi for select to authenticated, horeca_service
  using (true);
create policy conducerea_citeste on horeca.articole for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.articole for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.articole for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.balanta for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.balanta for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.balanta for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy contabila_si_conducerea on horeca.bonuri_corectie for select to authenticated
  using ((horeca.pnl_drept(organization_id) = ANY (ARRAY['complet'::text, 'control'::text])));
create policy serviciu on horeca.bonuri_corectie for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.categorii_vanzare for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.categorii_vanzare for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.categorii_vanzare for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.chei_alocare for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.chei_alocare for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.chei_alocare as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.chei_alocare for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.cheltuieli for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.cheltuieli for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.cheltuieli for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.cheltuieli_planificate for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.cheltuieli_planificate for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.cheltuieli_planificate as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.cheltuieli_planificate for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.coduri_sursa for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.coduri_sursa for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.coduri_sursa for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.comenzi_furnizori for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.comenzi_furnizori for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.comenzi_furnizori for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.comenzi_furnizori for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.cost_personal for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.cost_personal for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.cost_personal for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.cote_tva for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.cote_tva for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.cote_tva for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.cunostinte for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.cunostinte for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.cunostinte for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.cunostinte for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.decizii_conducere for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.decizii_conducere as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.decizii_conducere for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.decizii_supervizor for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.decizii_supervizor as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.decizii_supervizor for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.decizii_supervizor for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.documente_gestiune for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.documente_gestiune as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.documente_gestiune for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.documente_gestiune for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.documente_gestiune for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.employee_shifts for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy managerul_citeste on horeca.employee_shifts for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy omul_isi_vede_pontajul on horeca.employee_shifts for select to authenticated
  using ((angajat_id = ( SELECT horeca.angajatul_meu(employee_shifts.organization_id) AS angajatul_meu)));
create policy serviciu_citeste on horeca.employee_shifts for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.error_decision_log for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.error_decision_log for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.error_decision_log for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.error_decision_log for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.grupe_tva for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.grupe_tva for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.grupe_tva for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.harta_conturi for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.harta_conturi for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.harta_conturi for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.harta_locuri_munca for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.harta_locuri_munca for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.harta_locuri_munca for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.importuri for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.importuri for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.importuri for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.incasari for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.incasari as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.incasari for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.incasari for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.incasari for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea on horeca.ingrediente_critice for all to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text))
  with check ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.ingrediente_critice for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.limite_temperatura for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.limite_temperatura for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.limite_temperatura for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.linii_pl for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.linii_pl for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.linii_pl for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.locatii for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.locatii for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy managerul_isi_vede_locatiile on horeca.locatii for select to authenticated
  using (horeca.vede_locatia(organization_id, id));
create policy serviciu_citeste on horeca.locatii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea on horeca.location_investments for all to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text))
  with check ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.location_investments for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.mapari for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.mapari for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.mapari for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.miscari_stoc for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.miscari_stoc as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.miscari_stoc for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.miscari_stoc for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.miscari_stoc for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.organization_members for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_citeste on horeca.organizations for select to authenticated
  using (horeca.are_rol(id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.organizations for select to horeca_service
  using ((id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.parametri for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.parametri for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.parametri for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.pasi_critici for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.pasi_critici for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.pasi_critici for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.payload_supervizor for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.payload_supervizor for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.payload_supervizor for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.pl_linii for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.pl_linii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.pl_linii for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.pl_rulari for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.pl_rulari for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.pl_rulari for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy dreptul_pe_pnl on horeca.pnl_lines for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu on horeca.pnl_lines for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy dreptul_pe_pnl on horeca.pnl_snapshots for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu on horeca.pnl_snapshots for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.project_leads for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.project_leads for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.project_leads for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.project_leads for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.rapoarte_agenti for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.rapoarte_agenti for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.rapoarte_agenti for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.retete for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.retete as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.retete for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.retete for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.sectii_laborator for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.sectii_laborator for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.sectii_laborator for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.semnale for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.semnale for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.stocuri for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.stocuri as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.stocuri for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.stocuri for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.stocuri for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.surse_autoritare for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.surse_autoritare for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.surse_autoritare for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.tarife_angajati for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.tarife_angajati for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.tarife_angajati as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.tarife_angajati for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.totaluri_control for select to authenticated
  using ((horeca.pnl_drept(organization_id) = 'complet'::text));
create policy serviciu_citeste on horeca.totaluri_control for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.totaluri_control for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.tva_categorii for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.tva_categorii for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.tva_categorii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.vanzari for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.vanzari as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy managerul_citeste on horeca.vanzari for select to authenticated
  using (horeca.vede_locatia(organization_id, locatie_id));
create policy serviciu_citeste on horeca.vanzari for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.vanzari for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.vanzari_auto_probleme for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.vanzari_auto_probleme as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.vanzari_auto_probleme for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.vanzari_auto_rulari for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.vanzari_auto_rulari as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.vanzari_auto_rulari for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.vanzari_auto_zile for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy fara_pnl on horeca.vanzari_auto_zile as restrictive for all to authenticated
  using (((horeca.pnl_drept(organization_id) = 'complet'::text) OR (NOT horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))));
create policy serviciu_citeste on horeca.vanzari_auto_zile for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.wa_arhive for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.wa_arhive for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.wa_arhive for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.wa_arhive_blocuri for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.wa_arhive_blocuri for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.wa_arhive_blocuri for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.wa_comenzi for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.wa_comenzi for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.wa_comenzi for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.wa_conversatii for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.wa_conversatii for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.wa_conversatii for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.wa_mesaje for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.wa_mesaje for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy serviciu_scrie on horeca.wa_mesaje for all to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)))
  with check ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy conducerea_citeste on horeca.zile_program for select to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy conducerea_scrie on horeca.zile_program for all to authenticated
  using (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]))
  with check (horeca.are_rol(organization_id, ARRAY['owner'::text, 'finance'::text]));
create policy serviciu_citeste on horeca.zile_program for select to horeca_service
  using ((organization_id = ( SELECT horeca.org_curenta() AS org_curenta)));
create policy "pozele comenzii: cine vede comanda" on public.cmd_poze for select to authenticated
  using (cmd_vede_id(comanda_id));
create policy serviciu_citeste on public.space_hours for select to horeca_service
  using (true);

-- Drepturi pe tabele.
revoke select, insert, update, delete on horeca.achizitii from public, anon, authenticated, service_role;
grant select on horeca.achizitii to authenticated;
grant delete, insert, select, update on horeca.achizitii to horeca_service;
grant delete, insert, select, update on horeca.achizitii to service_role;
revoke select, insert, update, delete on horeca.agent_memory_rules from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.agent_memory_rules to authenticated;
grant delete, insert, select, update on horeca.agent_memory_rules to horeca_service;
grant delete, insert, select, update on horeca.agent_memory_rules to service_role;
revoke select, insert, update, delete on horeca.alerte_checklist from public, anon, authenticated, service_role;
grant select on horeca.alerte_checklist to authenticated;
grant delete, insert, select, update on horeca.alerte_checklist to horeca_service;
grant delete, insert, select, update on horeca.alerte_checklist to service_role;
revoke select, insert, update, delete on horeca.alias_locatii from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.alias_locatii to authenticated;
grant select on horeca.alias_locatii to horeca_service;
grant delete, insert, select, update on horeca.alias_locatii to service_role;
revoke select, insert, update, delete on horeca.analize from public, anon, authenticated, service_role;
grant select on horeca.analize to authenticated;
grant delete, insert, select, update on horeca.analize to horeca_service;
grant delete, insert, select, update on horeca.analize to service_role;
revoke select, insert, update, delete on horeca.angajati from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.angajati to authenticated;
grant select on horeca.angajati to horeca_service;
grant delete, insert, select, update on horeca.angajati to service_role;
revoke select, insert, update, delete on horeca.api_tokens from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.api_tokens to service_role;
revoke select, insert, update, delete on horeca.aprovizionare from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.aprovizionare to authenticated;
grant select on horeca.aprovizionare to horeca_service;
grant delete, insert, select, update on horeca.aprovizionare to service_role;
revoke select, insert, update, delete on horeca.arh_de_lucru from public, anon, authenticated, service_role;
grant select on horeca.arh_de_lucru to authenticated;
grant select on horeca.arh_de_lucru to horeca_service;
grant select on horeca.arh_de_lucru to service_role;
revoke select, insert, update, delete on horeca.arh_elemente from public, anon, authenticated, service_role;
grant select on horeca.arh_elemente to authenticated;
grant delete, insert, select, update on horeca.arh_elemente to horeca_service;
grant delete, insert, select, update on horeca.arh_elemente to service_role;
revoke select, insert, update, delete on horeca.arh_proiecte from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.arh_proiecte to authenticated;
grant delete, insert, select, update on horeca.arh_proiecte to horeca_service;
grant delete, insert, select, update on horeca.arh_proiecte to service_role;
revoke select, insert, update, delete on horeca.arh_puncte from public, anon, authenticated, service_role;
grant select on horeca.arh_puncte to authenticated;
grant delete, insert, select, update on horeca.arh_puncte to horeca_service;
grant delete, insert, select, update on horeca.arh_puncte to service_role;
revoke select, insert, update, delete on horeca.arh_roluri from public, anon, authenticated, service_role;
grant select on horeca.arh_roluri to authenticated;
grant delete, insert, select, update on horeca.arh_roluri to horeca_service;
grant delete, insert, select, update on horeca.arh_roluri to service_role;
revoke select, insert, update, delete on horeca.arh_straturi from public, anon, authenticated, service_role;
grant select on horeca.arh_straturi to authenticated;
grant select on horeca.arh_straturi to horeca_service;
grant delete, insert, select, update on horeca.arh_straturi to service_role;
revoke select, insert, update, delete on horeca.arhiva_roluri from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.arhiva_texte from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.articole from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.articole to authenticated;
grant select on horeca.articole to horeca_service;
grant delete, insert, select, update on horeca.articole to service_role;
revoke select, insert, update, delete on horeca.balanta from public, anon, authenticated, service_role;
grant select on horeca.balanta to authenticated;
grant delete, insert, select, update on horeca.balanta to horeca_service;
grant delete, insert, select, update on horeca.balanta to service_role;
revoke select, insert, update, delete on horeca.bonuri_corectie from public, anon, authenticated, service_role;
grant select on horeca.bonuri_corectie to authenticated;
grant select on horeca.bonuri_corectie to horeca_service;
grant delete, insert, select, update on horeca.bonuri_corectie to service_role;
revoke select, insert, update, delete on horeca.categorii_vanzare from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.categorii_vanzare to authenticated;
grant select on horeca.categorii_vanzare to horeca_service;
grant delete, insert, select, update on horeca.categorii_vanzare to service_role;
revoke select, insert, update, delete on horeca.chei_alocare from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.chei_alocare to authenticated;
grant select on horeca.chei_alocare to horeca_service;
grant delete, insert, select, update on horeca.chei_alocare to service_role;
revoke select, insert, update, delete on horeca.cheltuieli from public, anon, authenticated, service_role;
grant select on horeca.cheltuieli to authenticated;
grant delete, insert, select, update on horeca.cheltuieli to horeca_service;
grant delete, insert, select, update on horeca.cheltuieli to service_role;
revoke select, insert, update, delete on horeca.cheltuieli_planificate from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.cheltuieli_planificate to authenticated;
grant select on horeca.cheltuieli_planificate to horeca_service;
grant delete, insert, select, update on horeca.cheltuieli_planificate to service_role;
revoke select, insert, update, delete on horeca.coduri_sursa from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.coduri_sursa to authenticated;
grant select on horeca.coduri_sursa to horeca_service;
grant delete, insert, select, update on horeca.coduri_sursa to service_role;
revoke select, insert, update, delete on horeca.comenzi_furnizori from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.comenzi_furnizori to authenticated;
grant delete, insert, select, update on horeca.comenzi_furnizori to horeca_service;
grant delete, insert, select, update on horeca.comenzi_furnizori to service_role;
revoke select, insert, update, delete on horeca.cost_personal from public, anon, authenticated, service_role;
grant select on horeca.cost_personal to authenticated;
grant delete, insert, select, update on horeca.cost_personal to horeca_service;
grant delete, insert, select, update on horeca.cost_personal to service_role;
revoke select, insert, update, delete on horeca.cote_tva from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.cote_tva to authenticated;
grant select on horeca.cote_tva to horeca_service;
grant delete, insert, select, update on horeca.cote_tva to service_role;
revoke select, insert, update, delete on horeca.cunostinte from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.cunostinte to authenticated;
grant delete, insert, select, update on horeca.cunostinte to horeca_service;
grant delete, insert, select, update on horeca.cunostinte to service_role;
revoke select, insert, update, delete on horeca.decizii_conducere from public, anon, authenticated, service_role;
grant select on horeca.decizii_conducere to authenticated;
grant select on horeca.decizii_conducere to horeca_service;
grant delete, insert, select, update on horeca.decizii_conducere to service_role;
revoke select, insert, update, delete on horeca.decizii_supervizor from public, anon, authenticated, service_role;
grant select on horeca.decizii_supervizor to authenticated;
grant delete, insert, select, update on horeca.decizii_supervizor to horeca_service;
grant delete, insert, select, update on horeca.decizii_supervizor to service_role;
revoke select, insert, update, delete on horeca.documente_gestiune from public, anon, authenticated, service_role;
grant select on horeca.documente_gestiune to authenticated;
grant delete, insert, select, update on horeca.documente_gestiune to horeca_service;
grant delete, insert, select, update on horeca.documente_gestiune to service_role;
revoke select, insert, update, delete on horeca.employee_shifts from public, anon, authenticated, service_role;
grant select on horeca.employee_shifts to authenticated;
grant select on horeca.employee_shifts to horeca_service;
grant delete, insert, select, update on horeca.employee_shifts to service_role;
revoke select, insert, update, delete on horeca.error_decision_log from public, anon, authenticated, service_role;
grant insert, select, update on horeca.error_decision_log to authenticated;
grant insert, select, update on horeca.error_decision_log to horeca_service;
grant delete, insert, select, update on horeca.error_decision_log to service_role;
revoke select, insert, update, delete on horeca.gesto_deschideri from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.gesto_legatura from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.grupe_tva from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.grupe_tva to authenticated;
grant select on horeca.grupe_tva to horeca_service;
grant delete, insert, select, update on horeca.grupe_tva to service_role;
revoke select, insert, update, delete on horeca.harta_conturi from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.harta_conturi to authenticated;
grant select on horeca.harta_conturi to horeca_service;
grant delete, insert, select, update on horeca.harta_conturi to service_role;
revoke select, insert, update, delete on horeca.harta_locuri_munca from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.harta_locuri_munca to authenticated;
grant select on horeca.harta_locuri_munca to horeca_service;
grant delete, insert, select, update on horeca.harta_locuri_munca to service_role;
revoke select, insert, update, delete on horeca.importuri from public, anon, authenticated, service_role;
grant select on horeca.importuri to authenticated;
grant delete, insert, select, update on horeca.importuri to horeca_service;
grant delete, insert, select, update on horeca.importuri to service_role;
revoke select, insert, update, delete on horeca.incasari from public, anon, authenticated, service_role;
grant select on horeca.incasari to authenticated;
grant delete, insert, select, update on horeca.incasari to horeca_service;
grant delete, insert, select, update on horeca.incasari to service_role;
revoke select, insert, update, delete on horeca.ingrediente_critice from public, anon, authenticated, service_role;
grant insert, select, update on horeca.ingrediente_critice to authenticated;
grant select on horeca.ingrediente_critice to horeca_service;
grant delete, insert, select, update on horeca.ingrediente_critice to service_role;
revoke select, insert, update, delete on horeca.limite_temperatura from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.limite_temperatura to authenticated;
grant select on horeca.limite_temperatura to horeca_service;
grant delete, insert, select, update on horeca.limite_temperatura to service_role;
revoke select, insert, update, delete on horeca.linii_pl from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.linii_pl to authenticated;
grant select on horeca.linii_pl to horeca_service;
grant delete, insert, select, update on horeca.linii_pl to service_role;
revoke select, insert, update, delete on horeca.locatii from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.locatii to authenticated;
grant select on horeca.locatii to horeca_service;
grant delete, insert, select, update on horeca.locatii to service_role;
revoke select, insert, update, delete on horeca.location_investments from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.location_investments to authenticated;
grant select on horeca.location_investments to horeca_service;
grant delete, insert, select, update on horeca.location_investments to service_role;
revoke select, insert, update, delete on horeca.location_schedule from public, anon, authenticated, service_role;
grant select on horeca.location_schedule to authenticated;
grant select on horeca.location_schedule to horeca_service;
grant select on horeca.location_schedule to service_role;
revoke select, insert, update, delete on horeca.mapari from public, anon, authenticated, service_role;
grant select on horeca.mapari to authenticated;
grant delete, insert, select, update on horeca.mapari to horeca_service;
grant delete, insert, select, update on horeca.mapari to service_role;
revoke select, insert, update, delete on horeca.miscari_stoc from public, anon, authenticated, service_role;
grant select on horeca.miscari_stoc to authenticated;
grant delete, insert, select, update on horeca.miscari_stoc to horeca_service;
grant delete, insert, select, update on horeca.miscari_stoc to service_role;
revoke select, insert, update, delete on horeca.miscari_zi from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.miscari_zile from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.organization_members from public, anon, authenticated, service_role;
grant select on horeca.organization_members to authenticated;
grant delete, insert, select, update on horeca.organization_members to service_role;
revoke select, insert, update, delete on horeca.organizations from public, anon, authenticated, service_role;
grant select on horeca.organizations to authenticated;
grant select on horeca.organizations to horeca_service;
grant delete, insert, select, update on horeca.organizations to service_role;
revoke select, insert, update, delete on horeca.parametri from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.parametri to authenticated;
grant select on horeca.parametri to horeca_service;
grant delete, insert, select, update on horeca.parametri to service_role;
revoke select, insert, update, delete on horeca.pasi_critici from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.pasi_critici to authenticated;
grant select on horeca.pasi_critici to horeca_service;
grant delete, insert, select, update on horeca.pasi_critici to service_role;
revoke select, insert, update, delete on horeca.payload_supervizor from public, anon, authenticated, service_role;
grant select on horeca.payload_supervizor to authenticated;
grant delete, insert, select, update on horeca.payload_supervizor to horeca_service;
grant delete, insert, select, update on horeca.payload_supervizor to service_role;
revoke select, insert, update, delete on horeca.pl_linii from public, anon, authenticated, service_role;
grant select on horeca.pl_linii to authenticated;
grant delete, insert, select, update on horeca.pl_linii to horeca_service;
grant delete, insert, select, update on horeca.pl_linii to service_role;
revoke select, insert, update, delete on horeca.pl_rulari from public, anon, authenticated, service_role;
grant select on horeca.pl_rulari to authenticated;
grant delete, insert, select, update on horeca.pl_rulari to horeca_service;
grant delete, insert, select, update on horeca.pl_rulari to service_role;
revoke select, insert, update, delete on horeca.pnl_lines from public, anon, authenticated, service_role;
grant select on horeca.pnl_lines to authenticated;
grant insert, select on horeca.pnl_lines to horeca_service;
grant delete, insert, select, update on horeca.pnl_lines to service_role;
revoke select, insert, update, delete on horeca.pnl_snapshots from public, anon, authenticated, service_role;
grant select on horeca.pnl_snapshots to authenticated;
grant insert, select on horeca.pnl_snapshots to horeca_service;
grant delete, insert, select, update on horeca.pnl_snapshots to service_role;
revoke select, insert, update, delete on horeca.produse_sursa from public, anon, authenticated, service_role;
revoke select, insert, update, delete on horeca.project_leads from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.project_leads to authenticated;
grant delete, insert, select, update on horeca.project_leads to horeca_service;
grant delete, insert, select, update on horeca.project_leads to service_role;
revoke select, insert, update, delete on horeca.rapoarte_agenti from public, anon, authenticated, service_role;
grant select on horeca.rapoarte_agenti to authenticated;
grant delete, insert, select, update on horeca.rapoarte_agenti to horeca_service;
grant delete, insert, select, update on horeca.rapoarte_agenti to service_role;
revoke select, insert, update, delete on horeca.retete from public, anon, authenticated, service_role;
grant select on horeca.retete to authenticated;
grant delete, insert, select, update on horeca.retete to horeca_service;
grant delete, insert, select, update on horeca.retete to service_role;
revoke select, insert, update, delete on horeca.returnate_pe_agent from public, anon, authenticated, service_role;
grant select on horeca.returnate_pe_agent to authenticated;
grant select on horeca.returnate_pe_agent to horeca_service;
grant select on horeca.returnate_pe_agent to service_role;
revoke select, insert, update, delete on horeca.sectii_laborator from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.sectii_laborator to authenticated;
grant select on horeca.sectii_laborator to horeca_service;
grant delete, insert, select, update on horeca.sectii_laborator to service_role;
revoke select, insert, update, delete on horeca.semnale from public, anon, authenticated, service_role;
grant select on horeca.semnale to authenticated;
grant select on horeca.semnale to horeca_service;
grant delete, insert, select, update on horeca.semnale to service_role;
revoke select, insert, update, delete on horeca.stocuri from public, anon, authenticated, service_role;
grant select on horeca.stocuri to authenticated;
grant delete, insert, select, update on horeca.stocuri to horeca_service;
grant delete, insert, select, update on horeca.stocuri to service_role;
revoke select, insert, update, delete on horeca.surse_autoritare from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.surse_autoritare to authenticated;
grant select on horeca.surse_autoritare to horeca_service;
grant delete, insert, select, update on horeca.surse_autoritare to service_role;
revoke select, insert, update, delete on horeca.tarife_angajati from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.tarife_angajati to authenticated;
grant select on horeca.tarife_angajati to horeca_service;
grant delete, insert, select, update on horeca.tarife_angajati to service_role;
revoke select, insert, update, delete on horeca.totaluri_control from public, anon, authenticated, service_role;
grant select on horeca.totaluri_control to authenticated;
grant delete, insert, select, update on horeca.totaluri_control to horeca_service;
grant delete, insert, select, update on horeca.totaluri_control to service_role;
revoke select, insert, update, delete on horeca.tva_categorii from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.tva_categorii to authenticated;
grant select on horeca.tva_categorii to horeca_service;
grant delete, insert, select, update on horeca.tva_categorii to service_role;
revoke select, insert, update, delete on horeca.v_coduri from public, anon, authenticated, service_role;
grant select on horeca.v_coduri to authenticated;
grant select on horeca.v_coduri to horeca_service;
grant select on horeca.v_coduri to service_role;
revoke select, insert, update, delete on horeca.v_coduri_nemapate from public, anon, authenticated, service_role;
grant select on horeca.v_coduri_nemapate to authenticated;
grant select on horeca.v_coduri_nemapate to horeca_service;
grant select on horeca.v_coduri_nemapate to service_role;
revoke select, insert, update, delete on horeca.v_diferente_control from public, anon, authenticated, service_role;
grant select on horeca.v_diferente_control to authenticated;
grant select on horeca.v_diferente_control to horeca_service;
grant select on horeca.v_diferente_control to service_role;
revoke select, insert, update, delete on horeca.v_facturi_duble from public, anon, authenticated, service_role;
grant select on horeca.v_facturi_duble to authenticated;
grant select on horeca.v_facturi_duble to horeca_service;
grant select on horeca.v_facturi_duble to service_role;
revoke select, insert, update, delete on horeca.v_vanzari_la_zi from public, anon, authenticated, service_role;
grant select on horeca.v_vanzari_la_zi to authenticated;
grant select on horeca.v_vanzari_la_zi to horeca_service;
grant select on horeca.v_vanzari_la_zi to service_role;
revoke select, insert, update, delete on horeca.vanzari from public, anon, authenticated, service_role;
grant select on horeca.vanzari to authenticated;
grant delete, insert, select, update on horeca.vanzari to horeca_service;
grant delete, insert, select, update on horeca.vanzari to service_role;
revoke select, insert, update, delete on horeca.vanzari_auto_probleme from public, anon, authenticated, service_role;
grant select on horeca.vanzari_auto_probleme to authenticated;
grant select on horeca.vanzari_auto_probleme to horeca_service;
grant select on horeca.vanzari_auto_probleme to service_role;
revoke select, insert, update, delete on horeca.vanzari_auto_rulari from public, anon, authenticated, service_role;
grant select on horeca.vanzari_auto_rulari to authenticated;
grant select on horeca.vanzari_auto_rulari to horeca_service;
grant select on horeca.vanzari_auto_rulari to service_role;
revoke select, insert, update, delete on horeca.vanzari_auto_zile from public, anon, authenticated, service_role;
grant select on horeca.vanzari_auto_zile to authenticated;
grant select on horeca.vanzari_auto_zile to horeca_service;
grant select on horeca.vanzari_auto_zile to service_role;
revoke select, insert, update, delete on horeca.wa_arhive from public, anon, authenticated, service_role;
grant select on horeca.wa_arhive to authenticated;
grant delete, insert, select, update on horeca.wa_arhive to horeca_service;
grant delete, insert, select, update on horeca.wa_arhive to service_role;
revoke select, insert, update, delete on horeca.wa_arhive_blocuri from public, anon, authenticated, service_role;
grant select on horeca.wa_arhive_blocuri to authenticated;
grant delete, insert, select, update on horeca.wa_arhive_blocuri to horeca_service;
grant delete, insert, select, update on horeca.wa_arhive_blocuri to service_role;
revoke select, insert, update, delete on horeca.wa_comenzi from public, anon, authenticated, service_role;
grant select on horeca.wa_comenzi to authenticated;
grant delete, insert, select, update on horeca.wa_comenzi to horeca_service;
grant delete, insert, select, update on horeca.wa_comenzi to service_role;
revoke select, insert, update, delete on horeca.wa_conversatii from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.wa_conversatii to authenticated;
grant select on horeca.wa_conversatii to horeca_service;
grant delete, insert, select, update on horeca.wa_conversatii to service_role;
revoke select, insert, update, delete on horeca.wa_mesaje from public, anon, authenticated, service_role;
grant select on horeca.wa_mesaje to authenticated;
grant delete, insert, select, update on horeca.wa_mesaje to horeca_service;
grant delete, insert, select, update on horeca.wa_mesaje to service_role;
revoke select, insert, update, delete on horeca.zile_program from public, anon, authenticated, service_role;
grant delete, insert, select, update on horeca.zile_program to authenticated;
grant select on horeca.zile_program to horeca_service;
grant delete, insert, select, update on horeca.zile_program to service_role;
revoke select, insert, update, delete on public.cmag_comenzi from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_comenzi to service_role;
revoke select, insert, update, delete on public.cmag_fixa from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_fixa to service_role;
revoke select, insert, update, delete on public.cmag_istoric from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_istoric to service_role;
revoke select, insert, update, delete on public.cmag_linii from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_linii to service_role;
revoke select, insert, update, delete on public.cmag_minim from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_minim to service_role;
revoke select, insert, update, delete on public.cmag_oameni from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_oameni to service_role;
revoke select, insert, update, delete on public.cmag_setari from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_setari to service_role;
revoke select, insert, update, delete on public.cmag_zile from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.cmag_zile to service_role;
revoke select, insert, update, delete on public.cmd_poze from public, anon, authenticated, service_role;
grant select on public.cmd_poze to authenticated;
grant delete, insert, select, update on public.cmd_poze to service_role;
revoke select, insert, update, delete on public.mesaje from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.mesaje to service_role;
revoke select, insert, update, delete on public.mesaje_cuvinte from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.mesaje_cuvinte to service_role;
revoke select, insert, update, delete on public.mesaje_drumuri from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.mesaje_drumuri to service_role;
revoke select, insert, update, delete on public.mesaje_oameni from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.mesaje_oameni to service_role;
revoke select, insert, update, delete on public.prod_comenzi_umbra from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_comenzi_umbra to service_role;
revoke select, insert, update, delete on public.prod_compozitie from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_compozitie to service_role;
revoke select, insert, update, delete on public.prod_gata from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_gata to service_role;
revoke select, insert, update, delete on public.prod_ingrediente from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_ingrediente to service_role;
revoke select, insert, update, delete on public.prod_istoric from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_istoric to service_role;
revoke select, insert, update, delete on public.prod_neclare_vazute from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_neclare_vazute to service_role;
revoke select, insert, update, delete on public.prod_produse from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_produse to service_role;
revoke select, insert, update, delete on public.prod_sarje from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_sarje to service_role;
revoke select, insert, update, delete on public.prod_sarje_zile from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_sarje_zile to service_role;
revoke select, insert, update, delete on public.prod_semi from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_semi to service_role;
revoke select, insert, update, delete on public.prod_semi_ingrediente from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_semi_ingrediente to service_role;
revoke select, insert, update, delete on public.prod_setari from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_setari to service_role;
revoke select, insert, update, delete on public.prod_stoc from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_stoc to service_role;
revoke select, insert, update, delete on public.prod_surse from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_surse to service_role;
revoke select, insert, update, delete on public.prod_variante from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.prod_variante to service_role;
revoke select, insert, update, delete on public.rebut_bonuri from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rebut_bonuri to service_role;
revoke select, insert, update, delete on public.rebut_linii from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rebut_linii to service_role;
revoke select, insert, update, delete on public.rec_facturi from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_facturi to service_role;
revoke select, insert, update, delete on public.rec_furnizori from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_furnizori to service_role;
revoke select, insert, update, delete on public.rec_legaturi from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_legaturi to service_role;
revoke select, insert, update, delete on public.rec_linii from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_linii to service_role;
revoke select, insert, update, delete on public.rec_oameni from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_oameni to service_role;
revoke select, insert, update, delete on public.rec_poze from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_poze to service_role;
revoke select, insert, update, delete on public.rec_preturi from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_preturi to service_role;
revoke select, insert, update, delete on public.rec_produse from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_produse to service_role;
revoke select, insert, update, delete on public.rec_raspunsuri from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_raspunsuri to service_role;
revoke select, insert, update, delete on public.rec_setari from public, anon, authenticated, service_role;
grant delete, insert, select, update on public.rec_setari to service_role;
revoke select, insert, update, delete on public.reguli_teren_zile from public, anon, authenticated, service_role;
grant select on public.space_hours to horeca_service;
grant usage on all sequences in schema horeca to horeca_service, authenticated, service_role;
revoke usage on sequence horeca.vanzari_auto_rulari_id_seq, horeca.vanzari_auto_probleme_id_seq, horeca.pnl_lines_id_seq, horeca.semnale_id_seq, horeca.bonuri_corectie_id_seq, horeca.project_leads_id_seq, horeca.arh_proiecte_id_seq, horeca.arh_elemente_id_seq, horeca.arh_roluri_id_seq, horeca.arh_puncte_id_seq, horeca.arhiva_texte_id_seq, horeca.error_decision_log_id_seq from horeca_service, authenticated, service_role;

reset search_path;
reset check_function_bodies;
