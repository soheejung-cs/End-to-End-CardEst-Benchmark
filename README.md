# STATS-CEB 한국어 매뉴얼 (CUBRID 판)

STATS-CEB 는 옵티마이저의 **카디널리티 추정**(질의의 중간 결과가 몇 행일지 짐작하는 일)이 얼마나 정확한지, 그 짐작이 실행 시간에 어떤 영향을 주는지 보는 벤치마크입니다. 이 브랜치(`cubrid`)는 원본을 CUBRID 에서 바로 돌릴 수 있게 스키마, 적재 파일, 질의, 스크립트를 더한 것입니다.

- 더한 것은 모두 [`cubrid/stats_ceb/`](cubrid/stats_ceb) 에 있습니다. 원본의 데이터와 질의는 고치지 않았습니다.
- 데이터의 편향이 큰 분석용 벤치마크 **DSB** 의 CUBRID 판도 함께 있습니다: [`cubrid/dsb/README.md`](cubrid/dsb/README.md)
- 원본 영어 설명은 [`README.en.md`](README.en.md) 에 있습니다. PostgreSQL 13.1 에 추정 기법을 끼워 넣어 비교하는 방법은 그 문서를 보십시오.

## 1. 무엇이 들어 있나

**데이터**: 통계 질의응답 사이트의 실제 데이터입니다. 만들어 낸 데이터와 달리 값이 한쪽으로 몰려 있고, 열끼리·테이블끼리 관련이 큽니다. 그래서 "열은 서로 무관하다"고 가정하는 추정이 크게 틀립니다.

| 테이블 | 내용 | 행 수 |
|---|---|---|
| `users` | 사용자 | 40,325 |
| `posts` | 질문과 답변 | 91,976 |
| `postLinks` | 글 사이의 연결 | 11,102 |
| `postHistory` | 글 수정 이력 | 303,187 |
| `comments` | 댓글 | 174,305 |
| `votes` | 투표 | 328,064 |
| `badges` | 배지 | 79,851 |
| `tags` | 태그 | 1,032 |

**질의**: 146개이고 모두 `SELECT COUNT(*)` 입니다. 테이블을 2~7개 조인하고 범위·등호 조건이 붙습니다. 결과 행 수는 200행부터 178억 행까지이며, 질의마다 정답 행 수가 함께 있습니다.

**파일**

```
cubrid/stats_ceb/
  load.sh            한 번에 적재하는 스크립트
  check.py           질의를 돌려 정답과 비교하는 스크립트
  create_table.sql   테이블
  create_index.sql   기본 키 8개, 인덱스 12개
  data/*.load.gz     loaddb 용 데이터 (테이블마다 하나)
  queries/q001.sql … q146.sql
  queries/truth.tsv  질의 번호와 정답 행 수
  convert.py         data/ 와 queries/ 를 원본에서 다시 만드는 스크립트
```

## 2. 준비

- CUBRID 가 설치되어 있고 `$CUBRID`, `$CUBRID_DATABASES` 가 설정되어 있어야 합니다. `cubrid`, `csql` 이 `PATH` 에 있어야 합니다.
- `UPDATE STATISTICS … WITH FULLSCAN, 300 BUCKETS` 를 지원하는 버전이 필요합니다(11.5 개발판에서 확인했습니다).
- `bash`, `gzip`, `python3` 가 필요합니다. 디스크는 약 1.2GB 를 씁니다.

```bash
git clone -b cubrid https://github.com/soheejung-cs/End-to-End-CardEst-Benchmark.git
cd End-to-End-CardEst-Benchmark
```

## 3. 적재

```bash
mkdir -p ~/statsceb_db
bash cubrid/stats_ceb/load.sh statsceb ~/statsceb_db
```

첫 번째 인자는 DB 이름, 두 번째는 볼륨을 둘 디렉터리입니다. 1~3분 걸립니다. 스크립트는 다음을 차례로 합니다.

1. DB 생성 (`en_US.utf8`)
2. 테이블 생성과 데이터 적재 (`cubrid loaddb -S`)
3. 기본 키와 인덱스 생성
4. 전수 스캔 통계와 히스토그램 (300 버킷)
5. 테이블마다 행 수 확인

마지막에 `statsceb 적재 완료` 가 나오면 끝입니다. 서버는 내려 둔 상태입니다.

**손으로 적재할 때**

```bash
cd ~/statsceb_db
cubrid createdb --db-volume-size=512M --log-volume-size=512M statsceb en_US.utf8
csql -S -u dba -i <저장소>/cubrid/stats_ceb/create_table.sql statsceb
gzip -dc <저장소>/cubrid/stats_ceb/data/users.load.gz > users.load     # 테이블 8개를 되풀이
cubrid loaddb -S -u dba -c 100000 -d users.load -t users statsceb
csql -S -u dba -i <저장소>/cubrid/stats_ceb/create_index.sql statsceb
cubrid server start statsceb
csql -u dba -c "UPDATE STATISTICS ON users WITH FULLSCAN, 300 BUCKETS" statsceb    # 테이블 8개를 되풀이
cubrid server stop statsceb                                              # 통계를 만든 뒤에는 서버를 다시 띄운다
```

