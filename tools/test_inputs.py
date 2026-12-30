#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Simulate the host keyboard input of both boards
(sim/pc1640_key_events_tb.sv): the two Ctrl and the two Alt keys of a PC
keyboard on the one Ctrl and one Alt of the Amstrad keyboard, and the release
of the held keys when the menu opens. Functional simulation only: no timing,
no board."""
import argparse,json,os,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BENCHES=[('mister',['boards/mister/source/pc1640_mister_key_events.sv'],['-GSIDI=0']),
         ('sidi',['rtl/pc1640_mist_inputs.sv'],['-GSIDI=1'])]

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',required=True,type=Path)
    ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    a=ap.parse_args();out=a.output.resolve()
    if out.exists() or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    out.mkdir(parents=True);env=dict(os.environ);env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    env['VERILATOR_ROOT']=(a.verilator/'share/verilator').as_posix();top='pc1640_key_events_tb';results=[]
    for name,files,extra in BENCHES:
        d=out/name;d.mkdir();entry={'board':name,'steps':[]}
        steps=[('compile',[a.verilator/'bin/verilator_bin.exe','--binary','--timing','--assert','-Wno-fatal','-j','4','--top-module',top,*extra,
                 '--Mdir','obj_dir','-CFLAGS','-std=c++20 -D_GLIBCXX_USE_CXX11_ABI=0',*[ROOT/f for f in files],ROOT/'sim/pc1640_key_events_tb.sv']),
               ('run',[d/'obj_dir'/('V'+top+'.exe')])]
        for step,cmd in steps:
            with(d/(step+'.log')).open('wb')as f:r=subprocess.run(list(map(str,cmd)),cwd=d,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=600)
            entry['steps'].append({'name':step,'exit_code':r.returncode});print(name,step,r.returncode,flush=True)
            if r.returncode:break
        lines=[l for l in (d/'run.log').read_text().splitlines() if l.startswith('{')] if len(entry['steps'])==2 else []
        entry['observed']=json.loads(lines[-1]) if lines else {'passed':False}
        entry['passed']=all(s['exit_code']==0 for s in entry['steps']) and bool(entry['observed'].get('passed'));results.append(entry)
    passed=all(e['passed'] for e in results)
    (out/'result.json').write_text(json.dumps({'suite':'inputs','passed':passed,'benches':results,'physical_tested':False},indent=2)+'\n')
    return int(not passed)

if __name__=='__main__':raise SystemExit(main())
