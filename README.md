# kmeans_ip: Bộ tăng tốc phân cụm K-Means 2D INT8 trên FPGA Arty A7-35T

Đồ án học phần **Thiết kế hệ thống nhúng**, Khoa Điện tử – Vi mạch, Học viện Kỹ thuật Mật mã.

- Sinh viên thực hiện: Nguyễn Trung Đức (`DT070111`)
- Giảng viên hướng dẫn: ThS. Nguyễn Thanh Ngọc
- Phần cứng: Digilent Arty A7-35T (`xc7a35ticsg324-1L`, `100 MHz`), MicroBlaze (128 KB BRAM, AXI4-Lite, UART 115200 baud)
- Kho lưu trữ: https://github.com/nguynduc28/kmeans-ip-arty-a7

## Tổng quan kiến trúc

Khối IP `kmeans_ip` thực hiện gán cụm K-Means 2D cho 4 tâm cụm biểu diễn số nguyên có dấu `int8` ($[-128, 127]^2$). Thay cho khoảng cách Euclid chứa phép khai căn bậc hai, lõi tính bình phương khoảng cách không dấu 18 bit ($d_k^2 = \Delta x_k^2 + \Delta y_k^2 \le 130\,050$) và ưu tiên chỉ số cụm nhỏ hơn (`<=`, $C_0 < C_1 < C_2 < C_3$) khi bằng khoảng cách.

- Lõi pipeline 3 tầng (`ip_repo/kmeans_ip_1_0/hdl/kmeans_core.vhd`): độ trễ 3 chu kỳ xung nhịp (`30 ns` ở `100 MHz`), thông lượng luồng `1 điểm/chu kỳ`, đóng timing với `WNS = +0,010 ns` (sửa lỗi `-0,580 ns` ở bản 2 tầng).
- Giao diện AXI4-Lite 25 thanh ghi (`0x00`..`0x60`): ghi 4 tâm cụm `CENTROID0..3`, thanh ghi điều khiển `CTRL` có bit tự xóa `clear_acc` (W1P), đọc kết quả `RESULT`, `MIN_DIST2`, `DIST2_0..3` và 13 thanh ghi tích lũy 32 bit (`sum_x`, `sum_y`, `cnt`, `total_pts`) để MicroBlaze cập nhật tâm trên chip.
- Ngõ ra `cluster_led[3:0]`: nối trực tiếp ra 4 LED `LD4..LD7` (`H5, J5, T9, T10`) trên kit Arty A7-35T.

## Kết quả kiểm chứng

| Hạng mục | Kết quả đo / kiểm chứng |
|---|---|
| Mô hình tham chiếu Python (`seed=42`) | Khớp nhãn `120/120 (100,00%)` giữa `float64` và `int8`; điểm hòa `(-2,-61)` cho $d_0^2 = d_1^2 = 4357 \rightarrow C_0$ |
| Mô phỏng lõi RTL (`tb_kmeans_core.vhd`) | `KMEANS_CORE_TB_ALL_PASSED` (7 kịch bản tại `406 ns`), biên cực trị `dist2_0 = 130050` |
| Mô phỏng bus (`kmeans_ip_tb.sv` + AXI VIP) | `KMEANS_IP_AXI_VIP_ALL_PASSED`, `errors = 0` tại `3445 ns` |
| Tài nguyên toàn chip (`xc7a35ticsg324-1L`) | `2.890 LUT (13,89%)`, `2.321 FF (5,58%)`, `32 BRAM36 (64,00%)`, `0 DSP` |
| Tài nguyên riêng `kmeans_ip_0` (OOC Synth) | `1.465 LUT (7,04%)`, `942 FF (2,26%)`, `213 CARRY4`, `0 BRAM`, `0 DSP` |
| Thời gian tĩnh STA (`100 MHz`, `T = 10 ns`) | `WNS = +0,010 ns`, `WHS = +0,022 ns`, `0/8.025` điểm lỗi |
| Công suất ước tính (`report_power`, Low conf.) | `0,197 W` tổng (`Dynamic 0,135 W`, `Static 0,063 W`; riêng `kmeans_ip_0 = 0,007 W`), $T_j = 25,9\,^\circ\text{C}$ |
| Firmware Vitis (`kmeans_app.elf`) | `18.720 bytes` (`14,3%` của 128 KB BRAM), 0 cảnh báo biên dịch |
| Thực nghiệm bo mạch Arty A7-35T (`COM15`) | `[Test 1] PASSED`, `[Test 2] 128/128` + Accumulators PASSED, `[Test 3]` hội tụ ở vòng 2, Python PC UART khớp `6/6` |

## Cấu trúc thư mục

```text
kmeans-ip-arty-a7/
├── constraints/          # Ràng buộc chân LED LD4..LD7 (arty_a7_35.xdc)
├── docs/                 # Báo cáo PDF hoàn chỉnh (BaoCao_KMeans_IP_DT070111.pdf)
├── ip_repo/              # Custom IP kmeans_ip_v1_0 (VHDL RTL, AXI4-Lite, driver C)
├── prebuilt/             # File nạp sẵn: design_1_wrapper.bit, .xsa, kmeans_app.elf
├── python/               # train_kmeans.py (sinh golden header & biểu đồ) và pc_uart_demo.py
├── report_latex/         # Mã nguồn báo cáo XeLaTeX (chuong/, sodo/, hinh/, fonts/)
├── reports/              # Báo cáo Vivado 2022.2: utilization, timing, power
├── scripts/              # Kịch bản Tcl & XSCT (dùng đường dẫn tương đối, tạo kết quả vào build/)
├── sw/                   # Firmware C (main.c, kmeans_dataset.h)
└── tb/                   # Testbench VHDL core & SystemVerilog AXI VIP
```

## Tái lập nhanh

1. Sinh dữ liệu kiểm chứng và biểu đồ Python:
   ```bash
   python python/train_kmeans.py
   ```
2. Mô phỏng và tổng hợp hệ thống bằng Vivado 2022.2 Tcl Shell (tất cả kịch bản dùng đường dẫn tương đối và ghi dự án tạm vào `build/`):
   - Chạy lần lượt `scripts/step1_core_sim.tcl` -> `scripts/step2b_package_ip.tcl` -> `scripts/step3_axi_vip_sim.tcl` để kiểm chứng lõi và gói IP.
   - Bỏ qua `scripts/step2a_gen_ip.tcl` (tệp này chỉ tạo khung IP rỗng ban đầu và đã được khóa tránh ghi đè gói IP sẵn có trong `ip_repo/`).
   - Chạy `scripts/step4a_system_bd.tcl` -> `scripts/step4b_system_build.tcl` -> `xsct scripts/build_sw.tcl` để tạo bitstream và `.elf`.
3. Chạy thử UART trực tiếp với bo mạch Arty A7-35T (sau khi nạp `prebuilt/design_1_wrapper.bit` và `prebuilt/kmeans_app.elf`):
   ```bash
   python python/pc_uart_demo.py --port COM15 --send-batch
   ```
4. Biên dịch lại báo cáo LaTeX (MiKTeX / TeX Live với XeLaTeX):
   ```bash
   cd report_latex && build_pdf.bat
   ```
