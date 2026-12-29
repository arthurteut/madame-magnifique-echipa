-- Schema horeca: roluri, extensii și tabele
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0057_horeca_tabele există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'horeca_service') then create role horeca_service nologin; end if;
end $$;
grant horeca_service to postgres;
create schema if not exists extensions;
create extension if not exists postgis with schema extensions;
create extension if not exists btree_gist with schema extensions;
create extension if not exists vector with schema extensions;
create extension if not exists pgcrypto with schema extensions;
create schema horeca;
grant usage on schema horeca to horeca_service, authenticated, service_role;
grant usage on schema public to horeca_service;

create table horeca.achizitii (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  nir_nr text not null,
  nir_data date not null,
  factura_nr text not null,
  factura_data date,
  furnizor_cui text not null,
  furnizor_nume text not null,
  gestiune text default 'principal'::text not null,
  cod_sursa text not null,
  denumire_sursa text not null,
  cantitate numeric(14,4) not null,
  um text not null,
  pret_unitar_fara_tva numeric(14,4) not null,
  valoare_fara_tva numeric(14,2) not null,
  cota_tva numeric(5,2) not null,
  tip_linie text default 'intrare'::text not null,
  constraint achizitii_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint achizitii_tip_linie_check CHECK ((tip_linie = ANY (ARRAY['intrare'::text, 'retur'::text, 'discount'::text])))
);
alter table horeca.achizitii enable row level security;

create table horeca.agent_memory_rules (
  organization_id uuid not null,
  id bigint generated always as identity,
  agent text default 'toti'::text not null,
  sursa text,
  locatie_id text,
  regula text not null,
  exemplu_gresit text,
  exemplu_corect text,
  activ boolean default true not null,
  creat_de text not null,
  creat_la timestamp with time zone default now() not null,
  constraint agent_memory_rules_pkey PRIMARY KEY (organization_id, id),
  constraint agent_memory_rules_agent_check CHECK ((agent = ANY (ARRAY['toti'::text, 'data_normalizer'::text, 'cfo'::text, 'supply_chain'::text, 'inventory_fraud'::text, 'auditor'::text, 'whatsapp'::text, 'arhiva'::text]))),
  constraint agent_memory_rules_regula_check CHECK (((length(regula) >= 10) AND (length(regula) <= 600)))
);
alter table horeca.agent_memory_rules enable row level security;

create table horeca.alerte_checklist (
  organization_id uuid not null,
  id bigint generated always as identity,
  locatie_id text not null,
  zi date not null,
  cod text not null,
  cheie text not null,
  gravitate text not null,
  titlu text not null,
  date jsonb default '{}'::jsonb not null,
  detectata_la timestamp with time zone default now() not null,
  rezolvata_la timestamp with time zone,
  apel_payload_id uuid,
  apel_la timestamp with time zone,
  apel_incercari integer default 0 not null,
  email_la timestamp with time zone,
  constraint alerte_checklist_organization_id_zi_cheie_key UNIQUE (organization_id, zi, cheie),
  constraint alerte_checklist_pkey PRIMARY KEY (organization_id, id),
  constraint alerte_checklist_cod_check CHECK ((cod = ANY (ARRAY['PAS_CRITIC_INTARZIAT'::text, 'NECONFORMITATE_CRITICA'::text, 'LOCATIE_FARA_PONTAJ'::text, 'VALOARE_NECITIBILA'::text, 'PONTAJ_NECONFIRMAT'::text]))),
  constraint alerte_checklist_gravitate_check CHECK ((gravitate = ANY (ARRAY['rosu'::text, 'galben'::text])))
);
alter table horeca.alerte_checklist enable row level security;

create table horeca.alias_locatii (
  organization_id uuid not null,
  sursa text not null,
  nume_sursa text not null,
  locatie_id text not null,
  constraint alias_locatii_pkey PRIMARY KEY (organization_id, sursa, nume_sursa)
);
alter table horeca.alias_locatii enable row level security;

create table horeca.analize (
  organization_id uuid not null,
  id bigint generated always as identity,
  tip text not null,
  de_la date not null,
  pana_la date not null,
  versiune_motor text not null,
  status text not null,
  rezultat jsonb not null,
  calculat_la timestamp with time zone default now() not null,
  constraint analize_pkey PRIMARY KEY (organization_id, id),
  constraint analize_check CHECK ((pana_la >= de_la)),
  constraint analize_status_check CHECK ((status = ANY (ARRAY['final'::text, 'provizoriu'::text, 'incomplet'::text]))),
  constraint analize_tip_check CHECK ((tip = ANY (ARRAY['aprovizionare'::text, 'inventar'::text])))
);
alter table horeca.analize enable row level security;

create table horeca.angajati (
  organization_id uuid not null,
  id bigint generated always as identity,
  user_id uuid,
  cod_extern text,
  departament text default 'altele'::text not null,
  activ boolean default true not null,
  constraint angajati_organization_id_user_id_key UNIQUE (organization_id, user_id),
  constraint angajati_pkey PRIMARY KEY (organization_id, id)
);
alter table horeca.angajati enable row level security;

create table horeca.api_tokens (
  organization_id uuid not null,
  sha256 text not null,
  rol text not null,
  descriere text default ''::text not null,
  activ boolean default true not null,
  creat_la timestamp with time zone default now() not null,
  constraint api_tokens_pkey PRIMARY KEY (sha256),
  constraint api_tokens_rol_check CHECK ((rol = ANY (ARRAY['ingest'::text, 'aprobare'::text, 'formular_site'::text])))
);
alter table horeca.api_tokens enable row level security;

create table horeca.aprovizionare (
  organization_id uuid not null,
  articol_id text not null,
  locatie_id text not null,
  furnizor text default ''::text not null,
  zile_livrare integer[] default '{1,2,3,4,5}'::integer[] not null,
  termen_zile integer default 1 not null,
  ambalaj numeric(14,4) default 1 not null,
  ambalaj_nume text default ''::text not null,
  minim_ambalaje integer default 1 not null,
  stoc_minim numeric(14,4) default 0 not null,
  valabilitate_zile integer,
  activ boolean default true not null,
  constraint aprovizionare_pkey PRIMARY KEY (organization_id, articol_id, locatie_id),
  constraint aprovizionare_ambalaj_check CHECK ((ambalaj > (0)::numeric)),
  constraint aprovizionare_minim_ambalaje_check CHECK ((minim_ambalaje >= 1)),
  constraint aprovizionare_stoc_minim_check CHECK ((stoc_minim >= (0)::numeric)),
  constraint aprovizionare_termen_zile_check CHECK (((termen_zile >= 0) AND (termen_zile <= 60))),
  constraint aprovizionare_valabilitate_zile_check CHECK ((valabilitate_zile > 0)),
  constraint aprovizionare_zile_livrare_check CHECK (((zile_livrare <@ ARRAY[1, 2, 3, 4, 5, 6, 7]) AND (cardinality(zile_livrare) > 0)))
);
alter table horeca.aprovizionare enable row level security;

create table horeca.arh_elemente (
  id bigint generated always as identity,
  organization_id uuid not null,
  proiect_id bigint not null,
  nivel text not null,
  cod text not null,
  parinte_cod text,
  denumire text not null,
  strat text,
  relevanta text,
  blocaj_critic_de_clarificat boolean default false not null,
  natura text default 'ipoteza_interna'::text not null,
  sursa text,
  rol_cod text,
  termen_relativ text,
  pasi jsonb,
  criteriu_done text,
  pozitie integer default 0 not null,
  constraint arh_elemente_proiect_id_cod_key UNIQUE (proiect_id, cod),
  constraint arh_elemente_pkey PRIMARY KEY (id),
  constraint arh_elemente_natura_check CHECK ((natura = ANY (ARRAY['ipoteza_interna'::text, 'de_stabilit'::text, 'sursa_reala'::text]))),
  constraint arh_elemente_nivel_check CHECK ((nivel = ANY (ARRAY['domeniu'::text, 'proces'::text, 'subproces'::text, 'task'::text, 'procedura'::text]))),
  constraint arh_elemente_relevanta_check CHECK ((relevanta = ANY (ARRAY['obligatoriu'::text, 'recomandat'::text, 'optional'::text, 'nu_se_aplica'::text]))),
  constraint arh_elemente_termen_relativ_check CHECK (((termen_relativ IS NULL) OR (termen_relativ ~ '^T-[0-9]+$'::text))),
  constraint domeniu_proces_au_relevanta CHECK (((nivel <> ALL (ARRAY['domeniu'::text, 'proces'::text])) OR (relevanta IS NOT NULL))),
  constraint procedura_max_10_pasi CHECK (((nivel <> 'procedura'::text) OR ((jsonb_typeof(pasi) = 'array'::text) AND ((jsonb_array_length(pasi) >= 1) AND (jsonb_array_length(pasi) <= 10)) AND (criteriu_done IS NOT NULL)))),
  constraint sursa_reala_are_sursa CHECK (((natura <> 'sursa_reala'::text) OR (sursa IS NOT NULL)))
);
alter table horeca.arh_elemente enable row level security;

