# Step 4b: Synthesis, Implementation, Bitstream & Export design_1_wrapper.xsa
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set proj_dir "${base_dir}/build/kmeans_system"
open_project "${proj_dir}/kmeans_system.xpr"

launch_runs synth_1 -jobs 8
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    error "Synthesis failed"
}

launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    error "Implementation/Bitstream failed"
}

write_hw_platform -fixed -include_bit -force -file "${proj_dir}/design_1_wrapper.xsa"
puts "STEP4B_HW_COMPLETE"
close_project
