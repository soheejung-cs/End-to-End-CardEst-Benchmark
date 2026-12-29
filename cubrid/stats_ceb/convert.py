#!/usr/bin/env python3
"""Make the CUBRID files of this directory again from the files of the repository:
  data/<table>.load.gz  from datasets/stats_simplified/<table>.csv   (loaddb -t format)
  queries/qNNN.sql      from workloads/stats_CEB/stats_CEB.sql       (one statement a file, in the order of the workload)
  queries/truth.tsv     the true cardinality the workload gives for each query
Only two things change in a query: '...'::timestamp becomes datetime'...', and the reserved words b.Date and t.Count are quoted."""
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