create table horeca.arh_proiecte (
  id bigint generated always as identity,
  organization_id uuid not null,
  lead_id bigint not null,
  titlu text not null,
  entry_point text default 'de_clasificat'::text not null,
  domeniu_cerut text,
  stare text default 'draft_neverificat'::text not null,
  pret_oferta text default 'de_stabilit'::text not null,
  data_lansare date,
  aprobat_de text,
  aprobat_la timestamp with time zone,
  creat_la timestamp with time zone default now() not null,
  constraint arh_proiecte_lead_id_key UNIQUE (lead_id),
  constraint arh_proiecte_pkey PRIMARY KEY (id),
  constraint arh_proiecte_entry_point_check CHECK ((entry_point = ANY (ARRAY['de_clasificat'::text, 'A_concept_complet'::text, 'B_interventie_punctuala'::text]))),
  constraint arh_proiecte_stare_check CHECK ((stare = ANY (ARRAY['draft_neverificat'::text, 'verificat'::text, 'aprobat'::text, 'trimis_extern'::text]))),
  constraint b_cere_domeniu CHECK (((entry_point <> 'B_interventie_punctuala'::text) OR (domeniu_cerut IS NOT NULL))),
  constraint rosu_cere_aprobare CHECK ((((stare = ANY (ARRAY['draft_neverificat'::text, 'verificat'::text])) AND (pret_oferta = 'de_stabilit'::text)) OR ((aprobat_de IS NOT NULL) AND (aprobat_la IS NOT NULL))))
);
alter table horeca.arh_proiecte enable row level security;

create table horeca.arh_puncte (
  id bigint generated always as identity,
  organization_id uuid not null,
  proiect_id bigint not null,
  coloana text not null,
  strat text not null,
  text text not null,
  blocaj_critic boolean default false not null,
  stare text default 'deschis'::text not null,
  pozitie integer default 0 not null,
  constraint arh_puncte_pkey PRIMARY KEY (id),
  constraint arh_puncte_coloana_check CHECK ((coloana = ANY (ARRAY['A_ipoteza_interna'::text, 'B_de_stabilit'::text]))),
  constraint arh_puncte_stare_check CHECK ((stare = ANY (ARRAY['deschis'::text, 'validat'::text, 'primit'::text, 'respins'::text])))
);
alter table horeca.arh_puncte enable row level security;

create table horeca.arh_roluri (
  id bigint generated always as identity,
  organization_id uuid not null,
  proiect_id bigint not null,
  cod text not null,
  denumire text not null,
  procese text[] default '{}'::text[] not null,
  nota text,
  natura text default 'ipoteza_interna'::text not null,
  constraint arh_roluri_proiect_id_cod_key UNIQUE (proiect_id, cod),
  constraint arh_roluri_pkey PRIMARY KEY (id),
  constraint arh_roluri_natura_check CHECK ((natura = ANY (ARRAY['ipoteza_interna'::text, 'de_stabilit'::text, 'sursa_reala'::text])))
);
alter table horeca.arh_roluri enable row level security;

create table horeca.arh_straturi (
  cod text not null,
  pozitie integer not null,
  denumire text not null,
  agent_responsabil text not null,
  produce text not null,
  constraint arh_straturi_pkey PRIMARY KEY (cod),
  constraint arh_straturi_cod_check CHECK ((cod ~ '^S[0-9]$'::text))
);
alter table horeca.arh_straturi enable row level security;

create table horeca.arhiva_roluri (
  rol text not null,
  tabel text not null,
  rand jsonb not null,
  arhivat_la timestamp with time zone default now() not null
);
alter table horeca.arhiva_roluri enable row level security;

create table horeca.arhiva_texte (
  id bigint generated always as identity,
  motiv text not null,
  tabel text not null,
  rand jsonb not null,
  arhivat_la timestamp with time zone default now() not null,
  constraint arhiva_texte_pkey PRIMARY KEY (id)
);
alter table horeca.arhiva_texte enable row level security;

create table horeca.articole (
  organization_id uuid not null,
  id text not null,
  denumire text not null,
  tip text not null,
  categorie text,
  um_baza text not null,
  critic_inventar boolean default false not null,
  activ boolean default true not null,
  produs_in text,
  constraint articole_pkey PRIMARY KEY (organization_id, id),
  constraint articole_tip_check CHECK ((tip = ANY (ARRAY['vandabil'::text, 'materie_prima'::text, 'semipreparat'::text, 'ambalaj'::text, 'consumabil'::text]))),
  constraint articole_um_baza_check CHECK ((um_baza = ANY (ARRAY['kg'::text, 'l'::text, 'buc'::text])))
);
alter table horeca.articole enable row level security;

create table horeca.balanta (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  luna date not null,
  cont text not null,
  denumire text default ''::text not null,
  suma numeric(16,2) not null,
  constraint balanta_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint balanta_luna_check CHECK ((luna = (date_trunc('month'::text, (luna)::timestamp with time zone))::date))
);
alter table horeca.balanta enable row level security;

create table horeca.bonuri_corectie (
  id bigint generated always as identity,
  organization_id uuid not null,
  locatie_id text not null,
  raport text not null,
  sablon text not null,
  nume_fisier text not null,
  import_id bigint,
  de_la date not null,
  pana_la date not null,
  randuri jsonb not null,
  inca integer default 0 not null,
  creat_la timestamp with time zone default now() not null,
  rezolvat_la timestamp with time zone,
  constraint bonuri_corectie_pkey PRIMARY KEY (id),
  constraint bonuri_corectie_randuri_check CHECK (((jsonb_typeof(randuri) = 'array'::text) AND ((jsonb_array_length(randuri) >= 1) AND (jsonb_array_length(randuri) <= 3))))
);
alter table horeca.bonuri_corectie enable row level security;

create table horeca.categorii_vanzare (
  organization_id uuid not null,
  cod text not null,
  denumire text not null,
  grup text not null,
  constraint categorii_vanzare_pkey PRIMARY KEY (organization_id, cod),
  constraint categorii_vanzare_grup_check CHECK ((grup = ANY (ARRAY['food'::text, 'beverage'::text, 'alte'::text])))
);
alter table horeca.categorii_vanzare enable row level security;

create table horeca.chei_alocare (
  organization_id uuid not null,
  linie text default '*'::text not null,
  locatie_id text not null,
  valabil_de_la date default '2000-01-01'::date not null,
  procent numeric(7,4) not null,
  constraint chei_alocare_pkey PRIMARY KEY (organization_id, linie, valabil_de_la, locatie_id),
  constraint chei_alocare_procent_check CHECK (((procent >= (0)::numeric) AND (procent <= (100)::numeric)))
);
alter table horeca.chei_alocare enable row level security;

create table horeca.cheltuieli (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  data_document date not null,
  perioada_de_la date,
  perioada_pana_la date,
  linie text not null,
  valoare_fara_tva numeric(14,2) not null,
  furnizor_nume text,
  document_nr text,
  cont_contabil text,
  constraint cheltuieli_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint cheltuieli_check CHECK ((((perioada_de_la IS NULL) = (perioada_pana_la IS NULL)) AND COALESCE((perioada_pana_la >= perioada_de_la), true)))
);
alter table horeca.cheltuieli enable row level security;

