#!/usr/bin/env bash
# load.sh [database name] [directory for the volumes]   (default: statsceb, the current directory)
# Creates the database, loads the 8 tables, creates the keys and indexes, gathers full scan statistics with 300 buckets,
# and compares the number of rows with the files. Needs $CUBRID and $CUBRID_DATABASES, and csql/cubrid in PATH.
set -eu
DB=${1:-statsceb}; DIR=${2:-$PWD}; HERE=$(cd "$(dirname "$0")" && pwd)
TABLES="users posts postLinks postHistory comments votes badges tags"
TMP=$(mktemp -d "$DIR/load.XXXXXX"); trap 'rm -rf "$TMP"' EXIT

cd "$DIR"
cubrid createdb --db-volume-size=512M --log-volume-size=512M "$DB" en_US.utf8
csql -S -u dba -i "$HERE/create_table.sql" "$DB"
for t in $TABLES; do
  gzip -dc "$HERE/data/$t.load.gz" > "$TMP/$t.load"
  cubrid loaddb -S -u dba -c 100000 --no-statistics -d "$TMP/$t.load" -t "$t" "$DB"
done
csql -S -u dba -i "$HERE/create_index.sql" "$DB"

cubrid server start "$DB"
bad=0
for t in $TABLES; do
  csql -u dba -c "UPDATE STATISTICS ON [$t] WITH FULLSCAN, 300 BUCKETS" "$DB" > /dev/null
  want=$(wc -l < "$TMP/$t.load"); got=$(csql -u dba -t -N -c "SELECT COUNT(*) FROM [$t]" "$DB" | grep -oE '[0-9]+' | head -1)
  echo "$t: $got rows (expected $want)"; [ "$want" = "$got" ] || bad=1
done
cubrid server stop "$DB"      # a plan cached before the statistics would stay in use
[ $bad = 0 ] && echo "$DB is loaded" || { echo "the number of rows differs"; exit 1; }
