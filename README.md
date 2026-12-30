# kmeans_ip — Bộ tăng tốc phần cứng phân cụm K-Means 2D INT8 trên FPGA Arty A7-35T

Đồ án học phần **Thiết kế hệ thống nhúng** — Khoa Điện tử – Vi mạch, Học viện Kỹ thuật Mật mã.

- **Sinh viên thực hiện:** Nguyễn Trung Đức (`DT070111`)
- **Giảng viên hướng dẫn:** ThS. Nguyễn Thanh Ngọc
- **Nền tảng phần cứng:** Digilent Arty A7-35T (`xc7a35ticsg324-1L`, `100 MHz`), MicroBlaze (128 KB BRAM, AXI4-Lite, UART 115200 baud)
- **Kho lưu trữ:** https://github.com/nguynduc28/kmeans-ip-arty-a7

---

## Tổng quan kiến trúc

Khối IP `kmeans_ip` thực hiện phân cụm K-Means 2D với $K = 4$ tâm cụm biểu diễn số nguyên có dấu `int8` ($[-128, 127]^2$). Thay cho khoảng cách Euclid chứa phép khai căn bậc hai, lõi phần cứng tính bình phương khoảng cách Euclid không dấu 18 bit ($d_k^2 = \Delta x_k^2 + \Delta y_k^2 \le 130\,050 < 2^{18}-1$) và quy ước phá hòa theo chỉ số nhỏ nhất (`<=`, ưu tiên $C_0 < C_1 < C_2 < C_3$).

Điểm nổi bật của thiết kế:
- **Kiến trúc Pipeline 3 tầng (`rtl/kmeans_core.vhd`):** độ trễ 3 chu kỳ xung nhịp (`30 ns` @ `100 MHz`), thông lượng luồng liên tục `1 điểm/chu kỳ`, đóng timing với `WNS = +0,010 ns` (khắc phục hoàn toàn lỗi `-0,580 ns` của bản 2 tầng).
- **25 thanh ghi AXI4-Lite (`0x00`..`0x60`):** nạp 4 tâm cụm `CENTROID0..3`, điều khiển `CTRL` (tự xóa xung `clear_acc` W1P), đọc `RESULT`, `MIN_DIST2`, 4 giá trị `DIST2_0..3`, và 13 thanh ghi tích lũy 32 bit (`sum_x`, `sum_y`, `cnt` cho 4 cụm + `total_pts`) phục vụ cập nhật tâm cụm trực tiếp trên chip.
- **Đầu ra LED vật lý (`cluster_led[3:0]`):** ánh xạ one-hot trực tiếp ra `LD4..LD7` (`H5, J5, T9, T10`) trên kit Arty A7-35T.

---

## Kết quả đã kiểm chứng

| Hạng mục | Kết quả đo / kiểm chứng |
|---|---|
| Mô hình tham chiếu Python (`seed=42`) | Khớp nhãn `120/120 (100,00%)` giữa `float64` và `int8`; điểm hòa `(-2,-61)` cho $d_0^2 = d_1^2 = 4357 \rightarrow C_0$ |
| Mô phỏng lõi RTL (`tb_kmeans_core.vhd`) | `KMEANS_CORE_TB_ALL_PASSED` (7/7 kịch bản @ `406 ns`), góc cực trị `dist2_0 = 130050` |
| Mô phỏng bus (`kmeans_ip_tb.sv` + AXI VIP) | `KMEANS_IP_AXI_VIP_ALL_PASSED`, `errors = 0` @ `3445 ns` |
| Tài nguyên toàn chip (`xc7a35ticsg324-1L`) | `2.890 LUT (13,89%)`, `2.321 FF (5,58%)`, `32 BRAM36 (64,00%)`, `0 DSP` |
| Tài nguyên riêng `kmeans_ip_0` (OOC Synth) | `1.465 LUT (7,04%)`, `942 FF (2,26%)`, `213 CARRY4`, `0 BRAM`, `0 DSP` |
| Thời gian tĩnh STA (`100 MHz`, `T = 10 ns`) | `WNS = +0,010 ns`, `WHS = +0,022 ns`, `0/8.025` điểm lỗi |
| Công suất trên chip (`report_power`) | `0,197 W` tổng (`Dynamic 0,135 W`, `Static 0,063 W`; riêng `kmeans_ip_0 = 0,007 W`), $T_j = 25,9\,^\circ\text{C}$ |
| Firmware Vitis (`kmeans_app.elf`) | `18.720 bytes` (`14,3%` của 128 KB BRAM), 0 cảnh báo biên dịch |
| Thực nghiệm bo mạch Arty A7-35T (`COM15`) | `[Test 1] PASSED`, `[Test 2] 128/128` + Accumulators PASSED, `[Test 3]` hội tụ ở vòng 2, Python PC UART khớp `6/6` |

---

## Cấu trúc thư mục

```text
kmeans-ip-arty-a7/
├── constraints/          # Ràng buộc chân LED LD4..LD7 (arty_a7_35.xdc)
├── docs/                 # Báo cáo PDF hoàn chỉnh & mã QR GitHub
│   ├── BaoCao_KMeans_IP_DT070111.pdf
│   └── qr_github.png
├── ip_repo/              # Custom IP kmeans_ip_v1_0 chuẩn UG1118 + driver Vitis
├── prebuilt/             # File chạy sẵn: design_1_wrapper.bit, .xsa, kmeans_app.elf
├── python/               # Huấn luyện, sinh golden header & demo UART (pc_uart_demo.py)
├── report_latex/         # Mã nguồn báo cáo XeLaTeX mô-đun hóa (chuong/, sodo/, hinh/, fonts/)
├── reports/              # Báo cáo Vivado 2022.2: utilization, timing, power
├── rtl/                  # Lõi VHDL pipeline 3 tầng (kmeans_core.vhd)
├── scripts/              # Kịch bản Tcl & XSCT tái lập Vivado/XSIM/Vitis
├── sw/                   # Firmware C (main.c, kmeans_dataset.h, kmeans_ip.h)
└── tb/                   # Testbench VHDL core & SystemVerilog AXI VIP
```

---

## Tái lập nhanh

1. **Sinh bộ kiểm chứng & biểu đồ Python:**
   ```bash
   python python/train_kmeans.py
   ```
2. **Mô phỏng và tổng hợp hệ thống bằng Vivado 2022.2** (chỉnh `base_dir` trong các tệp `scripts/*.tcl` trỏ tới thư mục clone nếu cần, hoặc chạy từng bước `step1_core_sim.tcl` → `step4b_system_build.tcl` → `build_sw.tcl`).
3. **Chạy demo UART trực tiếp với bo mạch Arty A7-35T** (nạp `prebuilt/design_1_wrapper.bit` + `prebuilt/kmeans_app.elf`):
   ```bash
   python python/pc_uart_demo.py --port COM15 --send-batch
   ```
4. **Biên dịch báo cáo LaTeX** (cần MiKTeX/TeX Live + XeLaTeX):
   ```bash
   cd report_latex && build_pdf.bat
   ```
