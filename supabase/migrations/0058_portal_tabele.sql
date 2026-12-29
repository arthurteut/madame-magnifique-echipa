-- Portal: tabelele și coloanele apărute după 0056
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0058_portal_tabele există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

create table public.cmag_comenzi (
  zi date not null,
  space_id text not null,
  oprita_de uuid,
  oprita_la timestamp with time zone,
  oprita_motiv text default ''::text not null,
  comanda_id bigint,
  primit_de uuid,
  primit_la timestamp with time zone,
  primit_anuntat boolean default false not null,
  ramas_de uuid,
  ramas_la timestamp with time zone,
  constraint cmag_comenzi_pkey PRIMARY KEY (zi, space_id)
);
alter table public.cmag_comenzi enable row level security;

create table public.cmag_fixa (
  id bigint generated always as identity,
  space_id text not null,
  valabil_de_la date not null,
  produs_id bigint,
  produs_nume text not null,
  sectie text not null,
  unitate text default 'buc'::text not null,
  cantitati numeric[] not null,
  position integer default 0 not null,
  constraint cmag_fixa_space_id_valabil_de_la_produs_nume_key UNIQUE (space_id, valabil_de_la, produs_nume),
  constraint cmag_fixa_pkey PRIMARY KEY (id),
  constraint cmag_fixa_cantitati_check CHECK (((cardinality(cantitati) = 7) AND (array_position(cantitati, NULL::numeric) IS NULL) AND ((0)::numeric <= ALL (cantitati)))),
  constraint cmag_fixa_produs_nume_check CHECK ((length(btrim(produs_nume)) > 0))
);
alter table public.cmag_fixa enable row level security;

create table public.cmag_istoric (
  id bigint generated always as identity,
  la timestamp with time zone default now() not null,
  user_id uuid,
  ce text not null,
  motiv text default ''::text not null,
  constraint cmag_istoric_pkey PRIMARY KEY (id)
);
alter table public.cmag_istoric enable row level security;

create table public.cmag_linii (
  id bigint generated always as identity,
  zi date not null,
  space_id text not null,
  produs_id bigint,
  produs_nume text not null,
  sectie text not null,
  unitate text default 'buc'::text not null,
  position integer default 0 not null,
  fix numeric not null,
  propus numeric not null,
  motiv text default ''::text not null,
  pastrat text default ''::text not null,
  date_folosite jsonb default '{}'::jsonb not null,
  aprobat numeric,
  schimbat numeric,
  schimbat_de uuid,
  schimbat_la timestamp with time zone,
  schimbat_motiv text default ''::text not null,
  trimis numeric,
  primit numeric,
  ramas numeric,
  vandut numeric,
  vandut_inainte numeric,
  transferat numeric,
  ultima_vanzare time without time zone,
  din_ieri numeric,
  constraint cmag_linii_zi_space_id_produs_nume_key UNIQUE (zi, space_id, produs_nume),
  constraint cmag_linii_pkey PRIMARY KEY (id),
  constraint cmag_linii_din_ieri_check CHECK ((din_ieri >= (0)::numeric)),
  constraint cmag_linii_fix_check CHECK ((fix >= (0)::numeric)),
  constraint cmag_linii_primit_check CHECK ((primit >= (0)::numeric)),
  constraint cmag_linii_propus_check CHECK ((propus >= (0)::numeric)),
  constraint cmag_linii_ramas_check CHECK ((ramas >= (0)::numeric)),
  constraint cmag_linii_schimbat_check CHECK ((schimbat >= (0)::numeric)),
  constraint cmag_linii_transferat_check CHECK ((transferat >= (0)::numeric)),
  constraint cmag_linii_vandut_check CHECK ((vandut >= (0)::numeric)),
  constraint cmag_linii_vandut_inainte_check CHECK ((vandut_inainte >= (0)::numeric))
);
alter table public.cmag_linii enable row level security;

create table public.cmag_minim (
  produs_id bigint not null,
  bucati numeric not null,
  constraint cmag_minim_pkey PRIMARY KEY (produs_id),
  constraint cmag_minim_bucati_check CHECK ((bucati >= (0)::numeric))
);
alter table public.cmag_minim enable row level security;

create table public.cmag_oameni (
  user_id uuid not null,
  rol text not null,
  constraint cmag_oameni_pkey PRIMARY KEY (user_id),
  constraint cmag_oameni_rol_check CHECK ((rol = ANY (ARRAY['agent'::text, 'aproba'::text])))
);
alter table public.cmag_oameni enable row level security;

