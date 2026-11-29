#!/bin/bash
# Reface de la zero baza locală de probă (clusterul „test”, portul 54329, baza „ghid”). Se rulează ca root, din rădăcina depozitului.
set -u
D=/tmp/ghiddb; mkdir -p $D; cp supabase/tests/00_mediu_supabase_local.sql supabase/migrations/*.sql tools/banc/fixture_*.sql $D/; chmod -R a+rX $D
pg_lsclusters | grep -q "16 *test" || pg_createcluster 16 test -p 54329 >/dev/null
pg_ctlcluster 16 test start 2>/dev/null; sleep 3
P="psql -p 54329 -q"
su postgres -c "$P -c 'drop database if exists ghid' -c 'create database ghid'"
rula() { su postgres -c "$P -d ghid -f $D/$1" 2>&1 | grep -E "ERROR|FATAL" | sed "s|^|$1: |"; }
rula 00_mediu_supabase_local.sql; rula 0001_schema_si_autentificare.sql; rula fixture_baza.sql
for f in $(ls supabase/migrations | grep -v '^0001_'); do rula $f; done
rula fixture_conturi.sql
su postgres -c "$P -d ghid -At -c 'select count(*) || \$\$ conturi, \$\$ || (select count(*) from public.roles) || \$\$ roluri\$\$ from public.profiles'"
