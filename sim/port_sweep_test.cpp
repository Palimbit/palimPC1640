// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Runs sim/port_sweep.asm on the whole machine: a program may read any I/O port
// and write to those without a device, and the machine must not call that a fault
// nor wait for ever. tools/test_port_sweep.py runs it. Functional simulation only.
#include "Vpc1640_platform_lab.h"
#include "verilated.h"
#include "mist_host.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
constexpr unsigned PORT_64=0x00;
struct L{
 VerilatedContext context;Vpc1640_platform_lab d{&context};uint64_t time=0;
 L(){d.spi_ss2_n=d.spi_ss3_n=d.spi_ss4_n=1;}
 // One step is 3.47 ns: the service clock changes every three.
 void ns(unsigned n){while(n--){++time;advance_model(d,context,3472);if(time%3==0){d.clk=time%6==3;d.video_clock=d.clk;}d.eval();}}
 void tick(unsigned n=1){ns(n*6);}
 unsigned peek(unsigned a){d.peek_address=a;d.eval();return d.peek_data;}
};
// What a program reads where the documentation of the machine gives no value.
static void check(L& l){
 unsigned bad=0;auto expect=[&](unsigned port,unsigned value,const char* why){
  unsigned got=(l.peek(0x8000+(port&~1u))>>((port&1)*8))&255;
  if(got!=value){++bad;std::cout<<"port "<<std::hex<<port<<" gives "<<got<<" for "<<value<<std::dec<<": "<<why<<"\n";}};
 expect(0x64,PORT_64,"status port of an AT keyboard controller, which this machine lacks");
 for(unsigned port:{0x63u,0x65u,0x66u,0x72u,0x102u,0x201u,0x3e8u})expect(port,0xff,"no register to read");
 // A word is two accesses: each byte is what its own port gives.
 auto word=[&](unsigned port,unsigned value){unsigned a=0xa000+port*2,got=l.peek(a)&0xffff;
  if(got!=value){++bad;std::cout<<"word at port "<<std::hex<<port<<" gives "<<got<<" for "<<value<<std::dec<<"\n";}};
 word(0x63,PORT_64<<8|0xff);word(0x64,0xff00|PORT_64);for(unsigned port:{0x65u,0x72u,0x102u,0x201u,0x207u,0x2f0u,0x3e8u})word(port,0xffff);
 require(bad==0,"values read");
}

int main(int argc,char**argv){try{
 require(argc==2,"usage: <port sweep ROM>");std::ifstream f(argv[1],std::ios::binary);
 std::vector<uint8_t> rom{std::istreambuf_iterator<char>(f),{}};require(rom.size()==16384,"ROM length");rom.resize(49152,0);
 L l;MistHost<L> h{l};h.mode3=true;l.d.cold_reset=0;l.d.eval();l.d.cold_reset=1;l.tick(24);l.d.cold_reset=0;l.tick(22000);
 h.transaction(2,0x1e,{0,0,0,0});h.index(2);h.start();h.transaction(0,0x54,rom);h.finish();
 for(unsigned n=0;n<1000000&&!l.d.bios_ready;n++)l.tick();require(l.d.bios_ready,"ROM loaded");
 unsigned faults=0;for(unsigned n=0;n<20000000&&!(l.d.halted&&l.d.native_run);n++){l.tick();if(l.d.fault&&!faults++)std::cout<<"fault after port "<<std::hex<<l.peek(0x502)<<std::dec<<"\n";}
 if(!l.d.halted)std::cout<<"last port "<<std::hex<<l.peek(0x502)<<std::dec<<", part "<<l.peek(0x506)<<"\n";
 require(l.d.halted&&l.peek(0x500)==0xbead,"the program reaches its end");
 require(!faults,"no port is a fault of the machine");require(!l.d.unsupported&&!l.d.management_error,"no other fault");check(l);
 // A real error of the bus sets the notice and a reset from the menu clears it.
 h.transaction(2,0x1e,{1,0,0,0});l.tick(4000);h.transaction(2,0x1e,{0,0,0,0});l.d.inject_error=1;
 for(unsigned n=0;n<2000000&&!l.d.fault;n++)l.tick();require(l.d.fault,"an error of the bus sets the notice");l.d.inject_error=0;
 h.transaction(2,0x1e,{1,0,0,0});l.tick(4000);h.transaction(2,0x1e,{0,0,0,0});require(!l.d.fault,"a reset clears the notice");
 l.tick(4000);for(unsigned n=0;n<20000000&&!l.d.halted;n++)l.tick();
 require(l.d.halted&&!l.d.fault&&l.peek(0x500)==0xbead,"the program ends again after the reset");
 std::cout<<"PASS\n";return 0;
}catch(const std::exception& e){std::cout<<"FAILED "<<e.what()<<"\n";return 1;}}
