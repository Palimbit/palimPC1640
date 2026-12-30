// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
#include "Vpc1640_platform_lab.h"
#include "verilated.h"
#include "mist_host.hpp"
#include "pc1640_latency_profile.hpp"
#include <array>
#include <map>
#include <fstream>
#include <iostream>
#include <memory>
#include <set>
// The picture is a screen of the letter A with the glyph rows AAh. With
// PC1640_MONOCHROME the menu selects the MD80 and the guest programs nine-dot
// text, panning 8 and palette value 08h: the video wire alone, which the IGA
// gives as secondary blue and the monitor shows as grey.
#ifdef PC1640_MONOCHROME
constexpr unsigned WIDTH=720,STATUS_HIGH=0xf0;
static unsigned dot_ink(unsigned x){return x%9<8&&!(x%9&1)?42:0;}
static bool raw_ink(unsigned r,unsigned g,unsigned b,unsigned x){return r==0&&g==0&&b==dot_ink(x)/2;}
#else
constexpr unsigned WIDTH=640,STATUS_HIGH=0xc0;
static unsigned dot_ink(unsigned x){return (x&1)?0:42;}
static bool raw_ink(unsigned r,unsigned g,unsigned b,unsigned x){return r==dot_ink(x)&&g==r&&b==r;}
#endif
// Converted output: canvas, and video clock period in 1/288 us, multiple of 3.
#ifndef PC1640_PRESENTATION
#define PC1640_PRESENTATION 1
#endif
#ifndef PC1640_LIVE
#define PC1640_LIVE 0
#endif
#ifndef VIDEO_PERIOD
#define VIDEO_PERIOD 6
#endif
#if PC1640_PRESENTATION==2
constexpr unsigned CANVAS_WIDTH=800,CANVAS_HEIGHT=600;
#else
constexpr unsigned CANVAS_WIDTH=720,CANVAS_HEIGHT=576;
#endif
// 800x600: 40 MHz on average, five clocks in each 36/288 us.
// In TV 13.7 MHz, also when PC1640_LIVE changes between the two.
static bool video_level(uint64_t t,bool vga){
 if(PC1640_LIVE&&!vga)return t%21>=9;
#if PC1640_PRESENTATION==2
 unsigned p=unsigned(t%36);return p<3||(p>=6&&p<9)||(p>=12&&p<15)||(p>=21&&p<24)||(p>=27&&p<30);
#else
 return t%VIDEO_PERIOD>=(VIDEO_PERIOD/6)*3;
#endif
}
struct Sample {bool ce,hs,vs,cs,blank,on;unsigned r,g,b,x,y;};
struct Lab {
 VerilatedContext context;Vpc1640_platform_lab d{&context};uint64_t time=0,cycles=0;
 CacheLatencyProfile latency;
 uint64_t memory_half=1;
 unsigned writes=0,reads=0,keys=0;int mx=0,my=0;
 bool verify=false,previous_valid=false,have_pixel=false;Sample previous{};
 std::array<uint8_t,2048> bitmap{};
 uint64_t pixels=0,overlay_pixels=0,base_pixels=0,active_pixels=0;
 unsigned frames=0,red_hold=0,green_hold=0,blue_hold=0;
 bool saw_video_error=false;
 unsigned output_fields=0;uint64_t output_pixels=0;bool output_valid=false;unsigned output_x=0,output_y=0;
 std::set<unsigned> output_rows,output_columns;
 Lab(){d.spi_ss2_n=d.spi_ss3_n=d.spi_ss4_n=1;
#ifdef PC1640_MEMORY96
 d.memory_clk=1;
#endif
 }
 void ns(unsigned n){uint64_t end=time+n;while(time<end){unsigned step=unsigned(std::min(end-time,3-time%3));time+=step;
#ifdef PC1640_CONVERTED_OUTPUT
  bool vc=video_level(time,d.live_vga),vr=vc&&!d.video_clock;bool pe=vr&&d.output_pixel_ce;bool ov=output_valid;unsigned ox=output_x,oy=output_y;
  if(pe&&d.output_field_start&&verify)output_fields++;
  if(pe){output_valid=d.output_active;output_x=d.output_x;output_y=d.output_y;}
#endif
  Sample current{bool(d.raw_ce),bool(d.raw_hs),bool(d.raw_vs),bool(d.raw_cs),bool(d.raw_blank),bool(d.osd_enabled),d.raw_r,d.raw_g,d.raw_b,d.hpos,d.vpos};
#ifdef PC1640_MEMORY96
  const uint64_t target=time*1000000/288;
  while(memory_half*1000000/192<target){
   auto next=memory_half*1000000/192;advance_model(d,context,next-context.time());
   d.memory_clk=!(memory_half&1);++memory_half;d.eval();
  }
  advance_model(d,context,target-context.time());
  if(memory_half*1000000/192==target){d.memory_clk=!(memory_half&1);++memory_half;}
  if(time%3==0)d.clk=time%6==3;
#else
  advance_model(d,context,step*3472);
#endif
#ifdef PC1640_CONVERTED_OUTPUT
  d.video_clock=vc;
  if(time%6!=3)d.eval(); // Coincident source edge is evaluated below.

#endif
  if(time%3)continue;
  if(time%6==3){
   // current was sampled before the coincident memory/service edge.
   if(d.load_accept){if(d.load_write)writes++;else reads++;}
   if(d.key_accept){require(d.key_code==0x1e,"integrated keyboard translation");keys++;}
   if(d.mouse_x_step)mx+=d.mouse_x_positive?1:-1;
   if(d.mouse_y_step)my+=d.mouse_y_positive?1:-1;
#ifdef PC1640_CACHE_PROFILE
   latency.before_service(d,cycles+1);
#endif
   d.clk=1;d.eval();cycles++;
#ifdef PC1640_CACHE_PROFILE
   latency.after_edge(d,context.time());
#endif
   if(d.video_error && !saw_video_error){saw_video_error=true;std::cerr<<"FIRST_VIDEO_ERROR cycles="<<cycles<<" beam="<<d.hpos<<","<<d.vpos<<" totals="<<d.observed_htotal<<","<<d.observed_vtotal<<" display="<<d.observed_hdisplay<<","<<d.observed_vdisplay<<" initialized="<<unsigned(d.initialized)<<" bios_ready="<<unsigned(d.bios_ready)<<" halted="<<unsigned(d.halted)<<" pixels="<<pixels<<"\n";}
   if(d.management_error || d.fault || d.unsupported)throw std::runtime_error("native platform fault at cycle "+std::to_string(cycles)+": management_error="+std::to_string(d.management_error)+" fault="+std::to_string(d.fault)+" unsupported="+std::to_string(d.unsupported));
   if(verify && previous_valid){
    const auto&s=previous;
#ifdef PC1640_CONVERTED_OUTPUT
    if(s.ce){if(s.x<WIDTH&&s.y<350){require(raw_ink(s.r,s.g,s.b,s.x),"native IGA unchanged with presentation");active_pixels++;}pixels++;if(s.x==0&&s.y==0)frames++;}
#else
    require(bool(d.video_ce)==s.ce && bool(d.hsync_n)==s.hs && bool(d.vsync_n)==s.vs && bool(d.csync_n)==s.cs && bool(d.tv_blank)==s.blank,"integrated OSD qualifier alignment");
    if(s.ce){
     unsigned r=s.r,g=s.g,b=s.b;
     if(s.on && s.x>=64 && s.x<576 && s.y>=36 && s.y<164){
      bool bit=(bitmap[((s.y-36)/16)*256+(s.x-64)/2]>>(((s.y-36)/2)&7))&1;
      r=g=bit?63:0;b=bit?63:24;overlay_pixels++;
     }else base_pixels++;
     require(d.red==r && d.green==g && d.blue==b,"integrated OSD beam/RGB alignment");
     if(s.x<WIDTH && s.y<350){require(raw_ink(s.r,s.g,s.b,s.x),"native IGA diagnostic raster");active_pixels++;}
     red_hold=r;green_hold=g;blue_hold=b;have_pixel=true;pixels++;
     if(s.x==0 && s.y==0)frames++;
    }else if(have_pixel)require(d.red==red_hold && d.green==green_hold && d.blue==blue_hold,"integrated OSD pixel hold; qualified pixels="+std::to_string(pixels));
#endif
   }
   previous=current;previous_valid=true;
  }else{d.clk=0;d.eval();
#ifdef PC1640_CACHE_PROFILE
   latency.after_edge(d,context.time());
#endif
  }
#ifdef PC1640_CONVERTED_OUTPUT
  if(PC1640_PRESENTATION&&pe&&verify&&ov){unsigned sx=ox*WIDTH/CANVAS_WIDTH,sy=oy*350/CANVAS_HEIGHT;unsigned ink=dot_ink(sx);
   require(d.red==ink&&d.green==ink&&d.blue==ink,"converted real IGA pixel x="+std::to_string(ox)+" y="+std::to_string(oy)+" source_y="+std::to_string(sy)+" RGB="+std::to_string(d.red)+","+std::to_string(d.green)+","+std::to_string(d.blue)+" expected="+std::to_string(ink)+" missed="+std::to_string(d.output_missed)+" dropped="+std::to_string(d.output_dropped)+" pubs="+std::to_string(d.output_published));output_pixels++;output_rows.insert(sy);output_columns.insert(sx);}
#endif
 }}
 void tick(unsigned n=1){ns(n*6);}
 uint16_t peek(unsigned a){d.peek_address=a;d.eval();return d.peek_data;}
 // Establish the hold reference from the first qualified pixel of this epoch.
 // An OSD toggle can leave one preceding pipeline pixel after check_video().
 void check_video(){output_fields=0;verify=true;previous_valid=false;have_pixel=false;red_hold=d.red;green_hold=d.green;blue_hold=d.blue;}
};
int main(int argc,char**argv){try{
 require(argc==2||argc==3,"usage authored-expanded-platform-ROM [A_KiB]");
 const unsigned a_kib=argc==3?unsigned(std::stoul(argv[2])):360;require(a_kib==160||a_kib==180||a_kib==200||a_kib==360,"supported authored A geometry");const unsigned a_sectors=a_kib*2,a_spt=a_kib==360?9:a_kib/20;std::set<unsigned>a_lbas;
 std::ifstream f(argv[1],std::ios::binary);std::vector<uint8_t> bundle{std::istreambuf_iterator<char>(f),{}};require(bundle.size()==16384,"authored ROM length");
 for(unsigned i=0;i<32768;i++)bundle.push_back(uint8_t(i^0xa5));
 auto ptr=std::make_unique<Lab>();auto&l=*ptr;MistHost<Lab>h{l};h.mode3=true;
#ifndef PC1640_MEMORY96
 h.half=18; // the SiDi loader has no wait signal; MiSTer's does
#endif
 l.d.cold_reset=0;l.d.eval(); // the asynchronous resets act on the rising edge
 l.d.cold_reset=1;l.tick(24);l.d.cold_reset=0;l.tick(22000);
 // Menu status: 5 HD controller on, 14 protect C: off, 15 EMS on, 18 TV
 // framing Full; 17 at 0 is PAL 50 Hz.
 h.mount(uint64_t(a_kib)*1024,0);h.mount(737280,1);h.mount(21411840,2);h.transaction(2,0x1e,{0x20,STATUS_HIGH,0x04,0x00});
 require(l.d.observed_write_protected==3,"native HD writable while A/B stay protected");
 std::vector<uint8_t>option(4096,0xff);option[0]=0x55;option[1]=0xaa;option[2]=8;option[3]=0xcb;unsigned sum=0;for(auto v:option)sum+=v;option.back()-=sum&255;
 h.index(3);h.start();h.transaction(0,0x54,option);h.finish();l.tick(20000);
 h.index(2);h.start();h.transaction(0,0x54,bundle);h.finish();
 for(unsigned n=0;n<1000000&&!l.d.bios_ready;n++)l.tick();require(l.d.bios_ready&&l.writes==13312&&l.reads==13312,"integrated separate system/HD ROM loaders");
 using Sector=std::array<uint8_t,512>;std::map<uint64_t,Sector>disk;unsigned requests[3]={},writes[3]={};bool irq_seen=false;
 auto pattern=[](unsigned u,uint32_t n,unsigned o){return uint8_t(u*71+n*19+(n>>8)*13+o*37);};
 for(unsigned n=0;n<40000000;n++){
#ifdef PC1640_LIVE_HD_RELOAD
  if(n==1000){
   require(l.d.native_run&&!l.d.cpu_reset&&!l.d.halted,"live HD upload starts with CPU running");
   auto ros_word=l.peek(0xfc000),iga_word=l.peek(0xc0000);
   h.index(5);h.start();h.transaction(0,0x54,option);h.finish();
   h.transaction(1,0x43,{});require(l.d.osd_enabled,"OSD command during HD ROM verification");
   auto conf=h.transaction(2,0x14,std::vector<uint8_t>(16));require(std::string(conf.begin(),conf.end()).starts_with("PC1640"),"SPI menu responds during live HD ROM load");
   h.transaction(1,0x40,{});
   for(unsigned wait=0;!l.d.hd_rom_ready&&wait<200000;wait++)l.tick();
   require(l.d.hd_rom_ready&&l.d.bios_ready&&l.peek(0xfc000)==ros_word&&l.peek(0xc0000)==iga_word,"live HD ROM reload completes and preserves ROS/IGA");
   std::cerr<<"LIVE_HD_ROM slot5 reload_completed, SPI_and_OSD_respond, ROS_IGA_preserved\n";
  }
#endif
  l.tick();irq_seen|=l.d.hd_irq;
  if(l.d.arm_read||l.d.arm_write){l.tick(12);auto p=h.poll();unsigned u=p[1]&3;uint32_t a=MistHost<Lab>::lba(p);require(u<3&&p[1]==u,"native expanded slot status");
   require(a<(u==0?a_sectors:u==1?1440:41820),"expanded request geometry");auto key=(uint64_t(u)<<32)|a;auto [it,fresh]=disk.try_emplace(key);if(fresh)for(unsigned o=0;o<512;o++)it->second[o]=u==0?uint8_t(o*37+0x5a+a*19+(a>>8)*13):pattern(u,a,o);
   h.transaction(2,0x23,{uint8_t(u)});
   if((p[0]&3)==1){h.transaction(2,0x17,std::vector<uint8_t>(it->second.begin(),it->second.end()));requests[u]++;if(u==0)a_lbas.insert(a);}
   else if((p[0]&3)==2){auto v=h.transaction(2,0x18,std::vector<uint8_t>(512));std::copy(v.begin(),v.end(),it->second.begin());writes[u]++;}
   else throw std::runtime_error("expanded storage request lost");
  }
  if(l.d.halted){auto m=l.peek(0x500);if(m==0xe164)throw std::runtime_error("expanded guest failure stage="+std::to_string(l.peek(0x502))+" HDDMA="+std::to_string(l.d.hd_dma_bytes)+" hd_status="+std::to_string(l.peek(0x508))+" requests="+std::to_string(requests[0])+","+std::to_string(requests[1])+","+std::to_string(requests[2]));if(m==0xbead)break;}
 }
 require((l.d.board_applied&0x8000)!=0,"EMS board selection not latched");
 for(unsigned o=0;o<512;o+=2)require(l.peek(0x503200+o)==0xa55a,"EMS shared SDRAM DMA readback");
 require(l.d.halted&&l.peek(0x500)==0xbead&&l.peek(0x9fffe)==0x1640,"expanded native diagnostic completion");
 if(a_kib!=360)require(a_lbas==std::set<unsigned>{0,2*a_spt-1,40*a_spt-1},"CPU single-sided CHS reaches exact A LBAs");
 require(requests[0]==(a_kib==360?1u:3u)&&requests[1]>=1&&requests[2]>=2&&writes[0]==0&&writes[1]==0&&writes[2]>=1,"A/B/HD shared backend traffic");
#ifdef PC1640_CONCURRENT
 const unsigned rounds=8;std::cerr<<"CONCURRENT 2 KB copies during one floppy sector: "<<l.peek(0x506)<<'\n';
 require(l.peek(0x506)>=2,"copies and floppy DMA did not overlap");
#else
 const unsigned rounds=0;
#endif
 const unsigned both=
#ifdef PC1640_TWO_DISKS
  1;
 for(unsigned o=0;o<512;o++)require(disk[(uint64_t(2)<<32)|2][o]==(o&1?0xc3:0x3c),"HD sector written while the floppy was read");
#else
  0;
#endif
 require(l.d.hd_dma_bytes==1024+512*(rounds+both)&&irq_seen,"native HD DMA3 and IRQ5");
 for(unsigned o=0;o<512;o++)require(disk[(uint64_t(2)<<32)|1][o]==(o&1?0xa5:0x5a),"HD byte persistence fixture");
 require(l.d.parallel_latch==0xb6,"native printer data latch survives Covox removal");
 std::cerr<<"GUEST_DONE service_cycles="<<l.cycles<<" missed_pixels="<<l.d.missed_pixels<<" output_dropped="<<l.d.output_dropped<<" output_missed="<<l.d.output_missed<<'\n';
 l.tick(3000000);auto missed=l.d.missed_pixels;l.check_video();unsigned before=l.frames;
 for(unsigned n=0;n<5000000&&l.frames<before+3;n++)l.tick();
 require(l.frames==before+3&&l.active_pixels>=448000&&l.d.missed_pixels==missed&&missed==0&&!l.d.video_error,"expanded EGA/SDRAM deadlines");
 require(l.d.model_max_refresh_gap<=
#ifdef PC1640_MEMORY96
 750
#else
 375
#endif
,"expanded SDRAM refresh bound");
#ifdef PC1640_CONVERTED_OUTPUT
 // PAL fields are slower than the old525-line fixture. Observe three field
 // starts to cover two complete fields; retain the separate native3-frame test.
 for(unsigned n=0;n<4000000&&l.output_fields<3;n++)l.tick();
 require(l.output_fields>=3,"complete interlaced presentation observation");
 std::cerr<<"CONVERTED_OUTPUT pixels="<<l.output_pixels<<" rows="<<l.output_rows.size()<<" columns="<<l.output_columns.size()<<" published="<<l.d.output_published<<" dropped="<<l.d.output_dropped<<" missed="<<l.d.output_missed<<'\n';
 if(PC1640_PRESENTATION)require(l.output_pixels>207360&&l.output_rows.size()==350&&l.output_columns.size()==WIDTH&&l.d.output_published>=3&&l.d.output_missed==0&&(PC1640_LIVE||l.d.output_dropped==0),"native CPU/IGA/presentation coverage and deadlines");
#endif
#ifdef PC1640_CACHE_PROFILE
 l.latency.finish("memory-latency.json");
#endif
 l.d.final();
 std::cout<<"{\"passed\":true,\"service_cycles\":"<<l.cycles<<",\"EMS_2MiB\":true,\"EMS_pages_checked\":128,\"DMA3_EMS_backing\":true,\"A_B_write_protected\":true,\"HD_write_protected\":false,\"A_format_KiB\":"<<a_kib<<",\"A_requests\":"<<requests[0]<<",\"B720_last_sector_requests\":"<<requests[1]<<",\"HD20_reads\":"<<requests[2]<<",\"HD_writes\":"<<writes[2]<<",\"DMA3_bytes\":"<<l.d.hd_dma_bytes<<",\"IRQ5_seen\":"<<irq_seen<<",\"AdLib_detection_guest\":true,\"parallel_data_latch\":182,\"IGA_pixels\":"<<l.active_pixels<<",\"refresh_max\":"<<l.d.model_max_refresh_gap<<",\"physical_tested\":false}\n";return 0;
 }catch(const std::exception&e){std::cerr<<"FAIL: "<<e.what()<<'\n';return 1;}}