create table horeca.cheltuieli_planificate (
  organization_id uuid not null,
  id bigint generated always as identity,
  linie text not null,
  locatie_id text not null,
  valoare_lunara numeric(14,2) not null,
  valabil_de_la date not null,
  valabil_pana_la date,
  constraint cheltuieli_planificate_pkey PRIMARY KEY (organization_id, id),
  constraint cheltuieli_planificate_valoare_lunara_check CHECK ((valoare_lunara >= (0)::numeric))
);
alter table horeca.cheltuieli_planificate enable row level security;

create table horeca.coduri_sursa (
  organization_id uuid not null,
  locatie_id text not null,
  sursa text not null,
  cod_sursa text not null,
  um_sursa text default 'buc'::text not null,
  articol_id text not null,
  factor_um numeric(14,6) default 1 not null,
  aprobat_de text not null,
  constraint coduri_sursa_pkey PRIMARY KEY (organization_id, locatie_id, sursa, cod_sursa, um_sursa),
  constraint coduri_sursa_factor_um_check CHECK ((factor_um > (0)::numeric))
);
alter table horeca.coduri_sursa enable row level security;

create table horeca.comenzi_furnizori (
  organization_id uuid not null,
  id bigint generated always as identity,
  articol_id text not null,
  locatie_id text not null,
  cantitate numeric(14,4) not null,
  data_comanda date not null,
  data_livrare date not null,
  status text default 'deschisa'::text not null,
  marcat_de text not null,
  creat_la timestamp with time zone default now() not null,
  constraint comenzi_furnizori_pkey PRIMARY KEY (organization_id, id),
  constraint comenzi_furnizori_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint comenzi_furnizori_check CHECK ((data_livrare >= data_comanda)),
  constraint comenzi_furnizori_status_check CHECK ((status = ANY (ARRAY['deschisa'::text, 'livrata'::text, 'anulata'::text])))
);
alter table horeca.comenzi_furnizori enable row level security;

create table horeca.cost_personal (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  luna date not null,
  cod_locm text not null,
  oameni integer not null,
  brut numeric(14,2) not null,
  constraint cost_personal_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint cost_personal_brut_check CHECK ((brut >= (0)::numeric)),
  constraint cost_personal_luna_check CHECK ((luna = (date_trunc('month'::text, (luna)::timestamp with time zone))::date)),
  constraint cost_personal_oameni_check CHECK ((oameni > 0))
);
alter table horeca.cost_personal enable row level security;

create table horeca.cote_tva (
  organization_id uuid not null,
  cod text not null,
  procent numeric(5,2) not null,
  valabil_de_la date not null,
  valabil_pana_la date,
  descriere text default ''::text not null,
  constraint cote_tva_pkey PRIMARY KEY (organization_id, cod, valabil_de_la),
  constraint cote_tva_check CHECK (((valabil_pana_la IS NULL) OR (valabil_pana_la >= valabil_de_la))),
  constraint cote_tva_procent_check CHECK (((procent >= (0)::numeric) AND (procent <= (100)::numeric)))
);
alter table horeca.cote_tva enable row level security;

create table horeca.cunostinte (
  organization_id uuid not null,
  id bigint generated always as identity,
  tip text not null,
  cheie text not null,
  titlu text not null,
  descriere text not null,
  detalii jsonb default '{}'::jsonb not null,
  dovezi jsonb default '[]'::jsonb not null,
  aparitii integer default 1 not null,
  prima_data date,
  ultima_data date,
  media_path text,
  client_portal_id bigint,
  status text default 'de_validat'::text not null,
  validat_de text,
  embedding extensions.vector(384),
  actualizat_la timestamp with time zone default now() not null,
  constraint cunostinte_organization_id_tip_cheie_key UNIQUE (organization_id, tip, cheie),
  constraint cunostinte_pkey PRIMARY KEY (organization_id, id),
  constraint cunostinte_aparitii_check CHECK ((aparitii > 0)),
  constraint cunostinte_status_check CHECK ((status = ANY (ARRAY['de_validat'::text, 'validat'::text, 'respins'::text]))),
  constraint cunostinte_tip_check CHECK ((tip = ANY (ARRAY['client_b2b'::text, 'produs_vizual'::text, 'blocaj'::text, 'oportunitate'::text])))
);
alter table horeca.cunostinte enable row level security;

create table horeca.decizii_conducere (
  organization_id uuid not null,
  sursa text not null,
  cheie text not null,
  sursa_id text not null,
  titlu text default ''::text not null,
  decizie text not null,
  nota text default ''::text not null,
  decis_de uuid not null,
  decis_la timestamp with time zone default now() not null,
  constraint decizii_conducere_pkey PRIMARY KEY (organization_id, sursa, cheie),
  constraint decizii_conducere_decizie_check CHECK ((decizie = ANY (ARRAY['aproba'::text, 'ajusteaza'::text, 'respinge'::text]))),
  constraint decizii_conducere_nota_check CHECK ((length(nota) <= 600)),
  constraint decizii_conducere_sursa_check CHECK ((sursa = ANY (ARRAY['raport'::text, 'whatsapp'::text, 'pontaj'::text])))
);
alter table horeca.decizii_conducere enable row level security;

create table horeca.decizii_supervizor (
  organization_id uuid not null,
  id bigint generated always as identity,
  payload_id uuid,
  cod_actiune text not null,
  decizie text not null,
  nota text default ''::text not null,
  cheie text default ''::text not null,
  apel_id text not null,
  creat_la timestamp with time zone default now() not null,
  constraint decizii_supervizor_organization_id_apel_id_cod_actiune_key UNIQUE (organization_id, apel_id, cod_actiune),
  constraint decizii_supervizor_pkey PRIMARY KEY (organization_id, id),
  constraint decizii_supervizor_decizie_check CHECK ((decizie = ANY (ARRAY['de_acord'::text, 'nu'::text, 'amanat'::text, 'intrebare'::text]))),
  constraint decizii_supervizor_nota_check CHECK ((length(nota) <= 600))
);
alter table horeca.decizii_supervizor enable row level security;

create table horeca.documente_gestiune (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  data_ora timestamp without time zone not null,
  data_business date not null,
  tip text not null,
  tip_sursa text not null,
  partener text default ''::text not null,
  partener_locatie_id text,
  valoare_stoc numeric(14,2) default 0 not null,
  valoare_cu_tva numeric(14,2) default 0 not null,
  tva numeric(14,2) default 0 not null,
  numerar numeric(14,2) default 0 not null,
  card numeric(14,2) default 0 not null,
  platforme numeric(14,2) default 0 not null,
  constraint documente_gestiune_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint documente_gestiune_tip_check CHECK ((tip = ANY (ARRAY['vanzare'::text, 'receptie'::text, 'aviz'::text, 'bon_consum'::text, 'reglare_stoc'::text, 'inventar'::text, 'necunoscut'::text])))
);
alter table horeca.documente_gestiune enable row level security;

create table horeca.employee_shifts (
  organization_id uuid not null,
  id bigint generated always as identity,
  angajat_id bigint not null,
  locatie_id text not null,
  check_in_at timestamp with time zone default now() not null,
  check_out_at timestamp with time zone,
  metoda text not null,
  status text not null,
  motiv_status text default ''::text not null,
  in_distanta_m numeric(10,1),
  in_acuratete_m numeric(8,1),
  in_in_zona boolean,
  out_distanta_m numeric(10,1),
  out_acuratete_m numeric(8,1),
  out_in_zona boolean,
  decis_de uuid,
  decis_la timestamp with time zone,
  portal_clocking_id bigint,
  departament text,
  constraint employee_shifts_organization_id_portal_clocking_id_key UNIQUE (organization_id, portal_clocking_id),
  constraint employee_shifts_pkey PRIMARY KEY (organization_id, id),
  constraint employee_shifts_check CHECK (((check_out_at IS NULL) OR (check_out_at >= check_in_at))),
  constraint employee_shifts_metoda_check CHECK ((metoda = ANY (ARRAY['geo'::text, 'geo_qr'::text, 'qr'::text, 'manual'::text]))),
  constraint employee_shifts_status_check CHECK ((status = ANY (ARRAY['valid'::text, 'de_verificat'::text, 'respins'::text])))
);
alter table horeca.employee_shifts enable row level security;

