**THE TPC SOFTWARE IS AVAILABLE WITHOUT CHARGE FROM TPC.**

# DSB 한국어 매뉴얼 (CUBRID 판)

DSB 는 Microsoft 가 TPC-DS 를 고쳐 만든 분석용 벤치마크입니다. 스키마는 TPC-DS 와 같지만 데이터의 값이 한쪽으로 몰려 있고(편향) 열끼리 관련이 있어, 옵티마이저의 행 수 추정이 어려워집니다. 이 디렉터리는 DSB 를 CUBRID 에서 돌리기 위한 스크립트, 스키마, 질의입니다.

> 여기서 얻은 성능 결과는 **TPC 의 공식 결과(TPC Benchmark Results)와 비교할 수 없습니다.** 결과를 공개할 때도 이 사실을 함께 적어야 합니다. 이용 조건은 [`TPC_DS_EULA.txt`](TPC_DS_EULA.txt) 와 [`LICENSE.dsb.txt`](LICENSE.dsb.txt) 에 있습니다.

## 1. 무엇이 들어 있나

**데이터**는 크기 때문에 올리지 않았습니다. `load.sh` 가 원본 생성기를 받아 만듭니다. 테이블은 25개이고, SF10 의 큰 테이블은 다음과 같습니다.

| 테이블 | 내용 | SF10 행 수 |
|---|---|---|
| `inventory` | 재고 | 133,110,000 |
| `store_sales` | 매장 판매 | 28,800,991 |
| `catalog_sales` | 카탈로그 판매 | 14,397,492 |
| `store_returns` | 매장 반품 | 7,198,194 |
| `web_sales` | 웹 판매 | 7,197,566 |
| `catalog_returns` | 카탈로그 반품 | 2,158,260 |
| `customer_demographics` | 고객 특성 | 1,920,800 |
| `web_returns` | 웹 반품 | 1,440,354 |

**질의**는 53개이고, 원본의 질의 틀 52개에서 만들었습니다.

| 이름 | 종류 | 개수 |
|---|---|---|
| `q_aNNN` | 집계가 있는 조인 질의 | 15 |
| `q_mNNN` | 부질의·CTE 등 여러 블록으로 된 질의 | 23 |
| `q_sNNN` | 집계를 뺀 조인 질의 (select-project-join) | 15 |

`NNN` 은 원본 질의 틀의 번호입니다.

**파일**

```
cubrid/dsb/
  load.sh            받기, 빌드, 생성, 변환, 적재, 통계까지 한 번에
  convert.sh         생성기가 만든 .dat 을 loaddb 형식으로 바꾸는 스크립트
  create_table.sql   테이블 25개
  create_index.sql   기본 키 24개, 인덱스 45개
  types.tsv          테이블별 열 타입 (convert.sh 가 읽음)
  patches/dsdgen-memory.patch   생성기의 메모리 오류 수정
  queries/*.sql
```

## 2. 준비

- CUBRID 가 설치되어 있고 `$CUBRID`, `$CUBRID_DATABASES` 가 설정되어 있어야 합니다. `cubrid`, `csql` 이 `PATH` 에 있어야 합니다.
- `UPDATE STATISTICS … WITH FULLSCAN, 300 BUCKETS` 를 지원하는 버전이 필요합니다(11.5 개발판에서 확인했습니다).
- `git`, `gcc`, `make`, `flex`, `bison`, `patch`, `python3` 가 필요합니다.
- 디스크: SF10 은 DB 46GB 와 생성·변환한 파일 약 24GB 를 씁니다.

## 3. 적재

```bash
bash cubrid/dsb/load.sh dsb ~/dsb_work 10
```

인자는 차례로 DB 이름, 작업 디렉터리, 크기(SF)입니다. SF1 은 약 11분, SF10 은 서버 한 대에서 2시간 남짓 걸립니다. 스크립트는 다음을 차례로 합니다.