create table public.cmag_setari (
  id integer default 1 not null,
  mod text default 'oprit'::text not null,
  agent_pornit boolean default false not null,
  prima_zi date,
  ora_propunere time without time zone default '09:00:00'::time without time zone not null,
  procent numeric default 20 not null,
  bucati numeric default 2 not null,
  plina_minute integer default 90 not null,
  saptamani integer,
  vitrina_plina jsonb default '{}'::jsonb not null,
  schimbat_de uuid,
  schimbat_la timestamp with time zone default now() not null,
  fara_zile date[] default '{}'::date[] not null,
  constraint cmag_setari_pkey PRIMARY KEY (id),
  constraint cmag_setari_bucati_check CHECK ((bucati >= (0)::numeric)),
  constraint cmag_setari_id_check CHECK ((id = 1)),
  constraint cmag_setari_mod_check CHECK ((mod = ANY (ARRAY['oprit'::text, 'umbra'::text, 'pornit'::text]))),
  constraint cmag_setari_plina_minute_check CHECK (((plina_minute >= 0) AND (plina_minute <= 600))),
  constraint cmag_setari_procent_check CHECK (((procent >= (0)::numeric) AND (procent <= (100)::numeric))),
  constraint cmag_setari_saptamani_check CHECK (((saptamani >= 1) AND (saptamani <= 12)))
);
alter table public.cmag_setari enable row level security;

create table public.cmag_zile (
  zi date not null,
  versiune integer default 0 not null,
  calculat_la timestamp with time zone,
  aprobat_de uuid,
  aprobat_la timestamp with time zone,
  trimis_la timestamp with time zone,
  constraint cmag_zile_pkey PRIMARY KEY (zi)
);
alter table public.cmag_zile enable row level security;

create table public.cmd_poze (
  id bigint generated always as identity,
  comanda_id bigint not null,
  path text not null,
  creat_la timestamp with time zone default now() not null,
  constraint cmd_poze_comanda_id_path_key UNIQUE (comanda_id, path),
  constraint cmd_poze_pkey PRIMARY KEY (id)
);
alter table public.cmd_poze enable row level security;

create table public.mesaje (
  id bigint generated always as identity,
  cheie uuid not null,
  user_id uuid not null,
  space_id text,
  fel text not null,
  text text not null,
  linii jsonb default '[]'::jsonb not null,
  semnalare_id bigint,
  created_at timestamp with time zone default now() not null,
  constraint mesaje_cheie_key UNIQUE (cheie),
  constraint mesaje_semnalare_id_key UNIQUE (semnalare_id),
  constraint mesaje_pkey PRIMARY KEY (id),
  constraint mesaje_check CHECK (((fel = ANY (ARRAY['om'::text, 'neconform'::text])) = (semnalare_id IS NULL))),
  constraint mesaje_fel_check CHECK ((fel = ANY (ARRAY['neconform'::text, 'vitrina'::text, 'necesar'::text, 'defect'::text, 'client'::text, 'program'::text, 'om'::text, 'altceva'::text]))),
  constraint mesaje_text_check CHECK (((length(TRIM(BOTH FROM text)) >= 1) AND (length(TRIM(BOTH FROM text)) <= 2000)))
);
alter table public.mesaje enable row level security;

create table public.mesaje_cuvinte (
  cuvant text not null,
  fel text not null,
  n integer default 0 not null,
  constraint mesaje_cuvinte_pkey PRIMARY KEY (cuvant, fel),
  constraint mesaje_cuvinte_cuvant_check CHECK ((cuvant ~ '^[a-z]{3,24}$'::text))
);
alter table public.mesaje_cuvinte enable row level security;

create table public.mesaje_drumuri (
  fel text not null,
  eticheta text not null,
  categorie text not null,
  la_loc text[] default '{}'::text[] not null,
  in_tura text[] default '{}'::text[] not null,
  oriunde text[] default '{}'::text[] not null,
  rezerva text[] default '{}'::text[] not null,
  constraint mesaje_drumuri_pkey PRIMARY KEY (fel)
);
alter table public.mesaje_drumuri enable row level security;

create table public.mesaje_oameni (
  mesaj_id bigint not null,
  user_id uuid not null,
  gata_la timestamp with time zone,
  constraint mesaje_oameni_pkey PRIMARY KEY (mesaj_id, user_id)
);
alter table public.mesaje_oameni enable row level security;