create table horeca.error_decision_log (
  organization_id uuid not null,
  id bigint generated always as identity,
  cod text,
  tip_eroare text,
  descriere text not null,
  cauza text default 'de stabilit'::text not null,
  regula_rezultata text default 'de stabilit'::text not null,
  agent_sursa text not null,
  status text default 'deschis'::text not null,
  gasit_de text default 'verificator'::text not null,
  rezolvare text default ''::text not null,
  raport_id bigint,
  creat_la timestamp with time zone default now() not null,
  rezolvat_la timestamp with time zone,
  tip text default 'altele'::text not null,
  severitate text default 'high'::text not null,
  lucrare_id text,
  valoare_gasita text default ''::text not null,
  valoare_corecta text default ''::text not null,
  versiune integer default 1 not null,
  constraint error_decision_log_organization_id_cod_key UNIQUE (organization_id, cod),
  constraint error_decision_log_organization_id_raport_id_key UNIQUE (organization_id, raport_id),
  constraint error_decision_log_pkey PRIMARY KEY (organization_id, id),
  constraint error_decision_log_agent_responsabil_check CHECK ((agent_sursa ~ '^[a-z0-9_-]{2,60}$'::text)),
  constraint error_decision_log_cauza_check CHECK (((length(cauza) >= 3) AND (length(cauza) <= 1000))),
  constraint error_decision_log_cod_check CHECK ((cod ~ '^G[0-9]{3,}$'::text)),
  constraint error_decision_log_descriere_check CHECK (((length(descriere) >= 5) AND (length(descriere) <= 1000))),
  constraint error_decision_log_gasit_de_check CHECK ((gasit_de = ANY (ARRAY['verificator'::text, 'auditor'::text, 'utilizator'::text, 'dirijor'::text]))),
  constraint error_decision_log_regula_rezultata_check CHECK (((length(regula_rezultata) >= 3) AND (length(regula_rezultata) <= 600))),
  constraint error_decision_log_rezolvare_check CHECK ((length(rezolvare) <= 1000)),
  constraint error_decision_log_severitate_check CHECK ((severitate = ANY (ARRAY['critical'::text, 'high'::text, 'medium'::text, 'low'::text]))),
  constraint error_decision_log_status_check CHECK ((status = ANY (ARRAY['deschis'::text, 'reparat'::text, 'acceptat'::text, 'regula_activa'::text]))),
  constraint error_decision_log_tip_check CHECK ((tip = ANY (ARRAY['pret'::text, 'alergen'::text, 'gramaj'::text, 'calcul'::text, 'procedura'::text, 'altele'::text]))),
  constraint error_decision_log_tip_eroare_check CHECK (((length(tip_eroare) >= 2) AND (length(tip_eroare) <= 80))),
  constraint error_decision_log_valori_check CHECK (((length(valoare_gasita) <= 1000) AND (length(valoare_corecta) <= 1000) AND ((length(lucrare_id) >= 1) AND (length(lucrare_id) <= 200)))),
  constraint inchis_cu_dovada CHECK (((status = 'deschis'::text) OR ((rezolvat_la IS NOT NULL) AND (length(rezolvare) >= 3)))),
  constraint regula_activa_scrisa CHECK (((status <> 'regula_activa'::text) OR (regula_rezultata <> 'de stabilit'::text)))
);
alter table horeca.error_decision_log enable row level security;

create table horeca.gesto_deschideri (
  nr uuid default gen_random_uuid() not null,
  organization_id uuid not null,
  state_sha text not null,
  seif_id uuid,
  folosita boolean default false not null,
  facuta timestamp with time zone default clock_timestamp() not null,
  expira timestamp with time zone not null,
  constraint gesto_deschideri_state_sha_key UNIQUE (state_sha),
  constraint gesto_deschideri_pkey PRIMARY KEY (nr)
);
alter table horeca.gesto_deschideri enable row level security;

create table horeca.gesto_legatura (
  organization_id uuid not null,
  firma_gesto bigint not null,
  pornita boolean default true not null,
  mcp_url text not null,
  functie_url text not null,
  stare text default 'nelegat'::text not null,
  motiv text default ''::text not null,
  anunta_pe uuid,
  numai_citire boolean,
  jeton_id uuid,
  jeton_nr uuid,
  nou_id uuid,
  nou_nr uuid,
  nou_expira timestamp with time zone,
  nou_dupa timestamp with time zone,
  nou_esuat timestamp with time zone,
  cod_sha text,
  cod_expira timestamp with time zone,
  legat_la timestamp with time zone,
  ora_pornire time without time zone default '05:30:00'::time without time zone not null,
  zile_corectii integer default 3 not null,
  zile_istoric integer default 90 not null,
  transa integer default 8 not null,
  ocupat_pana timestamp with time zone,
  esecuri integer default 0 not null,
  incearca_dupa timestamp with time zone,
  refuzuri integer default 0 not null,
  constraint gesto_legatura_pkey PRIMARY KEY (organization_id),
  constraint gesto_legatura_stare_check CHECK ((stare = ANY (ARRAY['nelegat'::text, 'legat'::text, 'de_reconectat'::text]))),
  constraint gesto_legatura_transa_check CHECK (((transa >= 1) AND (transa <= 30))),
  constraint gesto_legatura_zile_corectii_check CHECK (((zile_corectii >= 0) AND (zile_corectii <= 30))),
  constraint gesto_legatura_zile_istoric_check CHECK (((zile_istoric >= 1) AND (zile_istoric <= 400)))
);
alter table horeca.gesto_legatura enable row level security;

create table horeca.grupe_tva (
  organization_id uuid not null,
  sursa text not null,
  grupa text not null,
  cod_cota text not null,
  constraint grupe_tva_pkey PRIMARY KEY (organization_id, sursa, grupa)
);
alter table horeca.grupe_tva enable row level security;

create table horeca.harta_conturi (
  organization_id uuid not null,
  prefix_cont text not null,
  linie text,
  locatie_id text,
  constraint harta_conturi_pkey PRIMARY KEY (organization_id, prefix_cont),
  constraint harta_conturi_prefix_cont_check CHECK ((prefix_cont ~ '^[67][0-9.]*$'::text))
);
alter table horeca.harta_conturi enable row level security;

create table horeca.harta_locuri_munca (
  organization_id uuid not null,
  cod_locm text not null,
  departament text not null,
  locatie_id text,
  metoda text default 'pontaj'::text not null,
  constraint harta_locuri_munca_pkey PRIMARY KEY (organization_id, cod_locm),
  constraint harta_locuri_munca_check CHECK (((metoda = 'pontaj'::text) OR (locatie_id IS NOT NULL))),
  constraint harta_locuri_munca_metoda_check CHECK ((metoda = ANY (ARRAY['pontaj'::text, 'direct'::text])))
);
alter table horeca.harta_locuri_munca enable row level security;

create table horeca.importuri (
  organization_id uuid not null,
  id bigint generated always as identity,
  primit_la timestamp with time zone default now() not null,
  acceptat_la timestamp with time zone,
  nume_fisier text not null,
  sha256 text not null,
  continut bytea,
  locatie_id text not null,
  sursa text not null,
  raport text not null,
  de_la date not null,
  pana_la date not null,
  total_control numeric(16,2),
  semnatura text,
  status text not null,
  raport_validare jsonb default '{}'::jsonb not null,
  constraint importuri_pkey PRIMARY KEY (organization_id, id),
  constraint importuri_check CHECK ((pana_la >= de_la)),
  constraint importuri_status_check CHECK ((status = ANY (ARRAY['acceptat'::text, 'acceptat_cu_avertizari'::text, 'carantina'::text, 'respins'::text, 'inlocuit'::text])))
);
alter table horeca.importuri enable row level security;

