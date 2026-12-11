package require ::quartus::project

project_new corelet -overwrite

# FPGA device
set_global_assignment -name FAMILY "Cyclone IV GX"
set_global_assignment -name DEVICE EP4CGX150DF31I7AD
set_global_assignment -name TOP_LEVEL_ENTITY corelet
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files

# Add synthesizable RTL files
foreach f [glob -nocomplain ../verilog/*.v ../verilog/*.sv] {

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

export_assignments
project_close