create table public.prod_comenzi_umbra (
  id bigint generated always as identity,
  fel text not null,
  space_id text,
  nume text default ''::text not null,
  zi date not null,
  linii jsonb default '[]'::jsonb not null,
  constraint prod_comenzi_umbra_pkey PRIMARY KEY (id),
  constraint prod_comenzi_umbra_fel_check CHECK ((fel = ANY (ARRAY['magazin'::text, 'b2b'::text])))
);
alter table public.prod_comenzi_umbra enable row level security;

create table public.prod_compozitie (
  produs text not null,
  semi text not null,
  cantitate numeric,
  unitate text,
  fara text default ''::text not null,
  pozitie integer default 0 not null,
  constraint prod_compozitie_pkey PRIMARY KEY (produs, semi),
  constraint prod_compozitie_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint prod_compozitie_unitate_check CHECK ((unitate = ANY (ARRAY['g'::text, 'kg'::text])))
);
alter table public.prod_compozitie enable row level security;

create table public.prod_gata (
  id bigint generated always as identity,
  ce text not null,
  space_id text,
  zi date not null,
  vazut jsonb,
  de uuid,
  la timestamp with time zone default clock_timestamp() not null,
  anulat_de uuid,
  anulat_la timestamp with time zone,
  neclare text[],
  constraint prod_gata_pkey PRIMARY KEY (id)
);
alter table public.prod_gata enable row level security;

create table public.prod_ingrediente (
  cod text not null,
  nume text not null,
  sursa text,
  pas_cantitate numeric,
  pas_unitate text,
  constraint prod_ingrediente_pkey PRIMARY KEY (cod),
  constraint prod_ingrediente_check CHECK (((pas_cantitate IS NULL) = (pas_unitate IS NULL))),
  constraint prod_ingrediente_pas_cantitate_check CHECK ((pas_cantitate > (0)::numeric)),
  constraint prod_ingrediente_pas_unitate_check CHECK ((pas_unitate = ANY (ARRAY['g'::text, 'kg'::text, 'ml'::text, 'l'::text, 'buc'::text]))),
  constraint prod_ingrediente_sursa_check CHECK ((sursa = ANY (ARRAY['furnizor'::text, 'magazin'::text, 'casa'::text])))
);
alter table public.prod_ingrediente enable row level security;

create table public.prod_istoric (
  id bigint generated always as identity,
  la timestamp with time zone default now() not null,
  de uuid,
  ce text not null,
  motiv text default ''::text not null,
  constraint prod_istoric_pkey PRIMARY KEY (id)
);
alter table public.prod_istoric enable row level security;

create table public.prod_neclare_vazute (
  cheie text not null,
  zi date not null,
  ora time without time zone not null,
  anuntat_la timestamp with time zone,
  constraint prod_neclare_vazute_pkey PRIMARY KEY (cheie)
);
alter table public.prod_neclare_vazute enable row level security;

create table public.prod_produse (
  cod text not null,
  produs_id bigint,
  nume text not null,
  cod_gesto text default ''::text not null,
  baza text default ''::text not null,
  simplu boolean default false not null,
  constraint prod_produse_produs_id_key UNIQUE (produs_id),
  constraint prod_produse_pkey PRIMARY KEY (cod)
);
alter table public.prod_produse enable row level security;

create table public.prod_sarje (
  face integer not null,
  acopera integer[] not null,
  constraint prod_sarje_pkey PRIMARY KEY (face),
  constraint prod_sarje_acopera_check CHECK (((cardinality(acopera) > 0) AND (acopera <@ ARRAY[1, 2, 3, 4, 5, 6, 7]))),
  constraint prod_sarje_face_check CHECK (((face >= 1) AND (face <= 7)))
);
alter table public.prod_sarje enable row level security;

create table public.prod_sarje_zile (
  face date not null,
  acopera date[] default '{}'::date[] not null,
  motiv text default ''::text not null,
  de_confirmat boolean default false not null,
  constraint prod_sarje_zile_pkey PRIMARY KEY (face)
);
alter table public.prod_sarje_zile enable row level security;

create table public.prod_semi (
  cod text not null,
  nume text not null,
  metoda text default ''::text not null,
  local boolean default false not null,
  direct boolean default false not null,
  randament_cantitate numeric,
  randament_unitate text,
  constraint prod_semi_pkey PRIMARY KEY (cod),
  constraint prod_semi_randament_cantitate_check CHECK ((randament_cantitate > (0)::numeric)),
  constraint prod_semi_randament_unitate_check CHECK ((randament_unitate = ANY (ARRAY['g'::text, 'kg'::text])))
);
alter table public.prod_semi enable row level security;

