# Step 1: Standalone kmeans_core Vivado project, OOC synth check & XSIM
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set build_dir "${base_dir}/build"
file mkdir $build_dir
set proj_dir "${build_dir}/kmeans_core_sim"

create_project kmeans_core_sim $proj_dir -part xc7a35ticsg324-1L -force
set_property board_part digilentinc.com:arty-a7-35:part0:1.0 [current_project]
set_property target_language VHDL [current_project]

add_files -norecurse "${base_dir}/ip_repo/kmeans_ip_1_0/hdl/kmeans_core.vhd"
add_files -fileset sim_1 -norecurse "${base_dir}/tb/tb_kmeans_core.vhd"
set_property top kmeans_core [current_fileset]
set_property top tb_kmeans_core [get_filesets sim_1]
set_property file_type {VHDL 2008} [get_files "${base_dir}/tb/tb_kmeans_core.vhd"]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

synth_design -top kmeans_core -part xc7a35ticsg324-1L -mode out_of_context
puts "KMEANS_CORE_SYNTH_OK"
close_design

launch_simulation -simset sim_1 -mode behavioral
puts "STEP1_CORE_SIM_COMPLETE"
close_sim
close_project
