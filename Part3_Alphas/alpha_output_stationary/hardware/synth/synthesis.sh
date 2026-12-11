#!/usr/bin/env bash
#
# Usage (UCSD LinuxCloud), from anywhere:
#   <this folder>/synthesis.sh                 # maps ../verilog/corelet onto the FPGA
#   SPARSE_NM=1 <this folder>/synthesis.sh     # same, with the SPARSE_NM=1 parameter (2:4 build)
# Reports are written to quartus_reports/ next to this script.

set -euo pipefail

# Load Quartus on UCSD LinuxCloud
module load quartus-19.1

# This script lives in hardware/synth/; the RTL is in hardware/verilog/
VARIANT="$(basename "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)")"
VARIANT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Create synthesis directory
mkdir -p "$VARIANT_DIR/quartus_reports"
cd "$VARIANT_DIR/quartus_reports"

# Remove leftovers from a previous (possibly failed) run
rm -rf db incremental_db output_files
rm -f corelet.qpf corelet.qsf corelet.sdc setup.tcl

# Generate Quartus project configuration
cat > setup.tcl <<'EOF'
package require ::quartus::project

project_new corelet -overwrite

# FPGA device
set_global_assignment -name FAMILY "Cyclone IV GX"
set_global_assignment -name DEVICE EP4CGX150DF31I7AD
set_global_assignment -name TOP_LEVEL_ENTITY corelet
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files

# Add synthesizable RTL files
foreach f [glob ../../verilog/*.v ../../verilog/*.sv] {

    set name [file rootname [file tail $f]]

    # Exclude testbench, external SRAMs and core
    if {[string match "*tb*" $name] ||
        [string match "sram*" $name] ||
        $name eq "core"} {
        continue
    }

    if {[file extension $f] eq ".sv"} {
        set_global_assignment -name SYSTEMVERILOG_FILE $f
    } else {
        set_global_assignment -name VERILOG_FILE $f
    }
}

# Timing constraints
set_global_assignment -name SDC_FILE corelet.sdc

# 2:4 build when run as SPARSE_NM=1 synthesis.sh
if {[info exists ::env(SPARSE_NM)] && $::env(SPARSE_NM) == 1} {
    set_parameter -name SPARSE_NM 1
}

export_assignments
project_close
EOF

# Generate clock constraints (100 MHz target)
cat > corelet.sdc <<'EOF'
create_clock -name clk -period 10.000 [get_ports {clk}]
derive_clock_uncertainty
EOF

# Create project
quartus_sh -t setup.tcl

# Synthesis, placement, routing and timing analysis
quartus_sh --flow compile corelet

# Power analysis with 20% input activity
quartus_pow corelet --no_input_file \
    --default_input_io_toggle_rate=20%

# Copy required Quartus reports
for report in fit flow map pow sta; do
    cp "output_files/corelet.$report.rpt" .
done

# Remove generated compilation files
rm -rf db incremental_db output_files

# Remove generated project configuration
rm -f corelet.qpf corelet.qsf corelet.sdc setup.tcl
rm -f corelet.asm.rpt

echo "Quartus reports generated for $VARIANT"
