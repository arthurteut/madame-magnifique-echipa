#!/bin/bash
# Pune peste baza locală de probă migrările schemei „horeca” (P&L, GPS, WhatsApp, decizii). Folderul lor se dă ca argument; nu stau în acest depozit.
set -u
M=${1:?folderul cu migrările horeca}; B=${2:-ghid}; D=$(mktemp -d); cp "$M"/*.sql "$D"/; chmod -R a+rX "$D"
for f in $(ls "$D"); do su postgres -c "psql -p 54329 -q -d $B -v ON_ERROR_STOP=1 -f $D/$f" 2>&1 | grep -E "ERROR|FATAL" | sed "s|^|$f: |"; done
