# Step 5: Vitis 2022.2 XSCT build script for kmeans_app
set base_dir [file normalize [file join [file dirname [info script]] ..]]
set build_dir "${base_dir}/build"
set ws_dir   "${build_dir}/vitis_ws"
set xsa_file "${build_dir}/kmeans_system/design_1_wrapper.xsa"
set src_dir  "${base_dir}/sw"

if {![file exists $xsa_file]} {
    set prebuilt_xsa "${base_dir}/prebuilt/design_1_wrapper.xsa"
    if {[file exists $prebuilt_xsa]} {
        set xsa_file $prebuilt_xsa
        puts "Using prebuilt XSA: ${xsa_file}"
    }
}

file mkdir $ws_dir
setws $ws_dir

platform create -name "design_1_wrapper" -hw $xsa_file -out $ws_dir
platform write
domain create -name "standalone_microblaze_0" -display-name "standalone_microblaze_0" -os "standalone" -proc "microblaze_0" -runtime "cpp" -arch "32-bit" -support-app "empty_application"
platform active "design_1_wrapper"
platform generate

app create -name "kmeans_app" -platform "design_1_wrapper" -domain "standalone_microblaze_0" -template {Empty Application(C)}
file copy -force "${src_dir}/kmeans_dataset.h" "${ws_dir}/kmeans_app/src/kmeans_dataset.h"
file copy -force "${src_dir}/main.c"           "${ws_dir}/kmeans_app/src/main.c"
app build -name "kmeans_app"

puts "KMEANS_SW_BUILT_SUCCESSFULLY"