create table public.prod_semi_ingrediente (
  semi text not null,
  ingredient text not null,
  cantitate numeric,
  unitate text,
  pozitie integer default 0 not null,
  constraint prod_semi_ingrediente_pkey PRIMARY KEY (semi, ingredient),
  constraint prod_semi_ingrediente_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint prod_semi_ingrediente_unitate_check CHECK ((unitate = ANY (ARRAY['g'::text, 'kg'::text, 'ml'::text, 'l'::text, 'buc'::text])))
);
alter table public.prod_semi_ingrediente enable row level security;

create table public.prod_setari (
  id integer default 1 not null,
  mod text default 'oprit'::text not null,
  sectii text[] default '{patiserie}'::text[] not null,
  liste integer[] default '{}'::integer[] not null,
  sosire integer default 1 not null,
  pierdere numeric default 5 not null,
  stoc_valabil_zile integer default 1 not null,
  de_confirmat text[] default '{pierdere,sosire}'::text[] not null,
  pornit_la date,
  roluri_adaugate jsonb default '{}'::jsonb not null,
  constraint prod_setari_pkey PRIMARY KEY (id),
  constraint prod_setari_de_confirmat_check CHECK ((de_confirmat <@ ARRAY['pierdere'::text, 'sosire'::text])),
  constraint prod_setari_id_check CHECK ((id = 1)),
  constraint prod_setari_liste_check CHECK ((liste <@ ARRAY[1, 2, 3, 4, 5, 6, 7])),
  constraint prod_setari_mod_check CHECK ((mod = ANY (ARRAY['oprit'::text, 'umbra'::text, 'pornit'::text]))),
  constraint prod_setari_pierdere_check CHECK (((pierdere >= (0)::numeric) AND (pierdere <= (50)::numeric))),
  constraint prod_setari_sosire_check CHECK (((sosire >= 0) AND (sosire <= 7))),
  constraint prod_setari_stoc_valabil_zile_check CHECK (((stoc_valabil_zile >= 0) AND (stoc_valabil_zile <= 30)))
);
alter table public.prod_setari enable row level security;

create table public.prod_stoc (
  id bigint generated always as identity,
  semi text,
  ingredient text,
  cantitate numeric not null,
  unitate text not null,
  zi date not null,
  numarat_de uuid,
  numarat_la timestamp with time zone default now() not null,
  constraint prod_stoc_pkey PRIMARY KEY (id),
  constraint prod_stoc_cantitate_check CHECK ((cantitate >= (0)::numeric)),
  constraint prod_stoc_check CHECK ((num_nonnulls(semi, ingredient) = 1)),
  constraint prod_stoc_unitate_check CHECK ((unitate = ANY (ARRAY['g'::text, 'kg'::text, 'ml'::text, 'l'::text, 'buc'::text])))
);
alter table public.prod_stoc enable row level security;

create table public.prod_surse (
  lista date not null,
  ingredient text not null,
  sursa text not null,
  constraint prod_surse_pkey PRIMARY KEY (lista, ingredient),
  constraint prod_surse_sursa_check CHECK ((sursa = ANY (ARRAY['furnizor'::text, 'magazin'::text, 'casa'::text])))
);
alter table public.prod_surse enable row level security;

create table public.prod_variante (
  produs text not null,
  semi text not null,
  fara_semi text not null,
  cantitate numeric not null,
  unitate text not null,
  constraint prod_variante_pkey PRIMARY KEY (produs, semi, fara_semi),
  constraint prod_variante_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint prod_variante_unitate_check CHECK ((unitate = ANY (ARRAY['g'::text, 'kg'::text])))
);
alter table public.prod_variante enable row level security;

create table public.rebut_bonuri (
  id bigint generated always as identity,
  space_id text not null,
  numar text not null,
  user_id uuid,
  la timestamp with time zone default now() not null,
  constraint rebut_bonuri_space_id_numar_key UNIQUE (space_id, numar),
  constraint rebut_bonuri_pkey PRIMARY KEY (id),
  constraint rebut_bonuri_numar_check CHECK ((numar ~ '^[0-9A-Za-z/. -]{1,30}$'::text))
);
alter table public.rebut_bonuri enable row level security;