1. [microsoft/dsb](https://github.com/microsoft/dsb) 를 받아 패치하고 빌드
2. 데이터 생성 (`data/*.dat`)
3. `loaddb` 형식의 UTF-8 파일로 변환 (`loaddb/*.load`)
4. DB 생성, 테이블 생성, 적재
5. 기본 키와 인덱스 생성
6. 전수 스캔 통계와 히스토그램 (300 버킷)
7. 테이블마다 행 수를 원본과 대조

마지막에 `dsb 적재 완료` 가 나오면 끝이고, 서버는 내려 둔 상태입니다. 그 뒤 `src`, `data`, `loaddb` 디렉터리는 지워도 됩니다.

원본 생성기는 두 곳에서 메모리를 잘못 다뤄 실행 도중 죽을 수 있습니다. `patches/dsdgen-memory.patch` 가 이를 고칩니다. 데이터의 분포를 바꾸는 수정은 아닙니다.

## 4. 질의 실행

```bash
cubrid server start dsb
csql -u dba -i cubrid/dsb/queries/q_a013.sql dsb
```

**실행 계획과 추정 행 수**는 `SET OPTIMIZATION LEVEL 514;`, **실제로 읽은 행 수와 시간**은 `SET TRACE ON;` … `SHOW TRACE;` 로 봅니다.

```bash
(echo "SET TRACE ON;"; cat cubrid/dsb/queries/q_a013.sql; echo "SHOW TRACE;") > trace.sql
csql -u dba -i trace.sql dsb
```

DSB 원본에는 정답 파일이 없습니다. 결과를 확인하려면 두 빌드의 결과를 서로 비교하십시오. 질의의 조건값은 SF10 에서 고른 것이라, 다른 크기에서는 결과가 0행인 질의가 늘 수 있습니다.

## 5. 시간을 잴 때

- SF10 을 메모리에 모두 올리려면 `data_buffer_size` 가 40G 이상이어야 합니다. 그보다 작으면 디스크를 읽는 시간이 섞입니다.
- 질의마다 한 번은 버리고(예열), 그 뒤 3번 이상 재서 중앙값을 씁니다.
- 두 빌드나 두 설정을 비교할 때는 번갈아 재고, 순서를 바꿔 한 번 더 잽니다.
- 통계를 다시 만들었으면 서버를 다시 띄웁니다.
- 오래 걸리는 질의가 있으니 제한 시간을 정해 둡니다. 특히 `q_m010`, `q_m032` 가 매우 오래 걸립니다. `csql` 을 끊어도 서버의 질의는 계속 돌므로 `cubrid killtran --kill-program-name csql dsb` 로 끊습니다.

## 6. 원본과 다른 점

질의는 원본의 PostgreSQL 용 틀에서 만들고, 문법이 다른 곳만 바꿨습니다.

| 자리 | 원본 | CUBRID 판 | 질의 |
|---|---|---|---|
| 날짜 계산 | `+ interval '30 day'` | `ADDDATE`, `SUBDATE` | 14개 |
| 소계 | `GROUP BY ROLLUP (…)` | `GROUP BY … WITH ROLLUP` | `q_a018`, `q_a027`, `q_m080` |
| 소계 표시 | `GROUPING()` | `CASE` 식 | `q_a027` |
| 정렬 | 어느 테이블의 열인지 모호한 `ORDER BY` | 테이블 이름을 붙임 | `q_a072`, `q_m058` |
| 별칭 | `returns`, `year` | `[returns]`, `[year]` (예약어) | `q_m080`, `q_m075` |
| 나눗셈 | `a / b` | `a / NULLIF(b, 0)` | `q_m075` |

- `q_m075` 는 `b > 0` 조건이 함께 있지만, CUBRID 가 나눗셈을 먼저 계산하면 "0으로 나눔" 오류가 나서 바꿨습니다. 결과는 같습니다.
- 인덱스는 원본의 정의에서 `INCLUDE` 열을 빼고, 기본 키와 겹치는 것을 뺐습니다. 외래 키는 만들지 않습니다.
- 데이터는 latin1 이라 UTF-8 로 바꿔 적재합니다.

## 7. 자주 겪는 문제

| 증상 | 할 일 |
|---|---|
| 생성기 빌드에서 `yacc` 나 `lex` 를 찾지 못함 | `bison`, `flex` 를 설치하고 `src` 디렉터리를 지운 뒤 다시 합니다 |
| `createdb` 가 `already exists` 로 실패 | `cubrid deletedb dsb` 로 지우거나 다른 이름을 씁니다. 만들어 둔 데이터는 다시 씁니다 |
| 크기(SF)를 바꿔 다시 적재 | 그대로 실행하면 `data` 와 `loaddb` 를 새로 만듭니다 |
| `UPDATE STATISTICS … BUCKETS` 가 문법 오류 | 이 문법이 없는 버전입니다. `load.sh` 에서 `, 300 BUCKETS` 를 뺍니다 |

## 인용

> B. Ding, S. Chaudhuri, J. Gehrke, V. Narasayya, "DSB: A Decision Support Benchmark for Workload-Driven and Traditional Database Systems", PVLDB 14(13), 2021.

DSB 원본은 Microsoft 의 것이고(MIT), 그 바탕인 TPC-DS 도구와 질의 틀은 TPC 의 것입니다(TPC EULA).
