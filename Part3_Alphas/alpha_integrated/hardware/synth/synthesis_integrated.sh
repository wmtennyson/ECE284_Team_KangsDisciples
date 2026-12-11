#!/usr/bin/env bash
#
# Quartus flow for the integrated build (UCSD LinuxCloud). Run from anywhere:
#   Part3_Alphas/alpha_integrated/hardware/synth/synthesis_integrated.sh               # dense  -> dense_reports/
#   SPARSE_NM=1 ROW=16 Part3_Alphas/alpha_integrated/hardware/synth/synthesis_integrated.sh  # 2:4 -> sparse_reports/
# Optional: CTRL_OPT=<0..511> sets the controller option mask (reports used 511).
# RTL is read from ../verilog relative to this script.

set -euo pipefail

variant_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export RTL_DIR="$(cd "$variant_dir/../verilog" && pwd)"
variant="$(basename "$(cd "$variant_dir/../.." && pwd)")"
export SPARSE_NM="${SPARSE_NM:-0}"
export ROW="${ROW:-}"
export CTRL_OPT="${CTRL_OPT:-}"
if [[ $SPARSE_NM == 1 ]]; then
    report_dir="$variant_dir/sparse_reports"
else
    report_dir="$variant_dir/dense_reports"
fi

if [[ ! $SPARSE_NM =~ ^[01]$ || ( -n $ROW && ! $ROW =~ ^[1-9][0-9]*$ ) ||
      ( -n $CTRL_OPT && ! $CTRL_OPT =~ ^(0|[1-9][0-9]{0,2})$ ) ]]; then
    echo "Expected SPARSE_NM=0 or 1, a positive ROW and CTRL_OPT between 0 and 511." >&2
    exit 2
fi
if [[ -n $CTRL_OPT ]] && (( CTRL_OPT > 511 )); then
    echo "CTRL_OPT exceeds the nine-bit controller mask (511)." >&2
    exit 2
fi
if [[ $SPARSE_NM == 1 && -n $ROW ]] && (( ROW % 4 != 0 )); then
    echo "2:4 sparsity requires ROW to be a multiple of four." >&2
    exit 2
fi
if [[ -n $CTRL_OPT && ! -f "$RTL_DIR/ctrl.sv" ]]; then
    echo "This variant has no ctrl.sv for CTRL_OPT." >&2
    exit 2
fi

if ! command -v quartus_sh >/dev/null; then module load quartus-19.1; fi

# Compile in a fresh directory. Preserve it for diagnosis if any stage fails.
build_dir=$(mktemp -d "$variant_dir/.quartus-build.XXXXXX")
cd "$build_dir"
echo "Compiling $variant in $build_dir"
echo "SPARSE_NM=$SPARSE_NM ROW=${ROW:-RTL default} CTRL_OPT=${CTRL_OPT:-RTL default}"

cat > setup.tcl <<'TCL'
package require ::quartus::project
project_new corelet -overwrite
set_global_assignment -name FAMILY "Cyclone IV GX"
set_global_assignment -name DEVICE EP4CGX150DF31I7AD
set_global_assignment -name TOP_LEVEL_ENTITY corelet
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files
foreach f [lsort [glob -directory $::env(RTL_DIR) *.v *.sv]] {
    set name [file rootname [file tail $f]]
    if {[string match "*tb*" $name] || [string match "sram*" $name] ||
        $name eq "core" || $name eq "core_ctrl"} { continue }
    if {[file extension $f] eq ".sv"} {
        set_global_assignment -name SYSTEMVERILOG_FILE $f
    } else {
        set_global_assignment -name VERILOG_FILE $f
    }
}
set_global_assignment -name SDC_FILE corelet.sdc
if {$::env(SPARSE_NM) == 1 || [file exists [file join $::env(RTL_DIR) ctrl.sv]]} {
    set_parameter -name SPARSE_NM $::env(SPARSE_NM)
}
if {$::env(ROW) ne ""}      { set_parameter -name row $::env(ROW) }
if {$::env(CTRL_OPT) ne ""} { set_parameter -name CTRL_OPT $::env(CTRL_OPT) }

# Match the repository's controller-only pin mapping for this corelet build.
if {[file exists [file join $::env(RTL_DIR) ctrl.sv]]} {
    foreach port {cfg_* man_* xmem_* pmem_* sfu_wb} {
        set_instance_assignment -name VIRTUAL_PIN ON -to $port
    }
}
export_assignments
project_close
TCL

cat > corelet.sdc <<'SDC'
create_clock -name clk -period 10.000 [get_ports {clk}]
derive_clock_uncertainty
SDC

quartus_sh -t setup.tcl
quartus_sh --flow compile corelet
quartus_pow corelet --no_input_file --default_input_io_toggle_rate=20%

reports=(output_files/corelet.{fit,flow,map,pow,sta}.rpt)
for report in "${reports[@]}"; do
    if [[ ! -s $report ]]; then
        echo "Missing or empty report: $build_dir/$report" >&2
        exit 1
    fi
done
mkdir -p "$report_dir"
cp "${reports[@]}" corelet.qsf corelet.sdc "$report_dir/"
cd "$variant_dir"
rm -rf -- "$build_dir"
echo "Quartus reports: $report_dir"
