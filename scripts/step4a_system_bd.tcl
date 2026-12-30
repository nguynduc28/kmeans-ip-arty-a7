# Step 4a: Build & validate full MicroBlaze system with custom kmeans_ip_0
# Target: Arty A7-35 (xc7a35ticsg324-1L), clk_wiz_1 RESET_TYPE = ACTIVE_LOW, 128KB BRAM
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set build_dir "${base_dir}/build"
file mkdir $build_dir
set proj_dir "${build_dir}/kmeans_system"
set repo_dir "${base_dir}/ip_repo"

create_project kmeans_system $proj_dir -part xc7a35ticsg324-1L -force
set_property board_part digilentinc.com:arty-a7-35:part0:1.0 [current_project]
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

set_property ip_repo_paths $repo_dir [current_project]
update_ip_catalog -rebuild
add_files -fileset constrs_1 -norecurse "${base_dir}/constraints/arty_a7_35.xdc"

create_bd_design "design_1"

# 1. Clocking Wizard (Active Low reset directly on board reset, 100 MHz output)
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_1
set_property -dict [list \
    CONFIG.CLK_IN1_BOARD_INTERFACE {sys_clock} \
    CONFIG.PRIM_SOURCE {Single_ended_clock_capable_pin} \
    CONFIG.RESET_BOARD_INTERFACE {reset} \
    CONFIG.RESET_PORT {resetn} \
    CONFIG.RESET_TYPE {ACTIVE_LOW} \
    CONFIG.USE_BOARD_FLOW {true} \
] [get_bd_cells clk_wiz_1]

apply_bd_automation -rule xilinx.com:bd_rule:board -config { Board_Interface {sys_clock} Manual_Source {Auto} } [get_bd_pins clk_wiz_1/clk_in1]
apply_bd_automation -rule xilinx.com:bd_rule:board -config { Board_Interface {reset} Manual_Source {Auto} } [get_bd_pins clk_wiz_1/resetn]

# 2. MicroBlaze (128KB local BRAM, No Cache, No INTC, Debug Only, 100 MHz)
create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze:11.0 microblaze_0
apply_bd_automation -rule xilinx.com:bd_rule:microblaze -config { \
    axi_intc {0} \
    axi_periph {Enabled} \
    cache {None} \
    clk {/clk_wiz_1/clk_out1 (100 MHz)} \
    cores {1} \
    debug_module {Debug Only} \
    ecc {None} \
    local_mem {128KB} \
    preset {None} \
} [get_bd_cells microblaze_0]

set_property -dict [list \
    CONFIG.RESET_BOARD_INTERFACE {reset} \
    CONFIG.USE_BOARD_FLOW {true} \
] [get_bd_cells rst_clk_wiz_1_100M]
if {[llength [get_bd_nets -quiet -of_objects [get_bd_pins rst_clk_wiz_1_100M/ext_reset_in]]] == 0} {
    connect_bd_net [get_bd_ports reset] [get_bd_pins rst_clk_wiz_1_100M/ext_reset_in]
}

# 3. AXI UARTLite (115200 baud on usb_uart)
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0
apply_bd_automation -rule xilinx.com:bd_rule:board -config { Board_Interface {usb_uart} Manual_Source {Auto} } [get_bd_intf_pins axi_uartlite_0/UART]
set_property -dict [list CONFIG.C_BAUDRATE {115200}] [get_bd_cells axi_uartlite_0]

# 4. AXI GPIO 0 (push_buttons_4bits, 4-bit inputs)
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_0
apply_bd_automation -rule xilinx.com:bd_rule:board -config { Board_Interface {push_buttons_4bits} Manual_Source {Auto} } [get_bd_intf_pins axi_gpio_0/GPIO]
set_property -dict [list \
    CONFIG.C_ALL_INPUTS {1} \
    CONFIG.C_GPIO_WIDTH {4} \
] [get_bd_cells axi_gpio_0]

# 5. Custom AXI4-Lite K-Means IP (kmeans_ip_0) + external cluster_led[3:0]
create_bd_cell -type ip -vlnv user.org:user:kmeans_ip:1.0 kmeans_ip_0
create_bd_port -dir O -from 3 -to 0 cluster_led
connect_bd_net [get_bd_pins kmeans_ip_0/cluster_led] [get_bd_ports cluster_led]

# 6. AXI Connection Automation
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { Clk_master {/clk_wiz_1/clk_out1 (100 MHz)} Clk_slave {Auto} Clk_xbar {Auto} Master {/microblaze_0 (Periph)} Slave {/axi_uartlite_0/S_AXI} ddr_seg {Auto} intc_ip {New AXI Interconnect} master_apm {0} } [get_bd_intf_pins axi_uartlite_0/S_AXI]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { Clk_master {/clk_wiz_1/clk_out1 (100 MHz)} Clk_slave {Auto} Clk_xbar {Auto} Master {/microblaze_0 (Periph)} Slave {/axi_gpio_0/S_AXI} ddr_seg {Auto} intc_ip {/microblaze_0_axi_periph} master_apm {0} } [get_bd_intf_pins axi_gpio_0/S_AXI]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { Clk_master {/clk_wiz_1/clk_out1 (100 MHz)} Clk_slave {Auto} Clk_xbar {Auto} Master {/microblaze_0 (Periph)} Slave {/kmeans_ip_0/S00_AXI} ddr_seg {Auto} intc_ip {/microblaze_0_axi_periph} master_apm {0} } [get_bd_intf_pins kmeans_ip_0/S00_AXI]

assign_bd_address
validate_bd_design
save_bd_design

puts "CLK_WIZ_RESET_TYPE: [get_property CONFIG.RESET_TYPE [get_bd_cells clk_wiz_1]]"
puts "PROC_RESET_EXT_HIGH: [get_property CONFIG.C_EXT_RESET_HIGH [get_bd_cells rst_clk_wiz_1_100M]]"
puts "RESET_INV_CELLS: [get_bd_cells -quiet *inv*]"
puts "BD_PORTS: [get_bd_ports]"
puts "ADDR_SEGS:"
foreach seg [get_bd_addr_segs -of_objects [get_bd_addr_spaces microblaze_0/Data]] {
    puts "  $seg  offset=[get_property OFFSET $seg]  range=[get_property RANGE $seg]"
}

set bd_file [get_files design_1.bd]
generate_target all $bd_file
set wrapper_file [make_wrapper -files $bd_file -top]
add_files -norecurse $wrapper_file
set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1
close_project
puts "STEP4A_BD_VALIDATED_OK"
