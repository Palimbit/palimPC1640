// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Laboratory-only, read-only probes. Never part of the physical board top.
`ifdef PC1640_CACHE_PROFILE
 assign prof_accept=service.machine.machine.m_valid && service.machine.machine.m_ready && !service.machine.machine.m_write &&
  (service.machine.machine.m_address<23'h28000 || (service.machine.machine.m_address>=23'h3c000 && service.machine.machine.m_address<23'h40000));
 assign prof_response=service.machine.machine.m_rsp_valid && service.machine.machine.m_rsp_ready;
 assign prof_lookup=service.machine.machine.parity.cached.state==1;
 assign prof_hit=service.machine.machine.parity.cached.lookup_hit;
 assign prof_command=!service.machine.machine.mrdc_n;
 assign prof_ale=service.machine.machine.ale;
 assign prof_probe=service.machine.machine.m_probe;
 wire [19:0] prof_address=prof_ale ? {service.machine.machine.a_out,service.machine.machine.ad_out}:service.machine.machine.bus_adapter.latched_address;
 assign prof_native=prof_address<20'ha0000 || prof_address>=20'hf0000;
 assign prof_bus_ready=service.machine.machine.bus_ready;
 assign prof_pin_ready=service.machine.machine.cpu_bus_ready;
 assign prof_synced_ready=service.machine.machine.processor.ready;
`else
 assign prof_accept=0;assign prof_response=0;assign prof_lookup=0;assign prof_hit=0;
 assign prof_command=0;assign prof_native=0;assign prof_bus_ready=0;assign prof_pin_ready=0;assign prof_synced_ready=0;
 assign prof_ale=0;assign prof_probe=0;
`endif