create table public.rebut_linii (
  id bigint generated always as identity,
  mesaj_id bigint,
  space_id text not null,
  zi date not null,
  cod text,
  nume text not null,
  unitate text not null,
  cantitate numeric not null,
  motiv text default ''::text not null,
  text text default ''::text not null,
  user_id uuid,
  la timestamp with time zone default now() not null,
  bon_id bigint,
  constraint rebut_linii_pkey PRIMARY KEY (id),
  constraint rebut_linii_cantitate_check CHECK (((cantitate > (0)::numeric) AND (cantitate < (10000)::numeric))),
  constraint rebut_linii_unitate_check CHECK ((unitate = ANY (ARRAY['buc'::text, 'kg'::text])))
);
alter table public.rebut_linii enable row level security;

create table public.rec_facturi (
  id bigint generated always as identity,
  space_id text,
  loc_stiut boolean default true not null,
  furnizor text not null,
  furnizor_cui text default ''::text not null,
  numar text default ''::text not null,
  data_facturii date,
  total numeric,
  sursa text default 'e-factura'::text not null,
  poza_id bigint,
  citita jsonb default '{}'::jsonb not null,
  rezultat jsonb default '{}'::jsonb not null,
  probleme jsonb default '[]'::jsonb not null,
  stare text default 'DE_NUMARAT'::text not null,
  pe_telefon boolean default false not null,
  cerut integer default 1 not null,
  lucrat integer default 0 not null,
  comandata_de uuid,
  numarat_de uuid,
  numarat_la timestamp with time zone,
  introdusa_de uuid,
  introdusa_la timestamp with time zone,
  inchisa_de uuid,
  inchisa_la timestamp with time zone,
  inchis_ca text,
  anuntat_la timestamp with time zone,
  creat_la timestamp with time zone default now() not null,
  constraint rec_facturi_pkey PRIMARY KEY (id),
  constraint rec_facturi_check CHECK (((numarat_de IS NULL) = (numarat_la IS NULL))),
  constraint rec_facturi_check1 CHECK (((introdusa_de IS NULL) = (introdusa_la IS NULL))),
  constraint rec_facturi_check2 CHECK (((inchisa_la IS NULL) = (inchis_ca IS NULL))),
  constraint rec_facturi_check3 CHECK (((numarat_la IS NULL) OR (space_id IS NOT NULL))),
  constraint rec_facturi_furnizor_check CHECK (((length(btrim(furnizor)) >= 1) AND (length(btrim(furnizor)) <= 160))),
  constraint rec_facturi_inchis_ca_check CHECK ((inchis_ca = ANY (ARRAY['mana'::text, 'nu'::text, 'recitire'::text]))),
  constraint rec_facturi_stare_check CHECK ((stare = ANY (ARRAY['BLOCATA'::text, 'CERE_OM'::text, 'DE_NUMARAT'::text, 'GATA'::text])))
);
alter table public.rec_facturi enable row level security;

create table public.rec_furnizori (
  cui text not null,
  nume text not null,
  confirmat_de uuid not null,
  confirmat_la timestamp with time zone default now() not null,
  constraint rec_furnizori_pkey PRIMARY KEY (cui),
  constraint rec_furnizori_cui_check CHECK ((cui ~ '^[0-9A-Z]{2,14}$'::text))
);
alter table public.rec_furnizori enable row level security;

create table public.rec_legaturi (
  furnizor_cui text not null,
  cheie text not null,
  fel text default 'marfa'::text not null,
  produs text,
  um_factura text,
  factor numeric,
  confirmat_pe text not null,
  de uuid not null,
  la timestamp with time zone default now() not null,
  constraint rec_legaturi_pkey PRIMARY KEY (furnizor_cui, cheie),
  constraint rec_legaturi_check CHECK (((fel <> 'marfa'::text) OR (num_nonnulls(produs, um_factura, factor) = 3))),
  constraint rec_legaturi_cheie_check CHECK ((cheie <> ''::text)),
  constraint rec_legaturi_factor_check CHECK (((factor > (0)::numeric) AND (factor <= (10000000)::numeric))),
  constraint rec_legaturi_fel_check CHECK ((fel = ANY (ARRAY['marfa'::text, 'garantie'::text, 'serviciu'::text])))
);
alter table public.rec_legaturi enable row level security;

