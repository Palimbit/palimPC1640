#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
"""Run the SiDi service bench (sim/pc1640_platform_lab.sv with
sim/pc1640_ems_platform_test.cpp): the whole machine as the SiDi builds it,
with a command-level SDRAM model, a model of the ARM's SPI host and the small
test ROM sim/pc1640_ems_platform.asm, assembled here with NASM. No BIOS or
disk image is read. Functional simulation only: no timing, no board."""
import argparse,json,os,re,shutil,subprocess,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',required=True,type=Path)
    ap.add_argument('--verilator',required=True,type=Path,help='Verilator installation (with bin/ and share/verilator)')
    ap.add_argument('--live-reload',action='store_true',help='load the hard disk ROM again while the CPU runs')
    ap.add_argument('--monochrome',action='store_true',help='nine-dot text on the MD80 monitor instead of colour text')
    ap.add_argument('--concurrent',action='store_true',help='add a stage with CPU copies from EMS to video memory during hard disk DMA and floppy DMA into EMS')
    ap.add_argument('--two-disks',action='store_true',help='add a stage with the floppy read and a hard disk write at the same time')
    ap.add_argument('--presentation',choices=['off','tv','vga','live'],help='SDRAM at 48 MHz as on MiSTer, with the frame converter stopped, in TV, in VGA 800x600 or changing between the three (default: the SiDi, SDRAM at 96 MHz, TV)')
    ap.add_argument('--no-guard',action='store_true',help='at 48 MHz, without the wait of the converter while the IGA is late')
    ap.add_argument('--sdram',type=int,choices=[48,96],help='SDRAM clock in MHz with --presentation: 48 as on MiSTer (default), 96 as on the SiDi')
    a=ap.parse_args();out=a.output.resolve()
    if a.presentation=='live' and not a.concurrent:ap.error('--presentation live needs --concurrent: the short program ends between two changes')
    if out.exists() or not out.is_relative_to((ROOT/'build').resolve()):ap.error('new build/ directory required')
    env=dict(os.environ)
    if os.name=='nt':env['PATH']='C:/msys64/ucrt64/bin;C:/msys64/usr/bin;'+env['PATH']
    env['VERILATOR_ROOT']=(a.verilator/'share/verilator').as_posix()
    nasm=shutil.which('nasm',path=env['PATH'])
    if not nasm:ap.error('NASM is required to assemble the test ROM')
    out.mkdir(parents=True);top='pc1640_platform_lab'
    inputs=json.loads((ROOT/'config/build-inputs.json').read_text())['boards']['sidi']['inputs']
    skip={'pc1640_sidi_pc_top.sv','pc1640_sidi_pll.sv','pc1640_output_clock.sv'}
    rtl=[ROOT/i['source'] for i in inputs if i['source'].endswith(('.sv','.v')) and Path(i['source']).name not in skip]
    for i in inputs:
        if i['source'].endswith('.hex'):shutil.copyfile(ROOT/i['source'],out/Path(i['source']).name)
    (out/'build_id.v').write_text('`define BUILD_DATE "000000"\n')
    fast=not a.presentation or a.sdram==96
    mode={None:1,'off':0,'tv':1,'vga':2,'live':2}[a.presentation]
    # Video clock: TV 13.7 MHz, a little over the real one; VGA 40 MHz.
    defines=['PC1640_CONVERTED_OUTPUT']+(['PC1640_LIVE=%d'%(a.presentation=='live'),'PC1640_PRESENTATION=%d'%mode,'VIDEO_PERIOD=%d'%(6 if mode==2 else 21)] if a.presentation else [])+(['PC1640_MEMORY96'] if fast else [])+(['PC1640_LIVE_HD_RELOAD'] if a.live_reload else [])+(['PC1640_MONOCHROME'] if a.monochrome else [])+(['PC1640_CONCURRENT'] if a.concurrent else [])+(['PC1640_TWO_DISKS'] if a.two_disks else [])
    cflags='-std=c++20 -DVL_TIME_CONTEXT -I'+(ROOT/'sim').as_posix()+''.join(' -D'+d for d in defines)
    if os.name=='nt':cflags+=' -D_GLIBCXX_USE_CXX11_ABI=0'
    commands=[('assemble',[nasm,'-f','bin',*(['-dMONOCHROME'] if a.monochrome else []),*(['-dCONCURRENT'] if a.concurrent else []),*(['-dTWO_DISKS'] if a.two_disks else []),'-o',out/'platform.rom',ROOT/'sim/pc1640_ems_platform.asm']),
      ('compile',[a.verilator/'bin/verilator_bin.exe','--cc','--exe','--build','--assert','--timing','--timescale','1ns/1ps','-Wno-fatal','-j','6','-O3',
        '-GFONT_CACHE=1','-GOUTPUT_CONVERTER=1','-GMEMORY96=%d'%fast,'-GPRESENTATION=%d'%mode,'-GLIVE=%d'%(a.presentation=='live'),'-GSCAN_GUARD=%d'%(not fast and not a.no_guard),'--top-module',top,'--Mdir','obj_dir','-CFLAGS',cflags,'-MAKEFLAGS','OPT_FAST=-O2',
        '-I'+str(out),'-I'+str(ROOT/'rtl'),'-I'+str(ROOT/'sim'),*rtl,ROOT/'sim/pc1640_sdram_stream_model.sv',ROOT/'sim/sdram_command_model.sv',
        ROOT/'sim/pc1640_platform_lab.sv',ROOT/'sim/pc1640_ems_platform_test.cpp']),
      ('run',[out/'obj_dir'/('V'+top+('.exe' if os.name=='nt' else '')),out/'platform.rom'])];steps=[]
    for name,cmd in commands:
        start=time.monotonic()
        with(out/(name+'.log')).open('wb')as f:r=subprocess.run(list(map(str,cmd)),cwd=out,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=3600)
        steps.append({'name':name,'exit_code':r.returncode,'seconds':round(time.monotonic()-start)});print(steps[-1],flush=True)
        if r.returncode:break
    passed=len(steps)==len(commands) and steps[-1]['exit_code']==0
    # The adapter has to read a line of 80 characters in nine tenths of the
    # shortest line, 744 dots at 16.257 MHz: 2,197 service clocks. For the
    # fixed 800x600 output 9 % free is enough: with the DMA refresh running it
    # takes 1,978 clocks (9.97 % free) and every pixel of the picture is right.
    if passed and a.concurrent:
        worst=int(re.search(r'SCAN worst line read (\d+)',(out/'run.log').read_text(errors='replace'))[1])
        passed=worst<=(1999 if a.presentation=='vga' else 1977);print(f'worst line read {worst} of 2197 clocks, {100-worst*100/2197:.1f} % free',flush=True)
    (out/'result.json').write_text(json.dumps({'suite':'platform','live_reload':a.live_reload,'presentation':a.presentation,'sdram_mhz':96 if fast else 48,'concurrent':a.concurrent,'two_disks':a.two_disks,'passed':passed,'steps':steps,'physical_tested':False},indent=2)+'\n')
    return int(not passed)

if __name__=='__main__':raise SystemExit(main())
