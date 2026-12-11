set SPARSE_NM "1"
set ROW "16"
set CTRL_OPT "127"
set VIRTUAL_CTRL_PINS "1"
package require ::quartus::project

project_new corelet -overwrite

set_global_assignment -name FAMILY "Cyclone IV GX"
set_global_assignment -name DEVICE EP4CGX150DF31I7AD
set_global_assignment -name TOP_LEVEL_ENTITY corelet
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files

foreach f [glob -nocomplain ../verilog/*.v ../verilog/*.sv] {
    set name [file rootname [file tail $f]]
    # Exclude testbenches, external SRAMs, core, and core_ctrl (wrapper around core)
    if {[string match "*tb*" $name] ||
        [string match "sram*" $name] ||
        $name eq "core" || $name eq "core_ctrl"} {
        continue
    }
    if {[file extension $f] eq ".sv"} {
        set_global_assignment -name SYSTEMVERILOG_FILE $f
    } else {
        set_global_assignment -name VERILOG_FILE $f
    }
}

set_global_assignment -name SDC_FILE corelet.sdc

if {$SPARSE_NM ne ""} { set_parameter -name SPARSE_NM $SPARSE_NM }
if {$ROW ne ""}       { set_parameter -name row $ROW }
if {$CTRL_OPT ne ""}  { set_parameter -name CTRL_OPT $CTRL_OPT }

if {$VIRTUAL_CTRL_PINS == 1} {
    set_instance_assignment -name VIRTUAL_PIN ON -to cfg_*
    set_instance_assignment -name VIRTUAL_PIN ON -to man_*
    # controller -> SRAM control: on-die in a real chip (SRAMs sit next to corelet); also needed
    # for the row=16 2:4 build to fit (486 pins > 462 usable 2.5 V I/O pins otherwise)
    set_instance_assignment -name VIRTUAL_PIN ON -to xmem_*
    set_instance_assignment -name VIRTUAL_PIN ON -to pmem_*
    set_instance_assignment -name VIRTUAL_PIN ON -to sfu_wb
}

export_assignments
project_close