create table horeca.incasari (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  bon_id text,
  data_ora timestamp without time zone not null,
  data_business date not null,
  metoda text not null,
  valoare numeric(14,2) not null,
  constraint incasari_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint incasari_metoda_check CHECK ((metoda = ANY (ARRAY['numerar'::text, 'card'::text, 'tichete_masa'::text, 'transfer'::text, 'platforma_livrare'::text, 'protocol'::text, 'voucher'::text, 'alta'::text])))
);
alter table horeca.incasari enable row level security;

create table horeca.ingrediente_critice (
  organization_id uuid not null,
  locatie_id text not null,
  cod text not null,
  denumire text not null,
  um text not null,
  minim numeric,
  activ boolean default true not null,
  constraint ingrediente_critice_pkey PRIMARY KEY (organization_id, locatie_id, cod),
  constraint ingrediente_critice_minim_check CHECK ((minim >= (0)::numeric))
);
alter table horeca.ingrediente_critice enable row level security;

create table horeca.limite_temperatura (
  organization_id uuid not null,
  id bigint generated always as identity,
  locatie_id text,
  tipar text not null,
  min_c numeric(5,1),
  max_c numeric(5,1),
  confirmat_de text,
  confirmat_la timestamp with time zone,
  constraint limite_temperatura_pkey PRIMARY KEY (organization_id, id),
  constraint limite_temperatura_check CHECK (((COALESCE(min_c, max_c) IS NOT NULL) AND ((min_c IS NULL) OR (max_c IS NULL) OR (min_c < max_c)))),
  constraint limite_temperatura_check1 CHECK (((confirmat_de IS NULL) = (confirmat_la IS NULL))),
  constraint limite_temperatura_confirmat_de_check CHECK (((length(confirmat_de) >= 2) AND (length(confirmat_de) <= 80))),
  constraint limite_temperatura_tipar_check CHECK ((((length(tipar) >= 2) AND (length(tipar) <= 300)) AND ((''::text ~* tipar) IS NOT NULL)))
);
alter table horeca.limite_temperatura enable row level security;

create table horeca.linii_pl (
  organization_id uuid not null,
  cod text not null,
  denumire text not null,
  sectiune text not null,
  din_operare boolean default false not null,
  cheie_alocare text default 'procente'::text not null,
  pozitie integer default 0 not null,
  constraint linii_pl_pkey PRIMARY KEY (organization_id, cod),
  constraint linii_pl_cheie_alocare_check CHECK ((cheie_alocare = ANY (ARRAY['procente'::text, 'venituri'::text, 'munca'::text, 'niciuna'::text]))),
  constraint linii_pl_sectiune_check CHECK ((sectiune = ANY (ARRAY['cogs'::text, 'munca'::text, 'controlabile'::text, 'necontrolabile'::text, 'sub_linie'::text])))
);
alter table horeca.linii_pl enable row level security;

create table horeca.locatii (
  organization_id uuid not null,
  id text not null,
  nume text not null,
  tip text not null,
  portal_space_id text,
  ora_inchidere_zi time without time zone default '05:00:00'::time without time zone not null,
  zile_inchise integer[] default '{}'::integer[] not null,
  baza_venituri text default 'linii'::text not null,
  metoda_cogs text default 'miscari'::text not null,
  receptii_in_documente boolean default false not null,
  avize_externe_la text,
  geofence extensions.geography(Point,4326),
  raza_m integer default 80 not null,
  ebriza_client_id text,
  ebriza_location_id text,
  activa boolean default true not null,
  constraint locatii_pkey PRIMARY KEY (organization_id, id),
  constraint locatii_baza_venituri_check CHECK ((baza_venituri = ANY (ARRAY['linii'::text, 'documente'::text, 'niciuna'::text]))),
  constraint locatii_id_check CHECK ((id ~ '^[A-Z0-9-]{2,20}$'::text)),
  constraint locatii_metoda_cogs_check CHECK ((metoda_cogs = ANY (ARRAY['miscari'::text, 'retete'::text]))),
  constraint locatii_nume_check CHECK ((nume !~ '^[0-9 ]*$'::text)),
  constraint locatii_raza_m_check CHECK (((raza_m >= 20) AND (raza_m <= 1000))),
  constraint locatii_tip_check CHECK ((tip = ANY (ARRAY['magazin'::text, 'laborator'::text, 'b2b'::text, 'firma'::text]))),
  constraint locatii_zile_inchise_check CHECK ((zile_inchise <@ ARRAY[1, 2, 3, 4, 5, 6, 7]))
);
alter table horeca.locatii enable row level security;

create table horeca.location_investments (
  id uuid default gen_random_uuid() not null,
  organization_id uuid not null,
  location_id text not null,
  descriere_investitie text not null,
  suma_investita numeric(14,2) not null,
  data_start date not null,
  luni_amortizare_planificate integer,
  rata_lunara_amortizare numeric(14,2),
  document_justificativ text,
  include_in_breakeven boolean default false not null,
  status text default 'activa'::text not null,
  constraint location_investments_pkey PRIMARY KEY (id),
  constraint location_investments_descriere_investitie_check CHECK ((length(TRIM(BOTH FROM descriere_investitie)) > 0)),
  constraint location_investments_luni_amortizare_planificate_check CHECK ((luni_amortizare_planificate > 0)),
  constraint location_investments_rata_lunara_amortizare_check CHECK ((rata_lunara_amortizare > (0)::numeric)),
  constraint location_investments_status_check CHECK ((status = ANY (ARRAY['activa'::text, 'de_stabilit'::text, 'incheiata'::text]))),
  constraint location_investments_suma_investita_check CHECK ((suma_investita > (0)::numeric))
);
alter table horeca.location_investments enable row level security;

create table horeca.mapari (
  organization_id uuid not null,
  id bigint generated always as identity,
  locatie_id text not null,
  sursa text not null,
  raport text not null,
  semnatura text not null,
  definitie jsonb not null,
  simulare jsonb,
  status text default 'propus'::text not null,
  creat_la timestamp with time zone default now() not null,
  aprobat_de text,
  aprobat_la timestamp with time zone,
  constraint mapari_pkey PRIMARY KEY (organization_id, id),
  constraint mapari_check CHECK (((status <> 'aprobat'::text) OR (aprobat_de IS NOT NULL))),
  constraint mapari_status_check CHECK ((status = ANY (ARRAY['propus'::text, 'aprobat'::text, 'respins'::text, 'inlocuit'::text])))
);
alter table horeca.mapari enable row level security;

create table horeca.miscari_stoc (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  data date not null,
  gestiune text default 'principal'::text not null,
  locatie_pereche_id text,
  tip_miscare text not null,
  cod_sursa text not null,
  denumire_sursa text not null,
  cantitate numeric(14,4) not null,
  um text not null,
  cost_unitar_fara_tva numeric(14,4),
  document_nr text,
  motiv text,
  constraint miscari_stoc_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint miscari_stoc_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint miscari_stoc_tip_miscare_check CHECK ((tip_miscare = ANY (ARRAY['pierdere'::text, 'transfer_intrare'::text, 'transfer_iesire'::text, 'protocol'::text, 'masa_personal'::text, 'productie_intrare'::text, 'productie_consum'::text, 'bon_consum'::text, 'corectie'::text])))
);
alter table horeca.miscari_stoc enable row level security;

create table horeca.miscari_zi (
  organization_id uuid not null,
  locatie_id text not null,
  zi date not null,
  cod text not null,
  primit numeric not null,
  vandut numeric not null,
  iesit numeric not null,
  avize numeric not null,
  stoc numeric,
  plecari jsonb default '[]'::jsonb not null,
  ultima_iesire time without time zone,
  citit_la timestamp with time zone default now() not null,
  constraint miscari_zi_pkey PRIMARY KEY (organization_id, locatie_id, zi, cod)
);
alter table horeca.miscari_zi enable row level security;

create table horeca.miscari_zile (
  organization_id uuid not null,
  zi date not null,
  amprenta text not null,
  coduri text[] default '{}'::text[] not null,
  gata_la timestamp with time zone,
  incercari integer default 0 not null,
  incearca_dupa timestamp with time zone,
  motiv text default ''::text not null,
  constraint miscari_zile_pkey PRIMARY KEY (organization_id, zi)
);
alter table horeca.miscari_zile enable row level security;

