"""Run one matrix shard from the repository root."""
import csv
import hashlib
import itertools
import re
import shutil
import subprocess
import sys
from pathlib import Path

name, test, hw, sw, opt, iws = sys.argv[1:]
out = Path('results')
out.mkdir(exist_ok=True)
revision = Path("target/.git/lab-revision").read_text().strip()
(out / 'revision').write_text(revision + '\n')
if test in ("probe", "boundary"):
    sys.exit(subprocess.call([shutil.which('bash'), 'research/probe/run.sh', 'target', out, test]))

vectors = test in ('vectors', 'packed')
if test == 'grid':
    cases = itertools.product(('coremark', 'dhrystone'), [iws], range(4))
elif test == 'micro':
    cases = itertools.product([test], range(4), range(4))
else:
    cases = [(app, 0, 0) for app in test.split("+")]
failed = False
with (out / 'measure.csv').open('w', newline='') as stream:
    writer = csv.writer(stream, lineterminator='\n')
    writer.writerow('id revision program opt hw sw iws dws bytes sha256 cycles fetch data exit'.split())
    for app, iw, dw in cases:
        folder = Path('images') / (Path(app) if vectors else Path(opt) / sw / app)
        binary = (folder / 'firmware.bin').read_bytes()
        digest = hashlib.sha256(binary).hexdigest()
        log = out / f'{app}-{iw}-{dw}.log'
        cmd = [shutil.which('bash'), 'research/memory/run.sh', 'target', 'lib', folder / 'firmware.hex', hw, str(iw), str(dw), '150000000']
        with log.open('w') as f:
            rc = subprocess.call(cmd, stdout=f, stderr=subprocess.STDOUT)
        text = log.read_text(errors='replace')
        result = re.findall(r'RESULT exit=(\S+)', text)
        marker = 'RESULT exit=0' if vectors else 'MEASURE'
        metrics = re.findall(marker + r' cycles=(\d+) fetch=(\d+) data=(\d+)', text)
        ok = rc == 0 and result == ['0'] and len(metrics) == 1
        if not ok:
            print(text[-2500:])
            failed = True
        status = (result or ["missing"])[-1] if result != ["0"] else "invalid"
        row = [name, revision, app, opt, hw, sw, iw, dw, len(binary), digest,
               *(metrics[0] if ok else ['', '', '']), '0' if ok else status]
        print(*row, flush=True)
        writer.writerow(row)
        stream.flush()
sys.exit(int(failed))
