# Usage (from the repository root):
#   vivado -mode batch -nojournal -nolog -source scripts/build.tcl
# Runs the self-checking testbench (sim/tb_dsp_check.v), then synthesis + implementation,
# writes build/Top_Student.bit, and exits with an error if any step fails or timing is not met.

set root_dir [file normalize [file join [file dirname [info script]] ..]]
set proj_name "SoundDisplay_Project"
set proj_dir  [file join $root_dir build]

file delete -force $proj_dir
create_project $proj_name $proj_dir -part xc7a35tcpg236-1

add_files -fileset sources_1 [glob -directory [file join $root_dir src drivers] *.v]
add_files -fileset sources_1 [glob -directory [file join $root_dir src] *.v]

set mem_files [glob -directory [file join $root_dir mem] *.mem]
add_files -fileset sources_1 $mem_files
set_property file_type {Memory Initialization Files} [get_files $mem_files]

add_files -fileset sim_1 [file join $root_dir sim tb_dsp_check.v]
add_files -fileset constrs_1 [file join $root_dir constraints basys3_audio.xdc]

set_property top Top_Student [current_fileset]
set_property top tb_dsp_check [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {2ms} -objects [get_filesets sim_1]
# The course Oled_Display.v uses 'state' before declaring it; xsim needs --relax.
set_property -name {xsim.compile.xvlog.more_options} -value {--relax} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

proc check_run {run} {
    if {[get_property PROGRESS [get_runs $run]] ne "100%"} {
        puts "ERROR: $run failed: [get_property STATUS [get_runs $run]]"
        exit 1
    }
}

launch_simulation
close_sim -force
set sim_log [file join $proj_dir ${proj_name}.sim sim_1 behav xsim simulate.log]
set fh [open $sim_log r]
set sim_text [read $fh]
close $fh
if {[string first "PROJECT_SIM_PASS" $sim_text] < 0} {
    puts "ERROR: tb_dsp_check did not pass, see $sim_log"
    exit 1
}
puts "SIM=PROJECT_SIM_PASS"

launch_runs synth_1 -jobs 6
wait_on_run synth_1
check_run synth_1

# The game and GUI logic leaves little 100 MHz slack: run the physical optimisation
# passes after placement and after routing.
# Ten apps leave little slack at 100 MHz (FIRE & ICE vertical physics is ~12 logic levels):
# spend more effort in placement and routing.
set_property STEPS.PLACE_DESIGN.ARGS.DIRECTIVE ExtraTimingOpt [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE AggressiveExplore [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE AggressiveExplore [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.ARGS.DIRECTIVE AggressiveExplore [get_runs impl_1]
launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1
check_run impl_1

open_run impl_1
report_timing_summary -max_paths 10 -file [file join $proj_dir timing_summary.rpt]
report_utilization -file [file join $proj_dir utilization.rpt]
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
set bit [file join $proj_dir ${proj_name}.runs impl_1 Top_Student.bit]
file copy -force $bit [file join $proj_dir Top_Student.bit]
puts "WNS=$wns ns  WHS=$whs ns"
puts "BIT_PATH=[file join $proj_dir Top_Student.bit]"
close_project

if {$wns < 0 || $whs < 0} {
    puts "ERROR: timing not met"
    exit 1
}
