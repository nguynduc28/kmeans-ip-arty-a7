# Step 3a: Generate AXI4-Lite peripheral scaffold kmeans_ip v1.0
set base_dir "C:/TKHTN/KMeans_IP"
set ip_proj_dir "${base_dir}/managed_ip_project"
set repo_dir "${base_dir}/ip_repo"

file mkdir $ip_proj_dir
file mkdir $repo_dir

create_project managed_ip_project $ip_proj_dir -part xc7a35ticsg324-1L -force -ip
set_property board_part digilentinc.com:arty-a7-35:part0:1.0 [current_project]
set_property target_language VHDL [current_project]
set_property simulator_language Mixed [current_project]

create_peripheral user.org user kmeans_ip 1.0 -dir $repo_dir
set core [ipx::find_open_core user.org:user:kmeans_ip:1.0]
set_property display_name {kmeans_ip_v1_0} $core
set_property description {2D K-Means int8 Accelerator (4 Centroids + Accumulators)} $core
add_peripheral_interface S00_AXI -interface_mode slave -axi_type lite $core
generate_peripheral -driver $core
write_peripheral $core

set_property ip_repo_paths $repo_dir [current_project]
update_ip_catalog -rebuild
close_project

puts "STEP3A_IP_GENERATED"