create table horeca.organization_members (
  organization_id uuid not null,
  user_id uuid not null,
  rol text not null,
  locatii text[] default '{}'::text[] not null,
  activ boolean default true not null,
  constraint organization_members_pkey PRIMARY KEY (organization_id, user_id),
  constraint organization_members_rol_check CHECK ((rol = ANY (ARRAY['owner'::text, 'finance'::text, 'manager'::text, 'employee'::text])))
);
alter table horeca.organization_members enable row level security;

create table horeca.organizations (
  id uuid default gen_random_uuid() not null,
  slug text not null,
  nume text not null,
  cui text,
  platitor_tva boolean default true not null,
  fus_orar text default 'Europe/Bucharest'::text not null,
  activa boolean default true not null,
  creat_la timestamp with time zone default now() not null,
  adn_culinar jsonb default '{}'::jsonb not null,
  constraint organizations_slug_key UNIQUE (slug),
  constraint organizations_pkey PRIMARY KEY (id),
  constraint organizations_adn_culinar_obiect CHECK ((jsonb_typeof(adn_culinar) = 'object'::text)),
  constraint organizations_slug_check CHECK ((slug ~ '^[a-z0-9-]{3,40}$'::text))
);
alter table horeca.organizations enable row level security;

create table horeca.parametri (
  organization_id uuid not null,
  cod text not null,
  valoare numeric(14,4) not null,
  valabil_de_la date default '2000-01-01'::date not null,
  descriere text default ''::text not null,
  constraint parametri_pkey PRIMARY KEY (organization_id, cod, valabil_de_la)
);
alter table horeca.parametri enable row level security;

create table horeca.pasi_critici (
  organization_id uuid not null,
  id bigint generated always as identity,
  locatie_id text,
  fel text not null,
  tipar_pas text not null,
  denumire text not null,
  denumire_en text not null,
  activ boolean default true not null,
  confirmat boolean default false not null,
  constraint pasi_critici_pkey PRIMARY KEY (organization_id, id),
  constraint pasi_critici_denumire_check CHECK (((length(denumire) >= 3) AND (length(denumire) <= 80))),
  constraint pasi_critici_denumire_en_check CHECK (((length(denumire_en) >= 3) AND (length(denumire_en) <= 80))),
  constraint pasi_critici_fel_check CHECK ((fel = ANY (ARRAY['deschidere'::text, 'haccp'::text]))),
  constraint pasi_critici_tipar_pas_check CHECK ((((length(tipar_pas) >= 3) AND (length(tipar_pas) <= 300)) AND ((''::text ~* tipar_pas) IS NOT NULL)))
);
alter table horeca.pasi_critici enable row level security;

create table horeca.payload_supervizor (
  organization_id uuid not null,
  id uuid default gen_random_uuid() not null,
  creat_la timestamp with time zone default now() not null,
  valabil_pana_la timestamp with time zone not null,
  continut jsonb not null,
  apelat_la timestamp with time zone,
  constraint payload_supervizor_pkey PRIMARY KEY (organization_id, id)
);
alter table horeca.payload_supervizor enable row level security;

create table horeca.pl_linii (
  organization_id uuid not null,
  rulare_id bigint not null,
  vedere text not null,
  locatie_id text not null,
  cod text not null,
  valoare numeric(18,4) not null,
  constraint pl_linii_pkey PRIMARY KEY (organization_id, rulare_id, vedere, locatie_id, cod),
  constraint pl_linii_vedere_check CHECK ((vedere = ANY (ARRAY['direct'::text, 'incarcat'::text])))
);
alter table horeca.pl_linii enable row level security;

create table horeca.pl_rulari (
  organization_id uuid not null,
  id bigint generated always as identity,
  de_la date not null,
  pana_la date not null,
  comparat_de_la date,
  comparat_pana_la date,
  versiune_motor text not null,
  status text not null,
  probleme jsonb default '[]'::jsonb not null,
  rezultat jsonb not null,
  calculat_la timestamp with time zone default now() not null,
  constraint pl_rulari_pkey PRIMARY KEY (organization_id, id),
  constraint pl_rulari_check CHECK ((pana_la >= de_la)),
  constraint pl_rulari_status_check CHECK ((status = ANY (ARRAY['final'::text, 'provizoriu'::text, 'incomplet'::text])))
);
alter table horeca.pl_rulari enable row level security;

create table horeca.pnl_lines (
  id bigint generated always as identity,
  snapshot_id uuid not null,
  organization_id uuid not null,
  categorie text not null,
  subcategorie text not null,
  suma_neta numeric(16,2),
  procent_din_vanzari_nete numeric(12,4),
  is_intercompany_transfer boolean default false not null,
  sursa text not null,
  status_sursa text not null,
  comentariu text default ''::text not null,
  constraint pnl_lines_pkey PRIMARY KEY (id),
  constraint pnl_lines_categorie_check CHECK ((categorie = ANY (ARRAY['Venituri'::text, 'Venituri interne'::text, 'COGS'::text, 'Labor Cost'::text, 'OPEX'::text, 'Cheltuieli centrale'::text, 'Sub EBITDA'::text]))),
  constraint pnl_lines_check CHECK (((status_sursa <> 'ok'::text) OR (suma_neta IS NOT NULL))),
  constraint pnl_lines_check1 CHECK (((categorie <> 'Venituri interne'::text) OR is_intercompany_transfer)),
  constraint pnl_lines_status_sursa_check CHECK ((status_sursa = ANY (ARRAY['ok'::text, 'de_stabilit'::text, 'lipsa_sursa'::text, 'discrepanta_analitica'::text])))
);
alter table horeca.pnl_lines enable row level security;

create table horeca.pnl_snapshots (
  id uuid default gen_random_uuid() not null,
  organization_id uuid not null,
  perioada_start date not null,
  perioada_end date not null,
  nivel text not null,
  location_id text,
  production_unit text,
  status text default 'draft_neverificat'::text not null,
  calculat_la timestamp with time zone default now() not null,
  sursa_export text not null,
  hash_date_intrare text not null,
  reconciliat boolean default false not null,
  note_reconciliere text default ''::text not null,
  indicatori jsonb default '{}'::jsonb not null,
  breakeven_minim_zilnic numeric(14,2),
  breakeven_complet_zilnic numeric(14,2),
  breakeven_lunar numeric(14,2),
  bonuri_necesare_zi integer,
  status_bon_mediu text,
  progres_breakeven_pct numeric(8,1),
  necesar_zilnic_ajustat numeric(14,2),
  roi_operational_simplu_pct numeric(8,1),
  luni_ramase_amortizare numeric(8,1),
  status_breakeven text,
  constraint pnl_snapshots_organization_id_id_key UNIQUE (organization_id, id),
  constraint pnl_snapshots_pkey PRIMARY KEY (id),
  constraint pnl_snapshots_check CHECK ((perioada_end >= perioada_start)),
  constraint pnl_snapshots_check1 CHECK ((((nivel = ANY (ARRAY['magazin'::text, 'b2b_evenimente'::text])) = (location_id IS NOT NULL)) AND ((nivel = 'productie'::text) = (production_unit IS NOT NULL)))),
  constraint pnl_snapshots_check2 CHECK (((status = 'draft_neverificat'::text) OR reconciliat)),
  constraint pnl_snapshots_hash_date_intrare_check CHECK ((hash_date_intrare ~ '^[0-9a-f]{64}$'::text)),
  constraint pnl_snapshots_nivel_check CHECK ((nivel = ANY (ARRAY['magazin'::text, 'b2b_evenimente'::text, 'productie'::text, 'consolidat'::text]))),
  constraint pnl_snapshots_praguri_check CHECK (((breakeven_minim_zilnic IS NULL) OR (breakeven_complet_zilnic IS NULL) OR (breakeven_minim_zilnic <= breakeven_complet_zilnic))),
  constraint pnl_snapshots_status_bon_mediu_check CHECK ((status_bon_mediu = ANY (ARRAY['ok'::text, 'provizoriu'::text, 'de_stabilit'::text]))),
  constraint pnl_snapshots_status_breakeven_check CHECK ((status_breakeven = ANY (ARRAY['ok'::text, 'provizoriu_utilitati_estimate'::text, 'de_stabilit'::text, 'eroare_marja_negativa'::text, 'eroare_consistenta_costuri'::text]))),
  constraint pnl_snapshots_status_check CHECK ((status = ANY (ARRAY['draft_neverificat'::text, 'verificat'::text])))
);
alter table horeca.pnl_snapshots enable row level security;

