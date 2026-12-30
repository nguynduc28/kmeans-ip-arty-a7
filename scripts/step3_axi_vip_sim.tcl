# Step 3: Build AXI VIP testbench project and run XSIM
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set build_dir "${base_dir}/build"
file mkdir $build_dir
set proj_dir "${build_dir}/kmeans_ip_sim"
set repo_dir "${base_dir}/ip_repo"

create_project kmeans_ip_sim $proj_dir -part xc7a35ticsg324-1L -force
set_property board_part digilentinc.com:arty-a7-35:part0:1.0 [current_project]
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

set_property ip_repo_paths $repo_dir [current_project]
update_ip_catalog -rebuild

create_bd_design "design_1"

create_bd_cell -type ip -vlnv xilinx.com:ip:axi_vip:1.1 axi_vip_0
set_property -dict [list \
    CONFIG.ADDR_WIDTH {32} \
    CONFIG.DATA_WIDTH {32} \
    CONFIG.INTERFACE_MODE {MASTER} \
    CONFIG.PROTOCOL {AXI4LITE} \
] [get_bd_cells axi_vip_0]

create_bd_cell -type ip -vlnv user.org:user:kmeans_ip:1.0 kmeans_ip_0
connect_bd_intf_net [get_bd_intf_pins axi_vip_0/M_AXI] [get_bd_intf_pins kmeans_ip_0/S00_AXI]

make_bd_pins_external [get_bd_pins axi_vip_0/aclk]
connect_bd_net [get_bd_ports aclk_0] [get_bd_pins kmeans_ip_0/s00_axi_aclk]
set_property CONFIG.FREQ_HZ 100000000 [get_bd_ports aclk_0]

make_bd_pins_external [get_bd_pins axi_vip_0/aresetn]
connect_bd_net [get_bd_ports aresetn_0] [get_bd_pins kmeans_ip_0/s00_axi_aresetn]

make_bd_pins_external [get_bd_pins kmeans_ip_0/cluster_led]

assign_bd_address -target_address_space /axi_vip_0/Master_AXI [get_bd_addr_segs kmeans_ip_0/S00_AXI/S00_AXI_reg] -offset 0xC0000000 -range 64K

validate_bd_design
save_bd_design
puts "VIP_BD_PORTS: [get_bd_ports]"

set bd_file [get_files design_1.bd]
generate_target all $bd_file
set wrapper_file [make_wrapper -files $bd_file -top]
add_files -norecurse $wrapper_file
set_property top design_1_wrapper [current_fileset]

add_files -fileset sim_1 -norecurse "${base_dir}/tb/kmeans_ip_tb.sv"
set_property top kmeans_ip_tb [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

launch_simulation -simset sim_1 -mode behavioral
puts "STEP3_VIP_SIM_COMPLETE"
close_sim
close_project
