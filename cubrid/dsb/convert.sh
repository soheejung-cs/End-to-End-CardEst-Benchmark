#!/usr/bin/env bash
# 사용법: convert.sh <dsdgen 이 만든 .dat 디렉터리> <출력 디렉터리>
# '|' 로 나뉜 latin1 파일(<테이블>.dat)을 loaddb -t 형식의 UTF-8 파일(<테이블>.load)로 바꾼다. 열 타입은 types.tsv 에서 읽는다.
set -eu
IN=$1; OUT=$2; HERE=$(cd "$(dirname "$0")" && pwd); mkdir -p "$OUT"
while IFS=$'\t' read -r t types; do
  if grep -qE 'char|date|time' <<< "$types"; then
    PYTHONIOENCODING=utf-8 python3 - "$types" "$IN/$t.dat" "$OUT/$t.load" <<'P'
import io, sys
quoted = [t in ('char', 'varchar', 'date', 'time') for t in sys.argv[1].split(',')]
with io.open(sys.argv[2], encoding='latin-1', newline='\n') as f, io.open(sys.argv[3], 'w', encoding='utf-8') as out:
    for n, line in enumerate(f, 1):
        cells = line.rstrip('\n').split('|')
        assert len(cells) == len(quoted), (sys.argv[2], n)
        out.write(' '.join('NULL' if c == '' else "'" + c.replace("'", "''") + "'" if q else c for c, q in zip(cells, quoted)) + '\n')
P
  else      # 숫자뿐인 큰 테이블은 sed 로 빠르게
    LC_ALL=C sed -e 's/^|/NULL|/' -e 's/||/|NULL|/g' -e 's/||/|NULL|/g' -e 's/|$/|NULL/' -e 's/|/ /g' "$IN/$t.dat" > "$OUT/$t.load"
  fi
  echo "$t"
done < "$HERE/types.tsv"