create table horeca.produse_sursa (
  organization_id uuid not null,
  sursa text default 'gesto'::text not null,
  cod text not null,
  produs_id bigint not null,
  kg_pe_bucata numeric,
  gata_in text[] default '{}'::text[] not null,
  constraint produse_sursa_organization_id_sursa_produs_id_key UNIQUE (organization_id, sursa, produs_id),
  constraint produse_sursa_pkey PRIMARY KEY (organization_id, sursa, cod),
  constraint produse_sursa_kg_pe_bucata_check CHECK ((kg_pe_bucata > (0)::numeric))
);
alter table horeca.produse_sursa enable row level security;

create table horeca.project_leads (
  id bigint generated always as identity,
  organization_id uuid not null,
  sursa text not null,
  cerere text not null,
  nume_contact text,
  email text,
  telefon text,
  oras text,
  date_brute jsonb default '{}'::jsonb not null,
  este_test boolean default false not null,
  stare text default 'nou'::text not null,
  creat_la timestamp with time zone default now() not null,
  constraint project_leads_pkey PRIMARY KEY (id),
  constraint project_leads_cerere_check CHECK ((length(btrim(cerere)) > 0)),
  constraint project_leads_stare_check CHECK ((stare = ANY (ARRAY['nou'::text, 'in_lucru'::text, 'ofertat'::text, 'castigat'::text, 'respins'::text]))),
  constraint project_leads_sursa_check CHECK ((sursa = ANY (ARRAY['formular_site'::text, 'manual'::text])))
);
alter table horeca.project_leads enable row level security;

create table horeca.rapoarte_agenti (
  organization_id uuid not null,
  id bigint generated always as identity,
  agent text not null,
  rulare_id bigint,
  continut jsonb not null,
  status text default 'de_auditat'::text not null,
  auditat_la timestamp with time zone,
  motiv_audit text,
  creat_la timestamp with time zone default now() not null,
  analiza_id bigint,
  audit jsonb,
  revizuieste_id bigint,
  constraint rapoarte_agenti_pkey PRIMARY KEY (organization_id, id),
  constraint aprobat_doar_cu_audit CHECK (((status = 'de_auditat'::text) OR ((audit IS NOT NULL) AND (auditat_la IS NOT NULL)))),
  constraint rapoarte_agenti_status_check CHECK ((status = ANY (ARRAY['de_auditat'::text, 'aprobat'::text, 'respins'::text])))
);
alter table horeca.rapoarte_agenti enable row level security;

create table horeca.retete (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  produs_cod text not null,
  produs_denumire text not null,
  ingredient_cod text not null,
  ingredient_denumire text not null,
  cantitate_neta numeric(14,5) not null,
  um text not null,
  randament_procent numeric(6,2) default 100 not null,
  portii numeric(10,2) default 1 not null,
  valabil_de_la date not null,
  constraint retete_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint retete_cantitate_neta_check CHECK ((cantitate_neta > (0)::numeric)),
  constraint retete_portii_check CHECK ((portii > (0)::numeric)),
  constraint retete_randament_procent_check CHECK (((randament_procent > (0)::numeric) AND (randament_procent <= (100)::numeric)))
);
alter table horeca.retete enable row level security;

create table horeca.sectii_laborator (
  organization_id uuid not null,
  sectie text not null,
  locatie_id text not null,
  constraint sectii_laborator_pkey PRIMARY KEY (organization_id, sectie)
);
alter table horeca.sectii_laborator enable row level security;

create table horeca.semnale (
  id bigint generated always as identity,
  organization_id uuid not null,
  nivel text not null,
  unitate text not null,
  motiv text not null,
  cheie text not null,
  mesaj text not null,
  creat_la timestamp with time zone default now() not null,
  trimis_la timestamp with time zone,
  trimis_cum text,
  pe_loc_zile date[] default '{}'::date[] not null,
  constraint semnale_organization_id_unitate_motiv_cheie_key UNIQUE (organization_id, unitate, motiv, cheie),
  constraint semnale_pkey PRIMARY KEY (id),
  constraint semnale_mesaj_check CHECK (((length(mesaj) >= 1) AND (length(mesaj) <= 400))),
  constraint semnale_nivel_check CHECK ((nivel = ANY (ARRAY['warning'::text, 'critical'::text]))),
  constraint semnale_trimis_cum_check CHECK ((trimis_cum = ANY (ARRAY['rezumat'::text, 'pe_loc'::text])))
);
alter table horeca.semnale enable row level security;

create table horeca.stocuri (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  data date not null,
  gestiune text default 'principal'::text not null,
  tip_stoc text not null,
  cod_sursa text not null,
  denumire_sursa text not null,
  cantitate numeric(14,4) not null,
  um text not null,
  cost_unitar_fara_tva numeric(14,4),
  constraint stocuri_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint stocuri_tip_stoc_check CHECK ((tip_stoc = ANY (ARRAY['scriptic'::text, 'faptic'::text])))
);
alter table horeca.stocuri enable row level security;

create table horeca.surse_autoritare (
  organization_id uuid not null,
  locatie_id text not null,
  raport text not null,
  sursa text not null,
  frecventa text default 'zilnic'::text not null,
  constraint surse_autoritare_pkey PRIMARY KEY (organization_id, locatie_id, raport),
  constraint surse_autoritare_frecventa_check CHECK ((frecventa = ANY (ARRAY['zilnic'::text, 'saptamanal'::text, 'lunar'::text]))),
  constraint surse_autoritare_sursa_check CHECK ((sursa = ANY (ARRAY['vectron'::text, 'gesto'::text, 'gestobi'::text, 'softpro'::text, 'ebriza'::text, 'posnet'::text])))
);
alter table horeca.surse_autoritare enable row level security;

create table horeca.tarife_angajati (
  organization_id uuid not null,
  angajat_id bigint not null,
  valabil_de_la date not null,
  cost_orar_brut numeric(10,4) not null,
  beneficii_pe_ora numeric(10,4) default 0 not null,
  constraint tarife_angajati_pkey PRIMARY KEY (organization_id, angajat_id, valabil_de_la),
  constraint tarife_angajati_beneficii_pe_ora_check CHECK ((beneficii_pe_ora >= (0)::numeric)),
  constraint tarife_angajati_cost_orar_brut_check CHECK ((cost_orar_brut > (0)::numeric))
);
alter table horeca.tarife_angajati enable row level security;

create table horeca.totaluri_control (
  organization_id uuid not null,
  import_id bigint not null,
  linie_nr integer not null,
  locatie_id text not null,
  sursa text not null,
  data date not null,
  indicator text not null,
  valoare numeric(16,2) not null,
  constraint totaluri_control_pkey PRIMARY KEY (organization_id, import_id, linie_nr),
  constraint totaluri_control_indicator_check CHECK ((indicator = ANY (ARRAY['vanzari_cu_tva'::text, 'vanzari_fara_tva'::text, 'nr_bonuri'::text])))
);
alter table horeca.totaluri_control enable row level security;

create table horeca.tva_categorii (
  organization_id uuid not null,
  categorie text not null,
  mod_consum text not null,
  cod_cota text not null,
  valabil_de_la date not null,
  confirmat_contabil boolean default false not null,
  nota text default ''::text not null,
  constraint tva_categorii_pkey PRIMARY KEY (organization_id, categorie, mod_consum, valabil_de_la),
  constraint tva_categorii_mod_consum_check CHECK ((mod_consum = ANY (ARRAY['pe_loc'::text, 'la_pachet'::text])))
);
alter table horeca.tva_categorii enable row level security;

