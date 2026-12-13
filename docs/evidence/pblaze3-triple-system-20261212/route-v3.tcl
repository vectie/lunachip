if {[version -short] ne "2026.1" || $argc!=3} {error {SOURCE_BUNDLE OPTIMIZED_CHECKPOINT FRESH_OUTPUT}}
lassign $argv bundle checkpoint output
foreach v {bundle checkpoint output} {set $v [file normalize [set $v]]}
if {[file exists $output]} {error {fresh output required}}
proc contents {p} {set f [open $p]; try {return [read $f]} finally {close $f}}
cd $bundle; exec sha256sum --quiet -c SHA256SUMS
set recipe [contents $bundle/build.tcl]
source $bundle/pcie-gates.tcl
foreach name {exact_property same_physical_net physical_clock_guard} {
 set at [string first "proc $name " $recipe]; set body ""
 if {$at<0} {error "missing guard $name"}
 foreach line [split [string range $recipe $at end] "\n"] {append body $line "\n"; if {[info complete $body]} {break}}
 eval $body
}
file mkdir $output; cd $output
set log [open frequency.txt {WRONLY CREAT EXCL}]
puts $log [exec sha256sum $bundle/SHA256SUMS $checkpoint [file normalize [info script]]]
puts $log {Ordinary placement from completed synthesis/optimization; no incremental-license feature.}
set_param general.maxThreads 4
open_checkpoint $checkpoint
if {[get_property PART [current_design]] ne "xc7k325tffg900-2"} {error {wrong device}}
if {[lindex [exec sha256sum $checkpoint] 0] ne {5fbbafd324c2ec44fa9eeb22f057aa73eeddfbd59b8e54ac65d54f9e86fa8de3}} {error {exact adaptive optimized checkpoint required}}
set base {pblaze3_i/weight_width/inst/gen_downsizer.gen_simple_downsizer.axi_downsizer_inst/USE_READ.read_data_inst}
set selected {}
foreach name {next_word0_carry next_word0_carry__0} {
 set cell [get_cells -quiet $base/$name]
 if {[llength $cell]!=1 || [get_property REF_NAME $cell] ne {CARRY4} || [get_property DONT_TOUCH $cell] ni {{} 0 false FALSE}} {error {exact unfixed two-cell carry chain required}}
 lappend selected $cell
}
set allcarry [get_cells -hier -filter {REF_NAME == CARRY4}]
set before [llength $allcarry]
foreach cell $allcarry {
 set property [get_property CARRY_REMAP $cell]
 if {$property ni {{} 0}} {error {unexpected prior carry remapping property}}
}
set sequential [llength [get_cells -hier -filter {IS_SEQUENTIAL == 1}]]
puts $log "E141_DDR_CARRY_REMAP selected=$selected carry_before=$before sequential_before=$sequential"; flush $log
set_property CARRY_REMAP 2 $selected
opt_design -property_opt_only
foreach name {next_word0_carry next_word0_carry__0} {
 if {[llength [get_cells -quiet $base/$name]]} {error {selected carry cell was not remapped}}
}
set after [llength [get_cells -hier -filter {REF_NAME == CARRY4}]]
set sequential_after [llength [get_cells -hier -filter {IS_SEQUENTIAL == 1}]]
if {$after!=$before-2 || $sequential_after!=$sequential} {error {unexpected remapping scope or sequential change}}
puts $log "DDR_CARRY_REMAP_SCOPE_PASS carry_after=$after sequential_after=$sequential_after"; flush $log
write_checkpoint carry-remapped.dcp
physical_clock_guard $log
# opt_design already removes the three unused synthesis-only reset loads.
pblaze_assert_transport_reset_boundary routed $log
# Read-only inspection before placement; never a timing acceptance gate.
set af [open alignment-netlist.txt {WRONLY CREAT EXCL}]
puts $af [exec sha256sum $checkpoint $bundle/SHA256SUMS]
foreach family {current_word next_word cmd_step cmd_mask} {
 set cells [get_cells -quiet -hierarchical -filter "NAME =~ *weight_width*read_data_inst*$family*"]
 puts $af "FAMILY name=$family count=[llength $cells]"
 foreach c $cells {puts $af "CELL name=$c ref=[get_property REF_NAME $c]"}
}
for {set i 0} {$i<7} {incr i} {
 set name [format {pblaze3_i/weight_width/inst/s_axi_araddr[%d]} $i]
 set pin [get_pins -quiet $name]
 puts $af "AR_BIT index=$i pin=$pin"
 if {[llength $pin]!=1} {continue}
 set net [get_nets -top_net_of_hierarchical_group -segments -of_objects $pin]
 puts $af "AR_NET index=$i net=$net"
 foreach driver [get_pins -leaf -of_objects [get_nets -segments $net] -filter {DIRECTION == OUT}] {
  puts $af "AR_DRIVER index=$i pin=$driver ref=[get_property REF_NAME [get_cells -of_objects $driver]]"
 }
}
puts $af {READ_ONLY_ALIGNMENT_NETLIST_INSPECTION}; close $af
report_utilization -hierarchical -file preplace-utilization.rpt
# The routed violations are dominated by wire delay between the AXI
# command queue and width-converter data enables. Keep each complete
# interface together during ordinary placement. No logic or clocks change.
set inventory_before [lsort [get_cells -hier -filter {IS_PRIMITIVE == 1}]]
foreach {name hierarchy region minimum_sites} {
 ctx16_weight {pblaze3_i/weight_width} {SLICE_X75Y50:SLICE_X104Y99} 1000
 ctx16_host {pblaze3_i/memory/s00_couplers/auto_us pblaze3_i/host_clock} {SLICE_X44Y0:SLICE_X78Y49} 1200
} {
 set cells {}
 foreach path $hierarchy {
  set c [get_cells -quiet $path]
  if {[llength $c]!=1 || [get_property IS_PRIMITIVE $c]} {error "missing exact interface $path"}
  lappend cells $c
 }
 set pb [create_pblock $name]
 resize_pblock $pb -add $region
 set_property IS_SOFT false $pb
 add_cells_to_pblock $pb $cells
 set sites [get_sites -of_objects $pb -filter {SITE_TYPE =~ SLIC*}]
 if {[llength $sites]<$minimum_sites} {error "insufficient observed sites for $name"}
 puts $log "INTERFACE_FLOORPLAN name=$name hierarchy=$hierarchy region=$region slice_sites=[llength $sites]"
}
if {[lsort [get_cells -hier -filter {IS_PRIMITIVE == 1}]] ne $inventory_before} {error {floorplan changed logical inventory}}
foreach pb [get_pblocks ctx16_*] {
 report_utilization -pblocks $pb -file $pb-capacity.rpt
}
flush $log
place_design -help
puts $log {Placement-only trial: AltSpreadLogic_high addresses measured level5 bridge congestion. Same optimized DCP, RTL, clocks, interface pblocks and full physical acceptance.}
flush $log
place_design -directive AltSpreadLogic_high
write_checkpoint placed.dcp
phys_opt_design -directive AggressiveExplore
set core_clock [get_clocks -of_objects [get_pins pblaze3_i/clocks/clk_core]]
if {[llength $core_clock]!=1} {error {one scheduler clock required}}
report_timing -group $core_clock -max_paths 64 -file core-before-replication.rpt
report_high_fanout_nets -max_nets 50 -file issue-clock-high-fanout.rpt
write_checkpoint refined.dcp
route_design -directive Explore
write_checkpoint first-routed.dcp
report_timing_summary -max_paths 16 -file first-routed-timing.rpt
set setup [get_timing_paths -delay_type max -max_paths 1]
set hold [get_timing_paths -delay_type min -max_paths 1]
if {[llength $setup]!=1 || [llength $hold]!=1} {error {missing first-route timing}}
if {[get_property SLACK $setup]<0 || [get_property SLACK $hold]<0} {
 puts $log {Applying the qualified post-route retiming recipe; full acceptance remains required.}; flush $log
 phys_opt_design -directive AlternateFlowWithRetiming
}
write_checkpoint routed-candidate.dcp
report_timing -max_paths 32 -file worst-setup.rpt
report_timing -delay_type min -max_paths 16 -file worst-hold.rpt
report_utilization -hierarchical -file utilization.rpt
if {![report_route_status -boolean_check ROUTED_FULLY]} {error {incomplete final route}}
foreach {pin period} {pblaze3_i/clocks/clk_core 7.500 pblaze3_i/clocks/clk_mac 3.541666666666667 pblaze3_i/mig/ui_clk 5.000 pblaze3_i/xdma/axi_aclk 4.000} {
 set c [get_clocks -of_objects [get_pins $pin]]
 if {[llength $c]!=1 || abs([get_property PERIOD $c]-$period)>0.00051} {error {fixed clock changed}}
}
foreach delay {max min} {
 set p [get_timing_paths -delay_type $delay -max_paths 1]
 puts $log "$delay SLACK=[get_property SLACK $p] FROM=[get_property STARTPOINT_PIN $p] TO=[get_property ENDPOINT_PIN $p]"
 flush $log
 if {[llength $p]!=1 || [get_property SLACK $p]<0} {error "$delay timing failed"}
}
physical_clock_guard $log
pblaze_assert_transport_reset_boundary routed $log
puts $log {ACCEPT MAC_HZ=282352941 SCHEDULER_HZ=133333333 MIG_UI_HZ=200000000}
close $log
write_checkpoint accepted.dcp
set final [string first {report_utilization -hierarchical -file utilization.rpt} $recipe]
if {$final<0} {error {finalization missing}}
eval [string range $recipe $final end]