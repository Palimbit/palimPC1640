# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the benches of the 8087 socket and of the DMA requests on RQ/GT0.

sim/pc1640_ndp_socket_tb.sv puts the 8086 and the 8087 on a zero-wait memory.
sim/pc1640_ndp_bridge_tb.sv puts them on the machine's CPU bus adapter and RAM
read cache with code read-ahead, in front of a slow memory port, so cycles
take wait states, with and without the direct READY path. In both, DMA may
take the bus only when the 8086 grants it and the 8087 has given it back.
sim/pc1640_dma_rqgt_tb.sv checks the DMA request adapter alone with the 8086:
resets of the adapter and of the CPU at every distance from a request. The
8086 and the 8087 are the components of
config/build-inputs.json for the MiSTer board. Functional simulation only: no
timing, no board, no SDRAM controller.
"""
import argparse,json,os,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',required=True,type=Path)
    ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    ap.add_argument('--trace',action='store_true',help='print every bus cycle')
    a=ap.parse_args();out=a.output.resolve()
    if out.exists()or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    out.mkdir(parents=True);env=dict(os.environ);env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    env['VERILATOR_ROOT']=(a.verilator/'share/verilator').as_posix()
    inputs=json.loads((ROOT/'config/build-inputs.json').read_text())['boards']['mister']['inputs']
    rtl=[ROOT/i['source'] for i in inputs if i['source'].startswith(('vendor/palim8086/','vendor/palim8087/'))]
    bridge=[ROOT/'rtl'/f for f in ['pc1640_cpu_bus48.sv','pc1640_posted_writes.sv','pc1640_parity_memory.sv',
                                     'pc1640_code_read_ahead.sv','pc1640_dma_rqgt.sv']]
    rtl+=[ROOT/'rtl/pc1640_ndp_socket.sv']
    # The 8087 fitted, then the socket empty; zero-wait memory, then the bus
    # adapter with the direct READY path on and off, then a slow memory.
    cases=[('zero-wait-fitted','pc1640_ndp_socket_tb',[],{'FITTED':1}),
           ('zero-wait-empty','pc1640_ndp_socket_tb',[],{'FITTED':0}),
           ('bridge-direct-fitted','pc1640_ndp_bridge_tb',bridge,{'FITTED':1,'DIRECT':1}),
           ('bridge-latched-fitted','pc1640_ndp_bridge_tb',bridge,{'FITTED':1,'DIRECT':0}),
           ('bridge-direct-empty','pc1640_ndp_bridge_tb',bridge,{'FITTED':0,'DIRECT':1}),
           # Slow memory: code fetches still on the bus when the queue is
           # flushed; with DMA refresh and a timer interrupt.
           ('bridge-slow-direct-fitted','pc1640_ndp_bridge_tb',bridge,{'FITTED':1,'DIRECT':1,'LATENCY':45,'REFRESH':720,'TIMER':3000}),
           ('bridge-slow-latched-fitted','pc1640_ndp_bridge_tb',bridge,{'FITTED':1,'DIRECT':0,'LATENCY':45,'REFRESH':720,'TIMER':3000}),
           ('bridge-slow-direct-empty','pc1640_ndp_bridge_tb',bridge,{'FITTED':0,'DIRECT':1,'LATENCY':45,'REFRESH':720,'TIMER':3000}),
           # DMA requests so close together that some meet the 8087 on the bus.
           ('bridge-dma-fitted','pc1640_ndp_bridge_tb',bridge,{'FITTED':1,'DIRECT':1,'LATENCY':6,'REFRESH':61}),
           ('bridge-dma-empty','pc1640_ndp_bridge_tb',bridge,{'FITTED':0,'DIRECT':1,'LATENCY':6,'REFRESH':61}),
           ('dma-rqgt','pc1640_dma_rqgt_tb',[ROOT/'rtl/pc1640_dma_rqgt.sv'],{})]
    steps=[];observed={};passed=True
    for case,top,extra,parameters in cases:
        mdir='obj_'+case;log='run-%s.log'%case
        commands=[('compile-'+case,[a.verilator/'bin/verilator_bin.exe','--assert','-Wno-fatal','--Mdir',mdir,'--binary','--timing','-j','4','-O3',
                             '-CFLAGS','-std=c++20 -D_GLIBCXX_USE_CXX11_ABI=0 -DVL_TIME_CONTEXT','--top-module',top,
                             *['-G%s=%d'%item for item in parameters.items()],
                             *(['-DTRACE'] if a.trace else []),*rtl,*extra,ROOT/'sim'/(top+'.sv')]),
                  ('run-'+case,[out/mdir/('V'+top+'.exe')])]
        for name,cmd in commands:
            with(out/(name+'.log')).open('wb')as f:r=subprocess.run(list(map(str,cmd)),cwd=out,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=3600)
            steps.append({'name':name,'exit_code':r.returncode});print(name,r.returncode,flush=True)
            if r.returncode:break
        lines=(out/log).read_text().splitlines() if (out/log).exists() else []
        observed[case]=[l for l in lines if l.startswith(('dword=','control=','grants='))]
        passed=passed and steps[-1]['exit_code']==0 and 'PASS' in lines
    (out/'result.json').write_text(json.dumps({'suite':'ndp-socket','passed':passed,'observed':observed,
        'steps':steps,'physical_tested':False},indent=2)+'\n')
    print(json.dumps({'passed':passed}))
    if not passed:raise SystemExit(1)

if __name__=='__main__':main()