## 4. 질의 실행

```bash
cubrid server start statsceb
csql -u dba -i cubrid/stats_ceb/queries/q001.sql statsceb
```

**결과가 맞는지 한꺼번에 확인**

```bash
python3 cubrid/stats_ceb/check.py statsceb 300
```

146개를 한 번씩 돌려 정답과 비교합니다. 두 번째 인자는 질의 하나의 제한 시간(초)입니다.

| 판정 | 뜻 |
|---|---|
| `OK` | 정답과 같음 |
| `WRONG` | 결과가 다름. 엔진의 오답일 수 있습니다 |
| `ERROR` | 질의가 실패함 |
| `TIMEOUT` | 제한 시간을 넘김. 결과가 100억 행이 넘는 `q058`, `q120`, `q122` 등은 오래 걸리는 것이 정상입니다 |

**실행 계획과 추정 행 수 보기**: `card` 가 옵티마이저가 짐작한 행 수입니다. 마지막 `card` 를 `truth.tsv` 의 정답과 비교하면 추정이 얼마나 틀렸는지 알 수 있습니다.

```bash
(echo "SET OPTIMIZATION LEVEL 514;"; cat cubrid/stats_ceb/queries/q001.sql) > plan.sql
csql -u dba -i plan.sql statsceb
```

**실제로 읽은 행 수와 시간 보기**

```bash
(echo "SET TRACE ON;"; cat cubrid/stats_ceb/queries/q001.sql; echo "SHOW TRACE;") > trace.sql
csql -u dba -i trace.sql statsceb
```

## 5. 시간을 잴 때

- 데이터가 모두 메모리에 올라가게 `data_buffer_size` 를 2G 이상으로 둡니다. DB 가 약 1.2GB 입니다.
- 질의마다 한 번은 버리고(예열), 그 뒤 3번 이상 재서 중앙값을 씁니다.
- 두 빌드나 두 설정을 비교할 때는 번갈아 재고, 순서를 바꿔 한 번 더 잽니다.
- 통계를 다시 만들었으면 서버를 다시 띄웁니다. 그러지 않으면 플랜 캐시에 남은 예전 계획이 쓰일 수 있습니다.
- 병렬 수(`parallelism`)와 메모리 설정을 결과와 함께 적어 둡니다.

## 6. 원본과 다른 점

| 자리 | 원본 | CUBRID 판 |
|---|---|---|
| 스키마 | `SERIAL PRIMARY KEY` | `INT`. 적재한 뒤 `PRIMARY KEY` 추가 |
| 스키마 | `TIMESTAMP` | `DATETIME` |
| 스키마·질의 | 열 이름 `Date`, `Count` | `[Date]`, `[Count]` (CUBRID 의 예약어) |
| 질의 | `'…'::timestamp` | `datetime'…'` |

질의의 조건과 조인은 그대로입니다. 질의 번호는 `workloads/stats_CEB/stats_CEB.sql` 의 줄 번호입니다. 원본에 외래 키가 없어 CUBRID 판에도 없습니다.

## 7. 자주 겪는 문제

| 증상 | 할 일 |
|---|---|
| `createdb` 가 `already exists` 로 실패 | 같은 이름의 DB 나 볼륨이 남아 있습니다. `cubrid deletedb statsceb` 로 지우거나 다른 이름을 씁니다 |
| 적재 중 서버에 접속할 수 없다는 오류 | `loaddb -S` 는 서버가 내려가 있어야 합니다. `cubrid server stop statsceb` 뒤 다시 합니다 |
| `UPDATE STATISTICS … BUCKETS` 가 문법 오류 | 이 문법이 없는 버전입니다. `UPDATE STATISTICS ON <테이블> WITH FULLSCAN` 으로 바꿉니다 |
| `csql` 을 끊었는데 서버가 계속 바쁨 | 질의가 서버에서 계속 돌고 있습니다. `cubrid killtran --kill-program-name csql statsceb` 로 끊습니다 |

## 8. 원본의 나머지 자료

| 자리 | 내용 |
|---|---|
| `datasets/stats_simplified/` | 원본 CSV. 문자열 열을 뺀 판입니다 |
| `workloads/stats_CEB/stats_CEB.sql` | 원본 질의. `정답 행 수||질의` 형식입니다 |
| `workloads/stats_CEB/sub_plan_queries/` | 옵티마이저가 계획을 고르며 추정하는 부분 질의와, 여러 추정 기법이 낸 값. 끝에 정답 행 수가 있습니다 |
| `benchmark.patch`, `dockerfile/` | PostgreSQL 13.1 에 외부 추정값을 넣기 위한 패치와 실행 환경 |

## 인용

> Y. Han, Z. Wu, P. Wu, R. Zhu, J. Yang, L. W. Tan, K. Zeng, G. Cong, Y. Qin, A. Pfadler, Z. Qian, J. Zhou, J. Li, B. Cui, "Cardinality Estimation in DBMS: A Comprehensive Benchmark Evaluation", PVLDB 15(4), 2021.

벤치마크의 데이터와 질의는 원저자의 것입니다. 원본 저장소: <https://github.com/Nathaniel-Han/End-to-End-CardEst-Benchmark>
