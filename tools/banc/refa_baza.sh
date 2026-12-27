#!/bin/bash
# Reface de la zero baza locală de probă (clusterul „test”, portul 54329, baza „ghid” sau cea din BANC_BAZA). Se rulează ca root, din rădăcina depozitului.
set -u
B=${BANC_BAZA:-ghid}; D=/tmp/ghiddb; [ "$B" = ghid ] || D=/tmp/banc_$B; mkdir -p $D; cp supabase/tests/00_mediu_supabase_local.sql supabase/migrations/*.sql tools/banc/fixture_*.sql $D/; chmod -R a+rX $D
pg_lsclusters | grep -q "16 *test" || pg_createcluster 16 test -p 54329 >/dev/null
pg_ctlcluster 16 test start 2>/dev/null; sleep 3
P="psql -p 54329 -q"
su postgres -c "$P -c 'drop database if exists $B' -c 'create database $B encoding \$\$UTF8\$\$ template template0 locale \$\$C.utf8\$\$'"
rula() { su postgres -c "$P -d $B -f $D/$1" 2>&1 | grep -E "ERROR|FATAL" | sed "s|^|$1: |"; }
rula 00_mediu_supabase_local.sql; rula 0001_schema_si_autentificare.sql; rula fixture_baza.sql
for f in $(ls supabase/migrations | grep -v '^0001_'); do rula $f; done
rula fixture_conturi.sql
su postgres -c "$P -d $B -At -c 'select count(*) || \$\$ conturi, \$\$ || (select count(*) from public.roles) || \$\$ roluri\$\$ from public.profiles'"
