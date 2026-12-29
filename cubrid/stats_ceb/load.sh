#!/usr/bin/env bash
# 사용법: load.sh [DB 이름] [볼륨을 둘 디렉터리]   (기본값: statsceb, 현재 디렉터리)
# DB 를 만들고, 테이블 8개를 적재하고, 기본 키와 인덱스를 만들고, 전수 스캔 통계(300 버킷)를 모은 뒤 행 수를 확인한다.
# $CUBRID 와 $CUBRID_DATABASES 가 설정되어 있고 cubrid, csql 이 PATH 에 있어야 한다.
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
  echo "$t: $got 행 (정답 $want)"; [ "$want" = "$got" ] || bad=1
done
cubrid server stop "$DB"      # 통계를 모으기 전에 캐시된 계획이 계속 쓰이지 않게 내린다
[ $bad = 0 ] && echo "$DB 적재 완료" || { echo "행 수가 다릅니다"; exit 1; }
