import hashlib
import json
import os
import re
import subprocess
import sys
from functools import cache
from pathlib import Path

bench = Path('.github/benchmarks')
plan = Path('data/plan.json')


def git(*args, **kwargs):
    return subprocess.check_output(['git', *args], **kwargs).decode().strip()


def revisions(profile):
    refs = json.loads((bench / 'revisions.json').read_text())
    base = os.getenv('BASE')
    if not base or base == '0' * 40:
        base = git('ls-remote', 'origin', 'HEAD').split()[0]
    refs.update(base=base, head=os.environ['HEAD'])
    if not all(re.fullmatch('[a-zA-Z0-9_-]+', name) for name in refs):
        sys.exit('Invalid revision name')
    commits = {v for v in refs.values() if isinstance(v, str)}
    if not all(re.fullmatch('[a-f0-9]{40}', sha) for sha in commits):
        sys.exit('Expected full commit SHAs')
    missing = [sha for sha in commits if subprocess.call(['git', 'cat-file', '-e', sha])]
    if missing:
        git('fetch', '-q', '--no-tags', '--depth=1', '--no-recurse-submodules', 'origin', *missing)
    trees = {}
    for name, spec in refs.items():
        hw, selected = None, profile
        if isinstance(spec, str):
            sha = spec
        else:
            if spec.get('only') and spec['only'] not in profile:
                continue
            if 'only' in spec:
                selected = [spec['only']]
            env = dict(os.environ, GIT_INDEX_FILE=str(Path('bench.index').resolve()))
            git('read-tree', trees[spec['from']], env=env)
            git('apply', '--cached', bench / spec['patch'], env=env)
            sha = git('write-tree', env=env)
            if sha != spec['tree']:
                sys.exit(f'{name}: unexpected tree {sha}')
            hw = spec.get('hw')
        trees[name] = sha
        cpu = git('show', f'{sha}:rtl/core/neorv32_cpu.vhd')
        modes = ('00', '10', '11') if re.search(r'^\s*RISCV_ISA_Zcmp\s*:', cpu, re.I | re.M) else ('00',)
        yield name, sha, selected, [m for m in modes if hw is None or m[0] == hw]


@cache
def dependencies(kind, program):
    # Hash the harness from this checkout, independently of the target revision.
    paths = [bench / kind] if kind != 'size' else [bench / 'examples.sh']
    if kind != 'synth':
        paths.append(bench / 'toolchain.sh')
    if kind in ('memory', 'cache'):
        paths += [bench / p for p in ('images.sh', 'build.sh', 'start.S', 'runtime.c', 'bench.h')]
        paths += ['sw/common/neorv32.ld', bench / program]
        if program == 'coremark':
            paths.append('sw/example/coremark/coremark')
    tools = {'synth': 'CAD', 'cache': 'GHDL'}
    version = os.environ[tools[kind]] if kind in tools else ''
    files = git('ls-tree', 'HEAD', '--', *paths).splitlines()
    if len(files) != len(paths):
        sys.exit(f'Missing input: {paths}')
    return files, version


@cache
def embench():
    return subprocess.check_output(['bash', bench / 'embench/build.sh', '--list'], text=True).split()


def cases(profiles, modes):
    if 'size' in profiles:
        for opt in ('Os', 'O3'):
            yield 'size', 'examples', '-', opt, '-', 8
    for hw in sorted({mode[0] for mode in modes}):
        if 'synth' in profiles:
            for chip in ('xc7', 'ecp5'):
                yield 'synth', chip, hw, '-', '-', 1
    for mode in modes:
        if 'cache' in profiles:
            yield 'cache', 'cache', mode, 'Os', '-', 18
        if 'smoke' in profiles:
            for app in ('micro', 'coremark', 'dhrystone'):
                yield 'memory', app, mode, 'Os', '-', 16 if app == 'micro' else 1
        if 'grid' in profiles:
            for opt in ('Os', 'O3'):
                for iws in ('01', '23'):
                    yield 'memory', 'coremark', mode, opt, iws, 8
                yield 'memory', 'dhrystone', mode, opt, '0123', 16
        for opt in ('Os', 'O3'):
            if f'embench-{opt}' in profiles:
                apps = embench()
                for i in range(0, len(apps), 2):
                    group = apps[i:i+2]
                    yield 'memory', '+'.join(group), mode, opt, '-', len(group)


def prepare(profile):
    profiles = ['smoke', 'cache', 'size', 'synth'] if profile == 'overview' else [profile]
    jobs, refs = {}, {}
    for name, sha, selected, modes in revisions(profiles):
        refs[name] = sha
        sources = {part: git('rev-parse', f'{sha}:{part}') for part in ('rtl', 'sim', 'sw')}
        for kind, test, mode, opt, iws, rows in cases(selected, modes):
            inputs = [sources['sw' if kind == 'size' else 'rtl']]
            if kind == 'cache':
                inputs.append(sources['sim'])
            program = 'micro.S' if test in ('micro', 'cache') else test
            deps = dependencies(kind, 'embench' if profile.startswith('embench-') else program)
            identity = (kind, test, mode, opt, iws, rows, inputs, deps)
            key = 'bench-' + hashlib.sha256(json.dumps(identity).encode()).hexdigest()
            job = jobs.setdefault(key, dict(kind=kind, test=test, mode=mode, opt=opt, iws=iws, rows=rows, names=[]))
            job['names'].append(name)
    if not jobs:
        sys.exit('Empty benchmark plan')
    plan.parent.mkdir(exist_ok=True)
    plan.write_text(json.dumps(dict(refs=refs, jobs=jobs)))


def schedule():
    data = json.loads(plan.read_text())
    matrix, firmware, archives = [], set(), set()
    for key, job in data['jobs'].items():
        if (plan.parent / key / 'complete').is_file():
            continue
        kind = job['kind']
        name = job['names'][0]
        matrix.append(dict(key=key, name=name, sha=data['refs'][name], **job))
        archives.add(name)
        if kind in ('memory', 'cache'):
            for app in job['test'].split('+'):
                firmware.add(f"{app} {job['opt']} {job['mode'][1]}\n")
    if len(matrix) > 256:
        sys.exit(f'Matrix exceeds 256 jobs: {len(matrix)}')
    if archives:
        Path('inputs/targets').mkdir(parents=True)
        for name in archives:
            git('archive', '-o', f'inputs/targets/{name}.tar.gz', data['refs'][name], 'rtl', 'sim', 'sw')
    Path('firmware.txt').write_text(''.join(sorted(firmware)))
    data['pending'] = [j['key'] for j in matrix]
    plan.write_text(json.dumps(data))
    print(f"{len(data['jobs']) - len(matrix)} cached, {len(matrix)} scheduled, {len(firmware)} firmware images")
    with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
        print(f'firmware={len(firmware)}', file=output)
        print('matrix=' + json.dumps(matrix, separators=(',', ':')), file=output)


if __name__ == '__main__':
    if len(sys.argv) > 1:
        prepare(sys.argv[1])
    else:
        schedule()
