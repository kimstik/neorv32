"""Count technology primitives; only nextpnr provides routed timing."""
import csv
import json
import sys
from collections import Counter
from pathlib import Path

out, revision, hw, target = sys.argv[1:]
out = Path(out)
cpu = json.loads((out / 'mapped.json').read_bytes())['modules']['neorv32_cpu']
for bus in ('ibus_req_o', 'dbus_req_o'):
    # Yosys JSON encodes wires as integers and constants as strings.
    if not any(isinstance(bit, int) for name, port in cpu['ports'].items()
               if name.startswith(bus) and port['direction'] == 'output' for bit in port['bits']):
        sys.exit(f'No live CPU output on {bus}')

cells = Counter(cell['type'] for cell in cpu['cells'].values())
cells.pop("$scopeinfo", None)  # Flattening metadata, not hardware.
with (out / 'cells.csv').open('w', newline='') as f:
    writer = csv.writer(f, lineterminator='\n')
    writer.writerow(['primitive', 'count'])
    writer.writerows(sorted(cells.items()))

# Logic LUTs exclude distributed RAM, carry primitives and dedicated muxes.
comb = mhz = ''
if target == 'xc7':
    luts = sum(cells[f'LUT{i}'] for i in range(1, 7))
    ff = sum(n for kind, n in cells.items() if kind.startswith('FD'))
    carry = cells['CARRY4']
else:
    luts, ff, carry = cells['LUT4'], cells['TRELLIS_FF'], cells['CCU2C']
    route = json.loads((out / 'route.json').read_bytes())
    comb = route['utilization']['TRELLIS_COMB']['used']
    mhz = round(route['fmax']['clk_i']['achieved'], 3)
if not luts or not ff:
    sys.exit('No mapped CPU logic or registers')

writer = csv.writer(sys.stdout, lineterminator='\n')
writer.writerow(['revision', 'hw_zcmp', 'target', 'logic_luts', 'ff', 'carry_cells', 'ecp5_comb', 'routed_mhz'])
writer.writerow([revision, hw, target, luts, ff, carry, comb, mhz])
