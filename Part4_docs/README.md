# Part4_docs: Reports and poster
<!-- 
## What goes here

The template asks for these four PDFs in this folder:

| Document | File | Status |
|---|---|---|
| Final report | `ECE284_Team_KangsDisciples_Report.pdf` | Not in the repository yet |
| Poster | [ECE284_Team_KangsDisciples_Poster.pdf](ECE284_Team_KangsDisciples_Poster.pdf) | Done |
| Progress report | [ECE284_Team_KangsDisciples_Progress_Report.pdf](ECE284_Team_KangsDisciples_Progress_Report.pdf) | Done |
| FPGA report | `ECE284_Team_KangsDisciples_FPGA_Report.pdf` | Not in the repository yet | -->

<!-- ## FPGA report -->
Results for FPGA report were obtained from the Quartus synthesis reports located in
`Part1_Vanilla/hardware/synth/quartus_reports/`.
<!-- 
### Flow

1. Map `corelet.sv` (not `core.sv`) onto the Cyclone IV GX **EP4CGX150DF31I7AD** with **Quartus Prime 19.1**.
2. Run synthesis and place and route.
3. Read Fmax at the slow corner.
4. Measure power with a **20%** input toggle rate.

The script is [Part1_Vanilla/hardware/synth/synthesis.sh](../Part1_Vanilla/hardware/synth/synthesis.sh), and its reports are in [Part1_Vanilla/hardware/synth/quartus_reports/](../Part1_Vanilla/hardware/synth/quartus_reports/).

### Numbers from the vanilla reports

| Parameter | Value | Source |
|---|---|---|
| Quartus version | 19.1.0 Build 670 Lite | `corelet.fit.rpt` |
| Device | EP4CGX150DF31I7AD | `corelet.fit.rpt` |
| Fmax (Slow 1200mV 100C model) | 115.09 MHz | `corelet.sta.rpt` |
| Core dynamic thermal power | 218.37 mW | `corelet.pow.rpt` |
| Total thermal power | 508.65 mW | `corelet.pow.rpt` |
| Logic elements | 17,134 / 149,760 (11%) | `corelet.fit.rpt` |
| Registers | 12,098 | `corelet.fit.rpt` |
| Total operations | 128 per cycle (8 × 8 MACs, 2 operations each) | |
| GOPs/s | 128 × 115.09 MHz = 14.73 | |
| TOPs/W | 14.73 ÷ 218.37 mW = 0.067 | | -->
