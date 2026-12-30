#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Read the 1,024 I/O ports on the whole simulated machine.

sim/port_sweep.asm reads every port and writes to those without a device; the
bench checks that it ends, that no port raises the fault of the machine and what
port 64h gives. No ROM image is needed. Functional simulation only.

Usage: python tools/test_port_sweep.py --output build/<new> --verilator <dir>
"""
import argparse,json,os,shutil,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def main():
    ap=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--output',required=True,type=Path);ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    a=ap.parse_args();out=a.output.resolve()
    if out.exists() or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    env=dict(os.environ,VERILATOR_ROOT=(a.verilator/'share/verilator').as_posix())
    if os.name=='nt':env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    nasm=shutil.which('nasm',path=env['PATH'])
    if not nasm:ap.error('NASM is required to assemble the test ROM')
    exe='.exe' if os.name=='nt' else '';out.mkdir(parents=True);env.update(TEMP=str(out),TMP=str(out))
    abi=' -D_GLIBCXX_USE_CXX11_ABI=0' if os.name=='nt' else ''
    skip={'pc1640_sidi_pc_top.sv','pc1640_sidi_pll.sv','pc1640_output_clock.sv'};files=[]
    for i in json.loads((ROOT/'config/build-inputs.json').read_text())['boards']['sidi']['inputs']:
        source=ROOT/i['source']
        if source.suffix=='.hex':shutil.copyfile(source,out/source.name)
        elif source.suffix in ('.sv','.v') and not i['source'].startswith('boards/mister/sys/') and source.name not in skip:files.append(source)
    (out/'build_id.v').write_text('`define BUILD_DATE "000000"\n')
    top='pc1640_platform_lab';arguments=[out/'port_sweep.bin']
    files+=[ROOT/'sim/sdram_command_model.sv',ROOT/'sim/pc1640_sdram_stream_model.sv',ROOT/'sim/pc1640_platform_lab.sv',ROOT/'sim/port_sweep_test.cpp']
    options=['--cc','--exe','--timing','-GFONT_CACHE=1','-I'+str(out),'-I'+str(ROOT/'rtl'),'-I'+str(ROOT/'sim'),'-CFLAGS','-std=c++20 -DVL_TIME_CONTEXT -I'+(ROOT/'sim').as_posix()+abi]
    commands=[('assemble',[nasm,'-f','bin','-o',out/'port_sweep.bin',ROOT/'sim/port_sweep.asm']),
      ('compile',[a.verilator/('bin/verilator_bin'+exe),*options,'--timescale','1ns/1ps','-Wno-fatal','-Wno-PROCASSWIRE','-O3','--build','-j','4','--top-module',top,'--Mdir','obj_dir',*files]),
      ('run',[out/'obj_dir'/('V'+top+exe),*arguments])]
    code=0
    for name,cmd in commands:
        with (out/(name+'.log')).open('wb') as f:code=subprocess.run(list(map(str,cmd)),cwd=out,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=3600).returncode
        print(name,code,flush=True)
        if code:break
    result=(out/'run.log').read_text().splitlines() if (out/'run.log').exists() else []
    passed=code==0 and 'PASS' in result
    print('\n'.join(x for x in result if 'readmem' not in x));(out/'result.json').write_text(json.dumps({'passed':passed,'output':result,'physical_tested':False},indent=2)+'\n')
    return int(not passed)

if __name__=='__main__':raise SystemExit(main())
