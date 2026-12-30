# Step 3b: Synth check & package custom AXI4-Lite kmeans_ip_1_0 (ADDR_WIDTH=7, cluster_led)
set ip_dir "C:/TKHTN/KMeans_IP/ip_repo/kmeans_ip_1_0"
set tmp_proj "C:/TKHTN/KMeans_IP/edit_kmeans_ip_v1_0"

create_project edit_kmeans_ip_v1_0 $tmp_proj -part xc7a35ticsg324-1L -force
set_property target_language VHDL [current_project]
set_property simulator_language Mixed [current_project]

add_files -norecurse [list \
    "${ip_dir}/hdl/kmeans_core.vhd" \
    "${ip_dir}/hdl/kmeans_ip_v1_0_S00_AXI.vhd" \
    "${ip_dir}/hdl/kmeans_ip_v1_0.vhd" \
]
set_property top kmeans_ip_v1_0 [current_fileset]
update_compile_order -fileset sources_1

synth_design -top kmeans_ip_v1_0 -part xc7a35ticsg324-1L -mode out_of_context
puts "KMEANS_IP_SYNTH_OK"
close_design

set core [ipx::open_core "${ip_dir}/component.xml"]
ipx::merge_project_changes files $core
ipx::merge_project_changes ports $core
ipx::merge_project_changes hdl_parameters $core

# Force/ensure C_S00_AXI_ADDR_WIDTH = 7 on HDL & user parameters if needed
set hdl_aw [ipx::get_hdl_parameters C_S00_AXI_ADDR_WIDTH -of_objects $core]
if {[llength $hdl_aw] > 0} {
    set_property value 7 $hdl_aw
    puts "ADDR_WIDTH_HDL: [get_property value $hdl_aw]"
}
set usr_aw [ipx::get_user_parameters C_S00_AXI_ADDR_WIDTH -of_objects $core]
if {[llength $usr_aw] > 0} {
    set_property value 7 $usr_aw
    puts "ADDR_WIDTH_USR: [get_property value $usr_aw]"
}

# Re-merge ports after setting parameter so AWADDR/ARADDR vector widths are updated
ipx::merge_project_changes ports $core

foreach p {s00_axi_awaddr s00_axi_araddr} {
    set po [ipx::get_ports $p -of_objects $core]
    puts "${p} size_left=[get_property size_left $po] dep=[get_property size_left_dependency $po]"
}

foreach fg_name {xilinx_vhdlsynthesis xilinx_vhdlbehavioralsimulation} {
    set fg [ipx::get_file_groups $fg_name -of_objects $core]
    if {[llength $fg] > 0} {
        puts "FG_${fg_name}: [get_property name [ipx::get_files -of_objects $fg]]"
    }
}

set_property taxonomy {/Basic_Elements} $core
set_property supported_families {artix7 Production} $core

ipx::create_xgui_files $core
ipx::update_checksums $core
ipx::check_integrity $core
ipx::save_core $core

puts "IP_PORTS: [get_property name [ipx::get_ports -of_objects $core]]"
puts "STEP3B_PACKAGED_OK"
close_project
