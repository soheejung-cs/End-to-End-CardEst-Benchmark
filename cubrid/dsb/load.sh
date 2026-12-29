#!/usr/bin/env bash
# 사용법: load.sh [DB 이름] [작업 디렉터리] [SF]   (기본값: dsb, 현재 디렉터리, 10)
# DSB 원본을 받아 생성기를 고쳐 빌드하고, 데이터를 만들어 CUBRID 에 적재하고, 전수 스캔 통계(300 버킷)를 모은 뒤 행 수를 확인한다.
# 작업 디렉터리에 src(원본), data(생성한 .dat), loaddb(변환한 파일), DB 볼륨이 생긴다. 이미 만든 data 와 loaddb 는 다시 쓴다.
# DSB 는 TPC-DS 에서 나온 것이라 TPC 의 공식 결과와 비교할 수 없다. 이용 조건: TPC_DS_EULA.txt
set -eu
DB=${1:-dsb}; WORK=${2:-$PWD}; SF=${3:-10}; HERE=$(cd "$(dirname "$0")" && pwd); mkdir -p "$WORK"; cd "$WORK"; WORK=$PWD

if [ ! -x src/code/tools/dsdgen ]; then
  [ -d src ] || git clone --depth 1 https://github.com/microsoft/dsb.git src
  (cd src/code/tools && patch -p1 --binary < "$HERE/patches/dsdgen-memory.patch" && make OS=LINUX LINUX_CFLAGS="-O2 -w -fcommon" dsdgen tpcds.idx)
fi
if [ ! -f "data/SF$SF" ]; then
  rm -rf data loaddb; mkdir data
  (cd src/code/tools && ./dsdgen -scale "$SF" -terminate N -force -dir "$WORK/data"); touch "data/SF$SF"
fi
[ -f loaddb/done ] || { bash "$HERE/convert.sh" data loaddb; touch loaddb/done; }

VOL=512M; [ "$SF" -ge 10 ] && VOL=8G
cubrid createdb --db-volume-size=$VOL --log-volume-size=512M "$DB" en_US.utf8
csql -S -u dba -i "$HERE/create_table.sql" "$DB"
for t in $(cut -f1 "$HERE/types.tsv"); do
  echo "적재: $t"; cubrid loaddb -S -u dba -c 100000 --no-statistics -d "loaddb/$t.load" -t "$t" "$DB"
done
csql -S -u dba -i "$HERE/create_index.sql" "$DB"

cubrid server start "$DB"
bad=0
for t in $(cut -f1 "$HERE/types.tsv"); do
  csql -u dba -c "UPDATE STATISTICS ON [$t] WITH FULLSCAN, 300 BUCKETS" "$DB" > /dev/null
  want=$(wc -l < "data/$t.dat"); got=$(csql -u dba -t -N -c "SELECT COUNT(*) FROM [$t]" "$DB" | grep -oE '[0-9]+' | head -1)
  echo "$t: $got 행 (원본 $want)"; [ "$want" = "$got" ] || bad=1
done
cubrid server stop "$DB"      # 통계를 모으기 전에 캐시된 계획이 계속 쓰이지 않게 내린다
[ $bad = 0 ] && echo "$DB 적재 완료" || { echo "행 수가 다릅니다"; exit 1; }
