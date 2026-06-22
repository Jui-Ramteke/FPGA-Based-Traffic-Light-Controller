# 🚦 FPGA-Based Traffic Light Controller

![Verilog](https://img.shields.io/badge/Language-Verilog-blue.svg)
![FPGA](https://img.shields.io/badge/Platform-FPGA-blue)
![React](https://img.shields.io/badge/Frontend-React-61DAFB?logo=react&logoColor=black)

![System Architecture Dashboard](images/1.png)

## 📖 Overview
This repository contains an academy-grade, full-stack Virtual Laboratory and Verification Platform for an FPGA-Based Traffic Light Controller. It bridges the gap between hardware engineering and modern software development, providing a highly robust "proof of work." The project includes synthesize-ready Verilog RTL and a custom dark-mode React/TypeScript dashboard that visualizes FSM state transitions, tracks logic waveforms, and allows for real-time parameter tuning and AI-assisted design reviews.

## ❓ Problem Statement
Designing reliable traffic control systems requires rigorous timing, failsafe states, and the ability to handle unpredictable, asynchronous inputs (like pedestrian buttons or emergency vehicle sensors) without entering metastable or unsafe states. Physical FPGA testing can be slow and abstract. This project solves that by creating a cycle-accurate, parameterizable Verilog design and pairing it with a high-fidelity visual simulator to verify logic, timing constraints, and hazard conditions before flashing to silicon.

## 🧠 VLSI Concepts Used
* **Synchronous Design Rules:** Utilizing a single master clock domain (`clk`) to avoid skew.
* **Clock Enable Generation:** Deriving a `clk_en` pulse rather than routing gated sub-clocks to maintain Static Timing Analysis (STA) integrity.
* **Metastability Protection:** Implementing 2-stage D-Flip-Flop synchronizer chains on all external asynchronous inputs (buttons, sensors).
* **RTL Synthesis & Mapping:** Writing behavioral code that cleanly maps to target LUTs and Flip-Flops on AMD Xilinx or Lattice architectures.

## 🔄 FSM Design
The core of the controller is a robust Moore/Mealy hybrid Finite State Machine (FSM):
* **Baseline Sequencing:** Cycles through `NS_GREEN` -> `NS_YELLOW` -> `ALL_RED` -> `EW_GREEN` -> `EW_YELLOW` -> `ALL_RED`.
* **Adaptive Sensing:** Skips or extends green phases based on active `sensor_ns` and `sensor_ew` inputs.
* **Pedestrian Latching:** Captures asynchronous walk requests, queueing a safe crossing phase.
* **Emergency Preemption:** Immediately forces a safe transition to an `ALL_RED` state when emergency signals are active.
* **Night Mode (Hazard):** Enters a low-power `ST_NIGHT_WARN` state, blinking caution indicators on a divided clock tick.

## 🏗️ Architecture

![FSM Diagram & Controls](images/2.png)

* **Hardware Layer (Verilog):** * Parameterizable timers for all phases (`NS_GREEN_MAX`, `YELLOW_TIME`, etc.).
    * State registers and combinatorial next-state logic.
    * Input synchronizers and output decoders.
* **Software Simulation Layer (React/TS):** * **4-Way Intersection Simulator:** Visual vector animation of approaching vehicles, pedestrian latches, and active lights.
    * **Digital Logic Analyzer:** Scrolling chronograms emulating GTKWave.
    * **AI Coach:** Integrated Gemini 3.5 Flash advisor for Verilog and synthesis queries.

## 🛠️ Tools Used
* **Simulation & Verification:** Icarus Verilog (`iverilog`, `vvp`), GTKWave.
* **Synthesis:** Yosys Open SYnthesis Suite.
* **Constraints:** AMD Xilinx Vivado (`.xdc`).
* **Frontend UI:** React, TypeScript, Tailwind CSS.
* **AI Integration:** Express.js proxying Google Gemini API.

## 📂 Folder Structure & Artifacts
The workspace provides the following core engineering assets:
* `traffic_light_controller.v`: The primary parameterizable Verilog RTL module.
* `tb_traffic_light_controller.v`: A self-checking testbench stimulating normal operations, sensor bypasses, and emergency states.
* `yosys_synth.tcl`: Synthesis script for mapping RTL to gate-level logic.
* `Basys3_Basics.xdc`: Physical pin mappings for the AMD Artix-7 Basys3 board.

## 💻 How to Simulate

![Project Documentation & Run Guide](images/7.png)

You can run the simulation locally using standard open-source VLSI tools:

1.  **Run Functional Simulation (Icarus Verilog):**
    ```bash
    iverilog -o tlc_sim src/verilog/traffic_light_controller.v src/verilog/tb_traffic_light_controller.v
    vvp tlc_sim
    ```
2.  **View Logic Waveforms:**
    ```bash
    gtkwave tb_traffic_light_controller.vcd
    ```

## 📈 Sample Waveform & Testbench

![Testbench Source](images/4.png)
*(The internal Logic Analyzer mirrors the exact timing behavior found in the generated .vcd files, tracking state changes against `clk_en` pulses).*

## 📸 Screenshots & Workflow

### Synthesizable Verilog Source Review
![Verilog Source](images/3.png)

### Yosys Synthesis & Logical Allocation
![Synthesis Output](images/5.png)

### Artix-7 Constraints (.xdc) Mapping
![Pin Mappings](images/6.png)

## 🚀 Future Improvements
* Implement a camera-based density scaling parameter (adjusting green time based on total vehicle count rather than a simple boolean presence).
* Add a multi-intersection synchronization mode to simulate "green wave" traffic corridors.
* Integrate full Static Timing Analysis (STA) violation reporting directly into the UI.

## 📚 Learning Outcomes
* Mastered the design of complex, failsafe Finite State Machines in Verilog.
* Successfully implemented clock domain crossing techniques (synchronizers) to handle unpredictable real-world inputs.
* Bridged the gap between hardware description and interactive web-based visualization.
* Gained practical experience with physical constraints mapping and synthesis utilizing Yosys and Vivado workflows.

---

# 👩‍💻 Author

### Jui Ramteke

Linkedin:

https://www.linkedin.com/in/jui-ramteke/


Instagram:

https://www.instagram.com/jui_ramteke_/


---

## ⭐ If you found this project useful, please give it a star on GitHub.