create table horeca.vanzari (
  organization_id uuid not null,
  import_id bigint not null,
  locatie_id text not null,
  sursa text not null,
  bon_id text not null,
  linie_nr integer not null,
  data_ora timestamp without time zone not null,
  data_business date not null,
  cod_sursa text not null,
  denumire_sursa text not null,
  categorie_sursa text,
  cantitate numeric(14,4) not null,
  valoare_lista_cu_tva numeric(14,2),
  discount_cu_tva numeric(14,2) default 0 not null,
  valoare_cu_tva numeric(14,2) not null,
  cota_tva numeric(5,2) not null,
  valoare_fara_tva numeric(14,2) not null,
  tva numeric(14,2) not null,
  cost_fara_tva numeric(14,4),
  tip_linie text not null,
  canal text,
  casier_cod text,
  constraint vanzari_pkey PRIMARY KEY (organization_id, import_id, bon_id, data_business, linie_nr),
  constraint vanzari_check CHECK (((valoare_fara_tva + tva) = valoare_cu_tva)),
  constraint vanzari_tip_linie_check CHECK ((tip_linie = ANY (ARRAY['vanzare'::text, 'retur'::text, 'anulare'::text, 'protocol'::text, 'bacsis'::text, 'garantie_sgr'::text])))
);
alter table horeca.vanzari enable row level security;

create table horeca.vanzari_auto_probleme (
  organization_id uuid not null,
  id bigint generated always as identity,
  cheie text not null,
  titlu text not null,
  text text not null,
  deschisa_la timestamp with time zone default now() not null,
  anuntata_la timestamp with time zone,
  notificare_id bigint,
  inchisa_la timestamp with time zone,
  zi date,
  zi_anuntata date,
  constraint vanzari_auto_probleme_pkey PRIMARY KEY (organization_id, id)
);
alter table horeca.vanzari_auto_probleme enable row level security;

create table horeca.vanzari_auto_rulari (
  organization_id uuid not null,
  id bigint generated always as identity,
  inceput timestamp with time zone default now() not null,
  sfarsit timestamp with time zone,
  zile_puse integer default 0 not null,
  zile_neschimbate integer default 0 not null,
  zile_fara_vanzare integer default 0 not null,
  zile_oprite integer default 0 not null,
  zile_cu_eroare integer default 0 not null,
  eroare text,
  note jsonb default '[]'::jsonb not null,
  constraint vanzari_auto_rulari_pkey PRIMARY KEY (organization_id, id)
);
alter table horeca.vanzari_auto_rulari enable row level security;

create table horeca.vanzari_auto_zile (
  organization_id uuid not null,
  locatie_id text not null,
  zi date not null,
  stare text not null,
  import_id bigint,
  motiv text default ''::text not null,
  cauza text default ''::text not null,
  citiri integer default 0 not null,
  dif text,
  dif_la date,
  incercari integer default 0 not null,
  incearca_dupa timestamp with time zone,
  verificat_la timestamp with time zone default now() not null,
  constraint vanzari_auto_zile_pkey PRIMARY KEY (organization_id, locatie_id, zi),
  constraint vanzari_auto_zile_stare_check CHECK ((stare = ANY (ARRAY['incarcata'::text, 'fara_vanzare'::text, 'carantina'::text, 'de_lamurit'::text, 'eroare'::text])))
);
alter table horeca.vanzari_auto_zile enable row level security;

create table horeca.wa_arhive (
  organization_id uuid not null,
  id bigint generated always as identity,
  fisier text not null,
  sha256 text not null,
  grup text not null,
  tip_grup text not null,
  de_la timestamp without time zone,
  pana_la timestamp without time zone,
  mesaje integer default 0 not null,
  imagini integer default 0 not null,
  neprocesate jsonb default '{}'::jsonb not null,
  status text default 'in_lucru'::text not null,
  creat_la timestamp with time zone default now() not null,
  constraint wa_arhive_organization_id_sha256_key UNIQUE (organization_id, sha256),
  constraint wa_arhive_pkey PRIMARY KEY (organization_id, id),
  constraint wa_arhive_status_check CHECK ((status = ANY (ARRAY['in_lucru'::text, 'gata'::text]))),
  constraint wa_arhive_tip_grup_check CHECK ((tip_grup = ANY (ARRAY['b2b'::text, 'magazin'::text, 'intern'::text])))
);
alter table horeca.wa_arhive enable row level security;

create table horeca.wa_arhive_blocuri (
  organization_id uuid not null,
  arhiva_id bigint not null,
  nr integer not null,
  sha256 text not null,
  rezultat jsonb not null,
  creat_la timestamp with time zone default now() not null,
  constraint wa_arhive_blocuri_pkey PRIMARY KEY (organization_id, arhiva_id, nr)
);
alter table horeca.wa_arhive_blocuri enable row level security;

create table horeca.wa_comenzi (
  organization_id uuid not null,
  id bigint generated always as identity,
  chat_id text not null,
  mesaje bigint[] not null,
  actiune text not null,
  propunere jsonb not null,
  text_original text default ''::text not null,
  de_verificat jsonb default '[]'::jsonb not null,
  poze text[] default '{}'::text[] not null,
  status text default 'de_confirmat'::text not null,
  portal_id bigint,
  decis_de uuid,
  decis_la timestamp with time zone,
  creat_la timestamp with time zone default now() not null,
  constraint wa_comenzi_pkey PRIMARY KEY (organization_id, id),
  constraint wa_comenzi_actiune_check CHECK ((actiune = ANY (ARRAY['comanda_noua'::text, 'modificare'::text, 'anulare'::text, 'eveniment'::text]))),
  constraint wa_comenzi_check CHECK (((status <> 'trimisa'::text) OR (portal_id IS NOT NULL))),
  constraint wa_comenzi_status_check CHECK ((status = ANY (ARRAY['de_confirmat'::text, 'trimisa'::text, 'respinsa'::text])))
);
alter table horeca.wa_comenzi enable row level security;

create table horeca.wa_conversatii (
  organization_id uuid not null,
  chat_id text not null,
  nume text not null,
  tip text not null,
  locatie_id text,
  client_portal_id bigint,
  responsabil_user_id uuid,
  activ boolean default true not null,
  constraint wa_conversatii_pkey PRIMARY KEY (organization_id, chat_id),
  constraint wa_conversatii_check CHECK (((tip = 'b2b'::text) OR (locatie_id IS NOT NULL))),
  constraint wa_conversatii_tip_check CHECK ((tip = ANY (ARRAY['b2b'::text, 'magazin'::text, 'intern'::text])))
);
alter table horeca.wa_conversatii enable row level security;

create table horeca.wa_mesaje (
  organization_id uuid not null,
  id bigint generated always as identity,
  wa_id text not null,
  chat_id text not null,
  expeditor text default ''::text not null,
  trimis_la timestamp with time zone not null,
  primit_la timestamp with time zone default now() not null,
  tip text not null,
  text text default ''::text not null,
  media_path text,
  raspuns_la text,
  status text default 'nou'::text not null,
  incercari integer default 0 not null,
  constraint wa_mesaje_organization_id_wa_id_key UNIQUE (organization_id, wa_id),
  constraint wa_mesaje_pkey PRIMARY KEY (organization_id, id),
  constraint wa_mesaje_status_check CHECK ((status = ANY (ARRAY['nou'::text, 'procesat'::text, 'eroare'::text]))),
  constraint wa_mesaje_tip_check CHECK ((tip = ANY (ARRAY['text'::text, 'imagine'::text, 'audio'::text, 'document'::text, 'altul'::text])))
);
alter table horeca.wa_mesaje enable row level security;

create table horeca.zile_program (
  organization_id uuid not null,
  zi date not null,
  locatie_id text,
  stare text not null,
  motiv text default ''::text not null,
  deschide time without time zone,
  inchide time without time zone,
  constraint zile_program_organization_id_zi_locatie_id_key UNIQUE NULLS NOT DISTINCT (organization_id, zi, locatie_id),
  constraint zile_program_motiv_check CHECK ((length(motiv) <= 200)),
  constraint zile_program_stare_check CHECK ((stare = ANY (ARRAY['inchis'::text, 'propus'::text, 'deschis'::text])))
);
alter table horeca.zile_program enable row level security;

reset search_path;
reset check_function_bodies;
