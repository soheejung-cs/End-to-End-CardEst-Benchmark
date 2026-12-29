# CUBRID 용 STATS-CEB

원본 벤치마크(이 저장소의 `master`)를 CUBRID 에서 바로 돌릴 수 있게 바꾼 것입니다. `cubrid` 브랜치의 `cubrid/` 아래만 더했고 원본 파일은 고치지 않았습니다.

STATS-CEB 는 통계 질의응답 사이트의 실제 데이터(테이블 8개, 약 103만 행)와 `COUNT(*)` 조인 질의 146개로 이루어진 카디널리티 추정 벤치마크입니다. 열 사이와 테이블 사이의 상관이 크고, 질의마다 정답 행 수가 있습니다.

> Y. Han et al., "Cardinality Estimation in DBMS: A Comprehensive Benchmark Evaluation", PVLDB 15(4), 2021.

## 적재

`$CUBRID`, `$CUBRID_DATABASES` 가 설정되어 있고 `cubrid`, `csql` 이 `PATH` 에 있어야 합니다. 디스크는 약 1.2GB 를 씁니다.

```bash
bash cubrid/stats_ceb/load.sh statsceb <볼륨을 둘 디렉터리>
```

DB 생성, 테이블 8개 적재, 기본 키와 인덱스, 전수 스캔 통계(300 버킷)까지 하고 행 수를 확인합니다. 끝나면 서버를 내려 둡니다.

직접 적재하려면 이 순서로 합니다.

1. `create_table.sql`
2. `data/<테이블>.load.gz` 를 풀어 테이블마다 `cubrid loaddb -S -u dba -d <파일> -t <테이블> <DB>`
3. `create_index.sql`
4. 테이블마다 `UPDATE STATISTICS ON <테이블> WITH FULLSCAN, 300 BUCKETS`

## 확인

```bash
cubrid server start statsceb
python3 cubrid/stats_ceb/check.py statsceb 300
```

질의 146개를 한 번씩 돌려 결과를 원본의 정답 행 수(`queries/truth.tsv`)와 비교합니다. 결과가 100억 행이 넘는 질의가 몇 개 있어(`q058`, `q120`, `q122` 등) 제한 시간에 걸릴 수 있습니다.

## 원본과 다른 점

| 자리 | 원본 | CUBRID |
|---|---|---|
| 스키마 | `SERIAL PRIMARY KEY` | `INT`, 적재한 뒤 `PRIMARY KEY` 추가 |
| 스키마 | `TIMESTAMP` | `DATETIME` |
| 스키마·질의 | 열 이름 `Date`, `Count` (CUBRID 의 예약어) | `[Date]`, `[Count]` |
| 질의 | `'…'::timestamp` | `datetime'…'` |

질의의 조건, 조인, 순서는 그대로입니다. 질의 번호(`q001` ~ `q146`)는 `workloads/stats_CEB/stats_CEB.sql` 의 줄 번호입니다.

`convert.py` 는 `data/` 와 `queries/` 를 원본 파일에서 다시 만듭니다.
