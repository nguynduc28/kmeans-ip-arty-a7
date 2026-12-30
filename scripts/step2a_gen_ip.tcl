# Step 2a (Initial IP scaffold only - guarded):
# NOTE: Custom RTL, 25-register AXI4-Lite slave, and patched driver/Makefile
# already exist in ip_repo/kmeans_ip_1_0. Skip this script during normal
# reproduction and run step2b_package_ip.tcl directly unless regenerating
# a blank template intentionally.
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set build_dir "${base_dir}/build"
set ip_proj_dir "${build_dir}/managed_ip_project"
set repo_dir "${base_dir}/ip_repo"
set existing_xml "${repo_dir}/kmeans_ip_1_0/component.xml"

set force_gen [expr {[info exists ::env(FORCE_GEN_IP)] && $::env(FORCE_GEN_IP) eq "1"}]
if {!$force_gen && [llength $argv] > 0 && [lindex $argv 0] eq "--force"} {
    set force_gen 1
}

if {[file exists $existing_xml] && !$force_gen} {
    puts "ABORT: Custom IP already exists at ${existing_xml}."
    puts "Running create_peripheral/write_peripheral would overwrite custom VHDL and driver."
    puts "Use step2b_package_ip.tcl to repackage, or pass --force / FORCE_GEN_IP=1."
    return -code error "Guarded step2a_gen_ip.tcl to protect existing custom IP"
}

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

puts "STEP2A_IP_GENERATED"
