#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Check palim_ioc02 against the BIOS use of the part (docs/ioc02.md).

    python tools/test_ioc02.py --iverilog <exe> --vvp <exe> --output <new dir> [--reference <file>]

Runs tests/ioc02_tb.sv on the module (it must pass), then on mutants of the
module (each must fail). With --reference, the source of a module with the
same behaviour and the access/done bus of pcs386sx_ioc02, the bench also
runs both side by side on random accesses (+define+REFERENCE). report.json in
--output records every run. Functional simulation only.
"""
import argparse
import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE = 'rtl/palim_ioc02.sv'
BENCH = 'tests/ioc02_tb.sv'
# name: (text in the module, replacement)
MUTANTS = {
    'no bit 5 inversion': ("data ^ 8'h20;", "data;"),
    'latch always open': ("control[4:3] == 2'b11;", "1'b1;"),
    'latch open with bit 4': ("control[4:3] == 2'b11;", "control[4];"),
    'latch open with bit 3': ("control[4:3] == 2'b11;", "control[3];"),
    'latch open only with 1Eh': ("control[4:3] == 2'b11;", "control == 8'h1e;"),
    'latch read only while open': ("assign d_oe  = ior && (sel_control || sel_data);",
                                   "assign d_oe  = ior && (sel_control || sel_data && data_open);"),
    'control keeps bits 4-0': ("if (sel_control) control <= d_in;", "if (sel_control) control <= {3'b000, d_in[4:0]};"),
    'latch keeps bits 5-0': ("if (sel_data && data_open) data <= d_in;",
                             "if (sel_data && data_open) data <= {2'b00, d_in[5:0]};"),
    'A0 not decoded': ("wire sel_control = cs && a == 3'd0;", "wire sel_control = cs && a[2:1] == 2'd0;"),
    '6Ch read answered': ("assign d_oe  = ior && (sel_control || sel_data);",
                          "assign d_oe  = ior && (sel_control || sel_data || sel_6c);"),
    '6Ch write ignored': ("if (sel_6c) reg_6c <= d_in;", ";"),
    '6Ch write only while open': ("if (sel_6c) reg_6c <= d_in;", "if (sel_6c && data_open) reg_6c <= d_in;"),
    '6Ch write not claimed': ("(sel_control || sel_data || sel_6c));", "(sel_control || sel_data));"),
    'latch resets to 24h': ("data    <= 8'h00;", "data    <= 8'h24;"),
    'control resets to 04h': ("control <= 8'h00;", "control <= 8'h04;"),
}


def run(a, out, name, sources, defines=()):
    env = dict(os.environ)
    # vvp loads its modules and run-time libraries from its own directory.
    env['PATH'] = os.pathsep.join([str(Path(a.vvp).resolve().parent), env['PATH']])
    folder = out / name
    folder.mkdir(parents=True)
    image = folder / 'sim.vvp'
    cmd = [str(a.iverilog), '-g2012', '-s', 'ioc02_tb', '-o', str(image), *defines, *map(str, sources)]
    build = subprocess.run(cmd, capture_output=True, text=True, env=env)
    (folder / 'compile.log').write_text(build.stdout + build.stderr, encoding='utf-8')
    if build.returncode:
        return {'compiled': False, 'passed': False, 'log': (build.stdout + build.stderr)[-1500:]}
    done = subprocess.run([str(a.vvp), '-n', str(image)], capture_output=True, text=True, timeout=1800, env=env)
    (folder / 'run.log').write_text(done.stdout + done.stderr, encoding='utf-8')
    lines = [l for l in done.stdout.splitlines() if l.startswith(('PASS', 'FAIL'))]
    return {'compiled': True, 'exit': done.returncode, 'lines': lines[:5] + lines[-1:] if len(lines) > 6 else lines,
            'passed': done.returncode == 0 and bool(lines) and lines[-1].startswith('PASS ioc02')}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for n in ['iverilog', 'vvp', 'output']:
        p.add_argument('--' + n, type=Path, required=True)
    p.add_argument('--reference', type=Path)
    a = p.parse_args()
    out = a.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    source = (ROOT / MODULE).read_text(encoding='utf-8')
    bench = ROOT / BENCH
    result = {'current': run(a, out, 'current', [ROOT / MODULE, bench])}
    if a.reference:
        result['reference'] = {'file': a.reference.name}
        result['reference'].update(run(a, out, 'reference', [ROOT / MODULE, a.reference.resolve(), bench],
                                       ['-DREFERENCE']))
    result['mutants'] = {}
    for name, (old, new) in MUTANTS.items():
        assert source.count(old) == 1, name
        mutant = out / (re.sub(r'\W+', '_', name) + '.sv')
        mutant.write_text(source.replace(old, new), encoding='utf-8')
        r = run(a, out, 'mutant-' + mutant.stem, [mutant, bench])
        result['mutants'][name] = {'rejected': r['compiled'] and not r['passed'], 'lines': r.get('lines')}
    ok = (result['current']['passed'] and (not a.reference or result['reference']['passed'])
          and all(m['rejected'] for m in result['mutants'].values()))
    result['status'] = 'pass' if ok else 'fail'
    (out / 'report.json').write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8')
    if not ok:
        print(json.dumps(result, indent=1))
        raise SystemExit(1)
    checks = re.search(r'(\d+) control checks', result['current']['lines'][-1]).group(1)
    extra = ''
    if a.reference:
        extra = ', ' + re.search(r'(\d+) control checks', result['reference']['lines'][-1]).group(1) + \
                ' checks with the reference side by side'
    print(f'PASS IOC02: {checks} checks on the module{extra}; {len(MUTANTS)} mutants rejected')


if __name__ == '__main__':
    main()
