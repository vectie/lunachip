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
puts $log {TV31 post-route recovery from fully routed checkpoint. Fixed clocks, constraints and acceptance.}
set_param general.maxThreads 4
open_checkpoint $checkpoint
if {[get_property PART [current_design]] ne "xc7k325tffg900-2"} {error {wrong device}}
if {[lindex [exec sha256sum $checkpoint] 0] ne {5e97fc614b4573d2af68e2d15ba3e312328463f3c268bf4b97172270b24dbe17}} {error {exact routed TV31 checkpoint required}}
if {![report_route_status -boolean_check ROUTED_FULLY]} {error {incomplete input route}}
set prior [file dirname $checkpoint]
set identity [exec sha256sum $bundle/SHA256SUMS]
if {$identity ni [split [contents $prior/frequency.txt] "\n"]} {error {bundle changed}}
if {[file exists $prior/BUILD_COMPLETE]} {error {prior route already qualified}}
foreach pass {before after} {
 if {$pass eq "after"} {phys_opt_design -directive AggressiveExplore}
 foreach delay {max min} {
  set path [get_timing_paths -delay_type $delay -max_paths 1]
  if {[llength $path]!=1} {error {missing timing}}
  puts $log "$pass $delay SLACK=[get_property SLACK $path] FROM=[get_property STARTPOINT_PIN $path] TO=[get_property ENDPOINT_PIN $path]"
 }
 flush $log
 report_timing_summary -max_paths 4 -file $pass-summary.rpt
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