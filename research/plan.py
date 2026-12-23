"""Shard independent simulations; a failed case never cancels its peers."""
import json
import shutil
import subprocess
import sys
from pathlib import Path

profile = sys.argv[1]
revisions = json.loads(Path('research/revisions.json').read_text())
programs = subprocess.check_output([shutil.which('bash'), 'research/embench/build.sh', '--list'], text=True).split()
plans = []
for name, rev in revisions.items():
    def add(test, hw=0, sw=0, opt='Os', iws=0):
        plans.append(dict(id=name, sha=rev['sha'], test=test, hw=hw, sw=sw, opt=opt, iws=iws))

    if profile == 'smoke':
        add('probe', int(rev['zcmp']))
        if rev['zcmp']:
            add('vectors', 1)
            add('packed', 1)
            add("boundary", 1)
    for hw, sw in ([(0, 0), (1, 0), (1, 1)] if rev['zcmp'] else [(0, 0)]):
        if profile == 'smoke':
            add('micro', hw, sw)
            add('coremark', hw, sw)
            add('dhrystone', hw, sw)
        elif profile == 'grid':
            for opt in ('Os', 'O3'):
                for iws in range(4):
                    add('grid', hw, sw, opt, iws)
        elif profile in ('embench-Os', 'embench-O3'):
            for n in range(0, len(programs), 2):
                add("+".join(programs[n:n+2]), hw, sw, profile.split("-")[1])
if not 0 < len(plans) <= 256:
    sys.exit(f'Invalid matrix size: {len(plans)}')
print(json.dumps(plans, separators=(',', ':')))
