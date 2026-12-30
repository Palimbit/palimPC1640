#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Run the short video benches with Verilator: the TV presentation of the
frame converter (one pixel per clock as on the SiDi, one per four clocks as
on MiSTer), its 800x600 raster while the guest changes mode, the MiSTer native raster queue, the colours of each monitor, and
the order between video memory writes and scan reads in the SDRAM controller of
each board, with a command-level SDRAM model. Simulation only."""
import argparse,json,os,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
MEMORY=['rtl/pc1640_sdram_output_bus.sv','rtl/pc1640_sdram_stream.sv','rtl/pc1640_sdram_stream_bridge.sv','sim/pc1640_sdram_stream_model.sv','sim/pc1640_memory_order_tb.sv']
OUTPUT=['rtl/'+n+'.sv' for n in ('pc1640_output','pc1640_output_capture','pc1640_capture_blocks','pc1640_output_timing','pc1640_output_reader','pc1640_output_line_ram','pc1640_output_osd','pc1640_monitor_colour')]
BENCHES=[('reader-divide1','pc1640_output_reader_tb',['rtl/pc1640_output_timing.sv','rtl/pc1640_output_reader.sv','rtl/pc1640_output_line_ram.sv','sim/pc1640_output_reader_tb.sv'],['-GDIVIDE=1']),
         ('reader-divide4','pc1640_output_reader_tb',['rtl/pc1640_output_timing.sv','rtl/pc1640_output_reader.sv','rtl/pc1640_output_line_ram.sv','sim/pc1640_output_reader_tb.sv'],['-GDIVIDE=4']),
         ('output-vga','pc1640_output_vga_tb',[*OUTPUT,'sim/pc1640_output_vga_tb.sv'],[]),
         *[(f'output-load-{n}-{v}','pc1640_output_load_tb',[*OUTPUT,*MEMORY[:4],'sim/pc1640_output_load_tb.sv'],[f'-GMODE={m}',f'-GVIDEO={v}']) for m,n in enumerate(('off','tv','vga')) for v in (0,4,16)],
         ('memory-order-sidi','pc1640_memory_order_tb',MEMORY,['-GMEMORY96=1']),
         ('memory-order-mister','pc1640_memory_order_tb',MEMORY,['-GMEMORY96=0']),
         ('mister-video-rate','pc1640_mister_video_rate_tb',['boards/mister/source/pc1640_mister_video_rate.sv','sim/pc1640_mister_video_rate_tb.sv'],[]),
         ('mister-cross','pc1640_mister_video_cross_tb',['boards/mister/source/pc1640_mister_video_cross.sv','sim/pc1640_mister_video_cross_tb.sv'],[]),
         ('monitor-colour','pc1640_monitor_colour_tb',['rtl/pc1640_monitor_colour.sv','sim/pc1640_monitor_colour_tb.sv'],[])]

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',required=True,type=Path)
    ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    a=ap.parse_args();out=a.output.resolve()
    if out.exists()or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    out.mkdir(parents=True);env=dict(os.environ);env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    env['VERILATOR_ROOT']=(a.verilator/'share/verilator').as_posix();results=[]
    for name,top,files,extra in BENCHES:
        d=out/name;d.mkdir()
        steps=[('compile',[a.verilator/'bin/verilator_bin.exe','--assert','-Wno-fatal','--Mdir','obj_dir','--binary','--timing','-j','4','-O2',
                          '-CFLAGS','-std=c++20 -D_GLIBCXX_USE_CXX11_ABI=0 -DVL_TIME_CONTEXT','--top-module',top,*extra,*[ROOT/f for f in files]]),
               ('run',[d/'obj_dir'/('V'+top+'.exe')])];entry={'bench':name,'steps':[]}
        for step,cmd in steps:
            with(d/(step+'.log')).open('wb')as f:r=subprocess.run(list(map(str,cmd)),cwd=d,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=1800)
            entry['steps'].append({'name':step,'exit_code':r.returncode});print(name,step,r.returncode,flush=True)
            if r.returncode:break
        entry['passed']=all(s['exit_code']==0 for s in entry['steps']) and len(entry['steps'])==2
        results.append(entry)
    passed=all(e['passed'] for e in results)
    (out/'result.json').write_text(json.dumps({'suite':'video','passed':passed,'benches':results,'physical_tested':False},indent=2)+'\n')
    return int(not passed)

if __name__=='__main__':raise SystemExit(main())