create table public.rec_linii (
  id bigint generated always as identity,
  factura_id bigint not null,
  linie text not null,
  pozitie integer default 0 not null,
  produs text not null,
  detaliu text default ''::text not null,
  unitate text default 'buc'::text not null,
  cantitate numeric(12,3) not null,
  pe integer default 1 not null,
  numarat numeric(12,3),
  scoasa boolean default false not null,
  expira date,
  expira_anuntat integer default 0 not null,
  expira_gata_de uuid,
  expira_gata_la timestamp with time zone,
  constraint rec_linii_factura_id_linie_key UNIQUE (factura_id, linie),
  constraint rec_linii_pkey PRIMARY KEY (id),
  constraint rec_linii_cantitate_check CHECK ((cantitate > (0)::numeric)),
  constraint rec_linii_numarat_check CHECK ((numarat >= (0)::numeric)),
  constraint rec_linii_pe_check CHECK ((pe > 0)),
  constraint rec_linii_produs_check CHECK (((length(btrim(produs)) >= 1) AND (length(btrim(produs)) <= 160)))
);
alter table public.rec_linii enable row level security;

create table public.rec_oameni (
  user_id uuid not null,
  constraint rec_oameni_pkey PRIMARY KEY (user_id)
);
alter table public.rec_oameni enable row level security;

create table public.rec_poze (
  id bigint generated always as identity,
  space_id text not null,
  cale text not null,
  facuta_de uuid not null,
  la timestamp with time zone default now() not null,
  citita_la timestamp with time zone,
  constraint rec_poze_cale_key UNIQUE (cale),
  constraint rec_poze_pkey PRIMARY KEY (id)
);
alter table public.rec_poze enable row level security;

create table public.rec_preturi (
  factura_id bigint not null,
  linie text not null,
  produs text not null,
  data date not null,
  furnizor text not null,
  pret numeric not null,
  constraint rec_preturi_pkey PRIMARY KEY (factura_id, linie),
  constraint rec_preturi_pret_check CHECK ((pret > (0)::numeric))
);
alter table public.rec_preturi enable row level security;

create table public.rec_produse (
  cod text not null,
  nume text not null,
  um text not null,
  activ boolean default true not null,
  vazut_la timestamp with time zone default now() not null,
  cu_data boolean default true not null,
  constraint rec_produse_pkey PRIMARY KEY (cod)
);
alter table public.rec_produse enable row level security;

create table public.rec_raspunsuri (
  id bigint generated always as identity,
  factura_id bigint not null,
  cod text not null,
  linie text,
  raspuns jsonb default '{}'::jsonb not null,
  de uuid not null,
  la timestamp with time zone default now() not null,
  anulat boolean default false not null,
  constraint rec_raspunsuri_pkey PRIMARY KEY (id)
);
alter table public.rec_raspunsuri enable row level security;

create table public.rec_setari (
  id integer default 1 not null,
  pornita boolean default false not null,
  firma_cui text,
  function_url text default ''::text not null,
  secret text default replace(((gen_random_uuid())::text || (gen_random_uuid())::text), '-'::text, ''::text) not null,
  expira_zile integer default 3 not null,
  constraint rec_setari_pkey PRIMARY KEY (id),
  constraint rec_setari_expira_zile_check CHECK (((expira_zile >= 1) AND (expira_zile <= 30))),
  constraint rec_setari_firma_cui_check CHECK ((firma_cui ~ '^[0-9]{2,12}$'::text)),
  constraint rec_setari_id_check CHECK ((id = 1))
);
alter table public.rec_setari enable row level security;

create table public.reguli_teren_zile (
  space_id text not null,
  zi date not null,
  regula integer not null,
  stare text not null,
  de uuid,
  la timestamp with time zone default now() not null,
  constraint reguli_teren_zile_pkey PRIMARY KEY (space_id, zi, regula),
  constraint reguli_teren_zile_regula_check CHECK (((regula >= 1) AND (regula <= 3))),
  constraint reguli_teren_zile_stare_check CHECK ((stare = ANY (ARRAY['facut'::text, 'lipsa'::text])))
);
alter table public.reguli_teren_zile enable row level security;

-- Coloane adăugate la tabele din migrările 0001-0056.
alter table public.cmd_clienti add column pregatit_la text;
alter table public.cmd_comenzi add column pregatit_la text;
alter table public.cmd_setari add column paine_direct boolean default false not null;
alter table public.cmd_setari add column paine_afla text default 'AE'::text not null;
alter table public.shifts add column fara_pontaj boolean default false not null;
alter table public.tasks add column ordine smallint;

reset search_path;
reset check_function_bodies;
