// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Read-only host observer. Timestamps come from the existing clock scheduler;
// no model input, clock, executable, memory byte or CPU state is changed.
#pragma once
#include <map>
#include <fstream>
#include <cstdint>
struct CacheLatencyProfile {
 uint64_t reads=0,hits=0,misses=0,aborted=0,request_start=0,probes=0,probe_hits=0,probe_misses=0;
 bool pending=false,pending_hit=false,pending_probe=false;
 bool last_command=false,last_ale=false,active=false,all_hit=false,saw_request=false,command_seen=false;
 bool got_bus=false,got_pin=false,got_sync=false;
 uint64_t start_ps=0,command_ps=0,bus_ps=0,pin_ps=0,sync_ps=0,buses=0,incomplete=0;
 std::map<int64_t,uint64_t> hit_cycles,miss_cycles,bus_half,pin_half,sync_half;
 template<class M> void before_service(const M& d,uint64_t cycle){
  if(d.cpu_reset){if(pending)aborted++;pending=false;return;}
  if(d.prof_accept){reads++;pending=true;pending_hit=false;pending_probe=d.prof_probe;if(pending_probe)probes++;request_start=cycle;saw_request=true;}
  if(pending&&d.prof_lookup){if(d.prof_hit){hits++;if(pending_probe)probe_hits++;pending_hit=true;}else{misses++;if(pending_probe)probe_misses++;all_hit=false;}}
  if(pending&&d.prof_response){(pending_hit?hit_cycles:miss_cycles)[cycle-request_start]++;pending=false;}
 }
 template<class M> void after_edge(const M& d,uint64_t ps){
  if(d.cpu_reset){active=false;last_command=d.prof_command;last_ale=d.prof_ale;return;}
  bool command=d.prof_command;
  if(d.prof_ale&&!last_ale&&d.prof_native){
   active=true;all_hit=true;saw_request=false;command_seen=false;
   got_bus=got_pin=got_sync=false;start_ps=ps;
  }
  if(active){
   if(command&&!last_command){command_seen=true;command_ps=ps;}
   if(saw_request&&d.prof_bus_ready&&!got_bus){got_bus=true;bus_ps=ps;}
   if(got_bus&&d.prof_pin_ready&&!got_pin){got_pin=true;pin_ps=ps;}
   // READY can stay high between consecutive hits. Record the first instant
   // the CURRENT valid data and pin READY coexist with 8284 READY high.
   if(got_pin&&d.prof_synced_ready&&!got_sync){got_sync=true;sync_ps=ps;}
   if(command_seen&&!command){
    if(all_hit&&saw_request){
     if(got_bus&&got_pin&&got_sync){buses++;bus_half[half(int64_t(bus_ps)-int64_t(command_ps))]++;pin_half[half(int64_t(pin_ps)-int64_t(command_ps))]++;sync_half[half(int64_t(sync_ps)-int64_t(command_ps))]++;}
     else incomplete++;
    }
    active=false;
   }
  }
  last_command=command;last_ale=d.prof_ale;
 }
 static int64_t half(int64_t ps){return ps>=0?(ps*96+500000)/1000000:-((-ps*96+500000)/1000000);}
 static void histogram(std::ostream& s,const char* name,const std::map<int64_t,uint64_t>& h){
  s<<'"'<<name<<"\":{";bool first=true;for(auto [k,v]:h){if(!first)s<<',';first=false;s<<'"'<<k<<"\":"<<v;}s<<'}';
 }
 void finish(const char* path){
  std::ofstream s(path);s<<"{\"schema\":\"pc1640-cache-latency-profile-v2\",\"CPU_read_requests\":"<<reads<<",\"cache_only_probes\":"<<probes<<",\"probe_hits\":"<<probe_hits<<",\"probe_misses\":"<<probe_misses<<",\"hits\":"<<hits<<",\"misses\":"<<misses<<",\"aborted_reads\":"<<aborted
   <<",\"all_hit_native_bus_cycles\":"<<buses<<",\"incomplete_native_bus_cycles\":"<<incomplete<<",\"service_MHz\":48,\"half_cycle_ns\":10.4166666667,";
  histogram(s,"hit_request_response_service_cycles",hit_cycles);s<<',';histogram(s,"miss_request_response_service_cycles",miss_cycles);s<<',';
  histogram(s,"command_to_bus_ready_half_cycles",bus_half);s<<',';histogram(s,"command_to_pin_ready_half_cycles",pin_half);s<<',';histogram(s,"command_to_valid_data_and_8284_ready_half_cycles",sync_half);s<<"}\n";
 }
};
