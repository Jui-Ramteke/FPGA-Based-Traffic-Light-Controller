# HDL Source & Synthesis Reference: FPGA-Based Traffic Light Controller

This directory contains the production-ready Verilog RTL, a self-checking simulation testbench, FPGA board pin constraint blueprints, and Yosys synthesis automation guides for a parameterizable, low-power digital traffic light controller.

---

## 🛠️ Architectural Block Diagram

```text
               +-------------------------------------------------------+
               |                  traffic_light_controller             |
               |                                                       |
               |   +------------------+     +-----------------------+  |
   clk ------->|-->| Clock Divider    |---->| Single-cycle clk_en   |  |
               |   | (L-P Timekeeper) |     | Pulse Generator (1Hz) |  |
               |   +------------------+     +-----------------------+  |
               |                               |                       |
               |   +------------------+        | (Tick countdown)      |
   rst_n ----->|-->| Reset Sync       |        v                       |
               |   +------------------+     +-----------------------+  |
               |                            | Finite State Machine  |  |
               |   +------------------+     | (FSM Logic Core &     |  |
   sensor_ns ->|-->| 2-Stage DFF      |---->| Adapters)             |  |
   sensor_ew ->|-->| Synchronizers    |     +-----------------------+  |
   ped_req --->|-->| & Debouncing     |        |   |   |               |
   emergency ->|-->| Metastability    |        |   |   | (Moore Out)   |
   night_mode->|-->| Protection       |        v   v   v               |
               |   +------------------+     +-----------------------+  |
               |                            | Output Drive Mapping  |  |
               |                            +-----------------------+  |
               |                               |       |       |       |
               +-------------------------------|-------|-------|-------+
                                               v       v       v
                                           lights_ns lights_ew lights_ped
                                           (R / Y / G) (R / Y / G) (Walk/Halt)
```

---

## 🏛️ FSM State Definitions & Encodings

The central state machine is a Moore/Mealy hybrid structure optimized for safe, glitch-free operation.

### 🔴 State Table

| State Constant | Encoding (Binary) | Description | Default Duration |
|:---|:---|:---|:---|
| **ST_RESET** | `4'b0000` | Microcontroller Power-On Reset safety (all directions RED) | 0 Sec (Instant out) |
| **ST_NS_GREEN** | `4'b0001` | North-South lanes green light, East-West lanes stopped | Max: 15s / Min: 5s |
| **ST_NS_YELLOW**| `4'b0010` | North-South warning transition phase | 4s |
| **ST_RED_CLEAR1**| `4'b0011`| All-Red clearance protection before turning on other lane | 2s |
| **ST_EW_GREEN** | `4'b0100` | East-West lanes green light, North-South lanes stopped | Max: 15s / Min: 5s |
| **ST_EW_YELLOW**| `4'b0101` | East-West warning transition phase | 4s |
| **ST_RED_CLEAR2**| `4'b0110`| All-Red clearance protection before servicing pedestrians or NS | 2s |
| **ST_PED_CROSS**| `4'b0111` | Pedestrian walk signals green (active-high). Vehicles are locked RED | 8s |
| **ST_EMERGENCY**| `4'b1000` | High-priority preemption override. Forces immediate RED in all directions | Retained until logic low |
| **ST_NIGHT_WARN**| `4'b1001`| Nightmode low-power flashing state. NS yellow blinking, EW red blinking | Pulse-dependant |

---

## 📝 Hardware Constraints Blueprints

For real hardware deployment, the digital signals must map to physical FPGA pins. Below are reference files for the **AMD/Xilinx Artix-7 (Basys3/Arty-A7)** and **Lattice iCE40 (iCEbreaker)** development boards.

### 🔌 1. AMD Xilinx Artix-7 Constraints (`constraints.xdc`)

```tcl
# =====================================================================
# Clock Signal (100 MHz oscillator)
# =====================================================================
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

# =====================================================================
# Master Asynchronous Reset (Active-Low Center Button)
# =====================================================================
set_property -dict { PACKAGE_PIN U18   IOSTANDARD LVCMOS33 } [get_ports rst_n]

# =====================================================================
# Interactive Input Switches & Push-Buttons
# =====================================================================
set_property -dict { PACKAGE_PIN V17   IOSTANDARD LVCMOS33 } [get_ports sensor_ns]
set_property -dict { PACKAGE_PIN V16   IOSTANDARD LVCMOS33 } [get_ports sensor_ew]
set_property -dict { PACKAGE_PIN W16   IOSTANDARD LVCMOS33 } [get_ports ped_req]
set_property -dict { PACKAGE_PIN W17   IOSTANDARD LVCMOS33 } [get_ports emergency]
set_property -dict { PACKAGE_PIN W15   IOSTANDARD LVCMOS33 } [get_ports night_mode]

# =====================================================================
# North-South Traffic Lights (Mapped to Green, Yellow, and Red LEDs)
# =====================================================================
set_property -dict { PACKAGE_PIN U16   IOSTANDARD LVCMOS33 } [get_ports {lights_ns[0]}] ;# NS Green LED
set_property -dict { PACKAGE_PIN E19   IOSTANDARD LVCMOS33 } [get_ports {lights_ns[1]}] ;# NS Yellow LED
set_property -dict { PACKAGE_PIN U19   IOSTANDARD LVCMOS33 } [get_ports {lights_ns[2]}] ;# NS Red LED

# =====================================================================
# East-West Traffic Lights
# =====================================================================
set_property -dict { PACKAGE_PIN V19   IOSTANDARD LVCMOS33 } [get_ports {lights_ew[0]}] ;# EW Green LED
set_property -dict { PACKAGE_PIN W18   IOSTANDARD LVCMOS33 } [get_ports {lights_ew[1]}] ;# EW Yellow LED
set_property -dict { PACKAGE_PIN U15   IOSTANDARD LVCMOS33 } [get_ports {lights_ew[2]}] ;# EW Red LED

# =====================================================================
# Pedestrian Traffic Signals (Mapped to Separate LEDs)
# =====================================================================
set_property -dict { PACKAGE_PIN P1    IOSTANDARD LVCMOS33 } [get_ports {lights_ped[0]}] ;# Ped Green (Walk)
set_property -dict { PACKAGE_PIN N3    IOSTANDARD LVCMOS33 } [get_ports {lights_ped[1]}] ;# Ped Red (Halt)
```

---

## 🧬 Yosys Synthesis Automation Script (`yosys_synth.tcl`)

This script directs Yosys to build, analyze, optimize, and synthesize our parameterizable Verilog RTL structure into standard iCE40 cells.

```tcl
# Read design source Verilog file
read_verilog src/verilog/traffic_light_controller.v

# Perform high-level elaboration, analyzing syntax patterns and parameters
hierarchy -top traffic_light_controller

# Apply general hardware optimization passes (dead-node elimination, FSM extraction)
proc
fsm
opt
wreduce

# Map to standard hardware flip-flop gates
techmap
opt

# target synthesis for Lattice iCE40 ultra-low power devices
synth_ice40 -top traffic_light_controller -json build/synth_output.json

# Output cell and gate level execution summary
stat
```
