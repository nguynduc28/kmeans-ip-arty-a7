# Step 6: Vitis 2022.2 XSCT build script for kmeans_app
set base_dir "C:/TKHTN/KMeans_IP"
set ws_dir   "${base_dir}/vitis_ws"
set xsa_file "${base_dir}/kmeans_system/design_1_wrapper.xsa"
set src_dir  "${base_dir}/src_sw"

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
