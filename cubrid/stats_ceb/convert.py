#!/usr/bin/env python3
"""이 디렉터리의 CUBRID 용 파일을 원본에서 다시 만든다.
  data/<테이블>.load.gz  ← datasets/stats_simplified/<테이블>.csv   (loaddb -t 형식)
  queries/qNNN.sql       ← workloads/stats_CEB/stats_CEB.sql        (한 파일에 한 문장, 원본의 줄 순서)
  queries/truth.tsv      ← 같은 파일에 적힌 질의별 정답 행 수
질의에서 바뀌는 것은 둘뿐이다: '...'::timestamp → datetime'...', 예약어 열 b.Date 와 t.Count → [ ]."""
import csv, gzip, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
TIME = re.compile(r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$')


def cell(v):
    return 'NULL' if v == '' else "'%s'" % v if TIME.match(v) else str(int(v))


for table in 'users posts postLinks postHistory comments votes badges tags'.split():
    rows = 0
    out = gzip.GzipFile('%s/data/%s.load.gz' % (HERE, table), 'wb', 9, mtime=0)
    with open('%s/datasets/stats_simplified/%s.csv' % (ROOT, table), newline='') as f:
        reader = csv.reader(f)
        width = len(next(reader))
        for row in reader:
            assert len(row) == width, (table, row)
            out.write((' '.join(map(cell, row)) + '\n').encode())
            rows += 1
    out.close()
    print(table, rows)

with open(HERE + '/queries/truth.tsv', 'w') as truth:
    for i, line in enumerate(open(ROOT + '/workloads/stats_CEB/stats_CEB.sql'), 1):
        count, sql = line.rstrip('\n').split('||', 1)
        sql = re.sub(r"('[^']*')::timestamp", r'datetime\1', sql)
        sql = re.sub(r'\bt\.Count\b', 't.[Count]', re.sub(r'\bb\.Date\b', 'b.[Date]', sql))
        assert '::' not in sql
        with open('%s/queries/q%03d.sql' % (HERE, i), 'w') as f:
            f.write(sql + '\n')
        truth.write('q%03d\t%d\n' % (i, int(count)))
print('queries', i)
