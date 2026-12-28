import csv
import json
import sys
from collections import defaultdict
from pathlib import Path

root = Path('data')
plan = json.loads((root / 'plan.json').read_text())
refs = plan['refs']
tables = defaultdict(list)
missing = []
for key, job in plan['jobs'].items():
    folder = root / key
    if not (folder / 'complete').exists():
        missing.append(' '.join([','.join(job['names']), job['test'], job['mode'], job['opt'], job['iws']]))
        continue
    for path in sorted(folder.glob('*.csv')):
        with path.open() as f:
            rows = list(csv.DictReader(f))
        for name in job['names']:
            for row in rows:
                record = dict(id=name, revision=refs[name])
                if path.stem == 'cells':
                    record.update(hw_zcmp=job['mode'], target=job['test'])
                record.update(row, revision=refs[name])
                tables[path.stem].append(record)

out = Path('report')
out.mkdir(exist_ok=True)
for table, rows in tables.items():
    with (out / f'{table}.csv').open('w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=rows[0], lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)

pending = len(plan['pending'])
print(f"{len(plan['jobs']) - pending} cached, {pending - len(missing)} measured, {len(missing)} missing.\n")
if missing:
    print('**Missing measurements:**', '; '.join(missing), '\n')
print(' | '.join(f'`{k}` {v[:9]}' for k, v in refs.items()))


def summary(title, rows, fields, metrics):
    if not rows:
        return
    print(f'\n### {title}\n')
    print('| Revision |', ' | '.join(fields + metrics), '|')
    print('|---|' + '---|' * len(fields) + '---:|' * len(metrics))
    base = {tuple(r[k] for k in fields): r for r in rows if r['id'] == 'base'}
    for r in sorted(rows, key=lambda x: (x['id'] not in ('head', 'base'), x['id'])):
        values = tuple(r[k] for k in fields)
        reference = base.get(values)
        line = [r['id'], *values]
        for k in metrics:
            value = r[k]
            if reference and r['id'] == 'head' and value and reference[k] and float(reference[k]):
                value += f" ({100 * (float(value) / float(reference[k]) - 1):+.2f}%)"
            line.append(value)
        print('|', ' | '.join(line), '|')


print('\nHead deltas compare matching base configurations. Full sweeps and firmware hashes: `benchmarks` artifact.')
summary('CPU, zero wait states', [r for r in tables['measure'] if r['iws'] == r['dws'] == '0'],
        ['program', 'opt', 'hw', 'sw'], ['cycles', 'fetch', 'data', 'bytes'])
summary('XBUS, latency 3, second pass', [r for r in tables['cache'] if r['latency'] == '3' and r['pass'] == '2'],
        ['cache', 'hw', 'sw'], ['cycles', 'xbus_i', 'xbus_d'])
summary('Firmware', tables['size'], ['program', 'opt', 'isa'], ['text', 'rodata', 'image_bytes'])
summary('FPGA', tables['synth'], ['target', 'hw_zcmp'], ['logic_luts', 'ff', 'median_mhz'])
sys.exit(int(bool(missing)))
