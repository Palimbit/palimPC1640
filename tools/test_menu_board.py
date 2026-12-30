#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Simulate pc1640_menu_board (sim/pc1640_menu_board_tb.sv): the Drive B
setting to the floppy controller's no_drive[1] and b_40_cylinders, taken at
reset; and pc1640_ndp_option, the MiSTer 8087 option, which restarts the PC
when it changes. Functional simulation only: no timing, no board."""
import argparse,json,os,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',required=True,type=Path)
    ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    a=ap.parse_args();out=a.output.resolve()
    if out.exists() or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    out.mkdir(parents=True);env=dict(os.environ);env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    env['VERILATOR_ROOT']=(a.verilator/'share/verilator').as_posix();top='pc1640_menu_board_tb'
    commands=[('compile',[a.verilator/'bin/verilator_bin.exe','--binary','--timing','--assert','-Wno-fatal','-j','4','--top-module',top,
        '--Mdir','obj_dir','-CFLAGS','-std=c++20 -D_GLIBCXX_USE_CXX11_ABI=0',ROOT/'rtl/pc1640_menu_board.sv',ROOT/'rtl/pc1640_ndp_option.sv',ROOT/'sim/pc1640_menu_board_tb.sv']),
        ('run',[out/'obj_dir'/('V'+top+'.exe')])];steps=[]
    for name,cmd in commands:
        with(out/(name+'.log')).open('wb')as f:r=subprocess.run(list(map(str,cmd)),cwd=out,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=600)
        steps.append({'name':name,'exit_code':r.returncode});print(name,r.returncode,flush=True)
        if r.returncode:raise SystemExit(r.returncode)
    lines=[l for l in (out/'run.log').read_text().splitlines() if l.startswith('{')]
    observed=json.loads(lines[-1]) if lines else {'passed':False}
    record={'passed':bool(observed.get('passed')),'observed':observed,'steps':steps,'timing_or_board_tested':False}
    (out/'result.json').write_text(json.dumps(record,indent=2)+'\n');print(json.dumps(record))
    if not record['passed']:raise SystemExit(1)

if __name__=='__main__':main()
