# `kmeans_ip`: Thiết kế IP gán cụm K-Means 2D trên FPGA Arty A7-35T

Đồ án học phần **Thiết kế hệ thống nhúng** (Khoa Điện tử – Vi mạch, Học viện Kỹ thuật Mật mã).

* **Sinh viên thực hiện:** Nguyễn Trung Đức (Mã SV: `DT070111`)
* **Giảng viên hướng dẫn:** ThS. Nguyễn Thanh Ngọc
* **Phần cứng mục tiêu:** Digilent Arty A7-35T (`xc7a35ticsg324-1L`, xung nhịp 100 MHz)
* **Báo cáo đầy đủ:** [docs/BaoCao_KMeans_IP_DT070111.pdf](docs/BaoCao_KMeans_IP_DT070111.pdf)

---

## Video Demo Thực Tế (Google Drive)

> **Link xem video vận hành trên bo mạch Arty A7-35T:**  
> [▶ Xem Video Demo trên Google Drive (Demo_Kmeans_IP_ArtyA7_DT070111.mp4)](https://drive.google.com/file/d/1XGkju2WX-nug1PyULNJP0J87h8t6D6v_/view?usp=drivesdk)

Nội dung kiểm chứng trong video demo:
1. Nạp bitstream và chương trình `kmeans_app.elf` lên Arty A7-35T qua Vitis 2022.2.
2. Quan sát 3 bài tự kiểm tra khi khởi động trên Vitis Serial Terminal (`115200 bps`): `Reg SelfTest`, đối chiếu `128/128` điểm dữ liệu tham chiếu (bao gồm điểm hòa `(-2, -61)`) và hội tụ cập nhật tâm trên chip sau 2 vòng lặp.
3. Gửi tọa độ trực tiếp qua `pc_uart_demo.py --send-batch` trên cổng `COM` tương ứng (`COM15` / `COM12` tùy máy) và bấm `BTN1` trên bo mạch để quan sát 4 đèn đơn `LD4..LD7`.

---

## Tổng quan kiến trúc hệ thống

Khối `kmeans_ip` thực hiện bước **gán cụm gần nhất trong $K = 4$ tâm 2D** ở biểu diễn số nguyên có dấu `int8` ($[-128, 127]$) và **tích lũy tổng tọa độ** đồng bộ theo xung nhịp 100 MHz:

* **Lõi tính toán (`kmeans_core.vhd`):**
  * **Tầng 1 (S1, 90 Flip-Flop `FDRE`):** Tính đồng thời 4 hiệu $\Delta x_k, \Delta y_k$ (`signed(8:0)`) và bình phương khoảng cách Euclid $d_k^2 = \Delta x_k^2 + \Delta y_k^2$ không bị tràn (cực đại `130.050 < 2^17 - 1 = 131.071`) trên 18 bit không dấu (`unsigned(17:0)`).
  * **Tầng 2 (S2, 110 Flip-Flop `FDRE`):** Cây so sánh hai mức dùng phép `<=` để chọn chỉ số cụm nhỏ hơn (`C0 < C1 < C2 < C3`) khi khoảng cách bằng nhau.
  * **Tầng 3 (S3, 513 Flip-Flop `FDRE`):** Chốt `cluster_id`, `min_dist2`, xuất tín hiệu one-hot ra LED `LD4..LD7` và cộng dồn vào 13 thanh ghi tích lũy, bộ đếm 32 bit (`sum_x`, `sum_y`, `cnt`, `total_pts`, tương ứng `416 Flip-Flop`) khi `acc_en = '1'`.
* **Giao diện ngoại vi (`kmeans_ip_v1_0_S00_AXI.vhd`):** Giải mã 25 thanh ghi 32 bit qua bus AXI4-Lite (`C_S_AXI_ADDR_WIDTH = 7`, địa chỉ nền `0x44A0_0000`), dùng xung một chu kỳ (W1P) cho lệnh nạp điểm `POINT_IN` (`0x14`) và xóa bộ đếm `clear_acc` (`CTRL[1]`).
* **Phần mềm nhúng (`sw/main.c`):** Chạy trên `microblaze_0` (cùng các IP sẵn của Xilinx: `lmb_bram` 128 KB, `axi_interconnect`, `axi_uartlite_0`, `axi_gpio_0`, `clk_wiz_1`, `rst_clk_wiz_1_100M`, `mdm_1`), thực hiện chia nguyên làm tròn đối xứng qua 0 (`c_round_div`) và giữ nguyên tâm cũ nếu cụm rỗng (`cnt == 0`) khi cập nhật tâm.

### Hình ảnh kiến trúc và kết quả thực tế

| Block Design trên Vivado (`design_1.bd`) | Nhật ký kiểm thử trên Vitis (`COM15`) |
| :---: | :---: |
| ![Block Design](report_latex/hinh/vivado_block_design.jpg) | ![Vitis Terminal](report_latex/hinh/uart_vitis_autotest.png) |

| Đèn `LD4` sáng (Cụm 0, `BTN1`) | Đèn `LD5` sáng (Cụm 1, `BTN1`) |
| :---: | :---: |
| ![Kit C0 LD4](report_latex/hinh/kit_c0_ld4.jpg) | ![Kit C1 LD5](report_latex/hinh/kit_c1_ld5.jpg) |

| Đèn `LD6` sáng (Cụm 2, `BTN1`) | Đèn `LD7` sáng (Cụm 3, `BTN1`) |
| :---: | :---: |
| ![Kit C2 LD6](report_latex/hinh/kit_c2_ld6.jpg) | ![Kit C3 LD7](report_latex/hinh/kit_c3_ld7.jpg) |

---

## Kết quả kiểm chứng và giới hạn thiết kế

| Hạng mục | Kết quả ghi nhận | Nguồn kiểm chứng |
| :--- | :--- | :--- |
| **Mô hình Python (`seed=42`)** | Hội tụ sau 2 vòng; lượng tử hóa `int8` giữ `120/120` nhãn trên tập thử | `python/train_kmeans.py` |
| **Mô phỏng lõi VHDL (XSim)** | `KMEANS_CORE_TB_ALL_PASSED` (độ trễ 3 clk, nạp 1 điểm/clk, hòa `(-2,-61)->C0`) | `tb/tb_kmeans_core.vhd` |
| **Mô phỏng AXI VIP (XSim)** | `KMEANS_IP_AXI_VIP_ALL_PASSED` (`errors=0` tới `3.445 ns`, khóa `acc_en=0`) | `tb/kmeans_ip_tb.sv` |
| **Tài nguyên IP (`kmeans_ip_0`)** | `1.465 LUT`, `942 FF` (`933 FDRE` + `9 FDSE`), `213 CARRY4`, `0 DSP`, `0 BRAM` | `reports/design_1_kmeans_ip_0_0_utilization_synth.rpt` |
| **Tài nguyên toàn chip** | `2.890 LUT` (`13.9%`), `2.322 Slice Reg` (`5.58%`), `32 RAMB36E1` (`64%`), `0 DSP` | `reports/design_1_wrapper_utilization_placed.rpt` |
| **Định thời (100 MHz)** | `WNS = +0.010 ns`, `TNS = 0 ns`, `WHS = +0.022 ns`, `0/8025` vi phạm (`100.10 MHz`) | `reports/design_1_wrapper_timing_summary_routed.rpt` |
| **Kiểm tra DRC / Methodology** | 1 `CFGBVS-1` (DRC); 13 cảnh báo Methodology (`LUTAR-1`, `TIMING-9`, `11 TIMING-18`) | `reports/design_1_wrapper_*_routed.rpt` |
| **Công suất ước tính** | `0.197 W` tổng (`0.135 W` động, `0.063 W` tĩnh, `Tj = 25.9 °C`, `Confidence: Low`) | `reports/design_1_wrapper_power_routed.rpt` |
| **Chạy thật trên Arty A7-35T** | `Test 1 PASSED`, `Test 2: 128/128`, `Test 3` hội tụ 2 vòng, `6/6` điểm Python khớp | `uart_vitis_autotest.png`, `uart_pc_python_demo.png` |

**Giới hạn hiện có:** Thiết kế cố định 4 cụm `int8` 2D; biên độ dư setup tại `100 MHz` còn `10 ps` kèm 11 cảnh báo `TIMING-18` (cần bổ sung ràng buộc I/O và rà soát đồng bộ tín hiệu ngoài); mức công suất `0,197 W` chỉ là ước tính `Low` confidence của Vivado khi chưa có tệp SAIF hay phép đo dòng thực; và chưa đo so sánh thời gian chạy với phiên bản phần mềm thuần.

---

## Bản đồ 25 thanh ghi AXI4-Lite (`0x44A0_0000`)

| Độ lệch | Thanh ghi | Quyền | Mô tả ngắn |
| :--- | :--- | :--- | :--- |
| `0x00..0x0C` | `CENTROID0..3` | R/W | Tọa độ tâm `k`: `[7:0]` là `cx`, `[15:8]` là `cy` (`int8`). |
| `0x10` | `CTRL` | R/W / W1P | Bit `0`: `acc_en` (reset=`1`); Bit `1`: `clear_acc` (W1P tự về `0`). |
| `0x14` | `POINT_IN` | R/W / Kích | Ghi `px[7:0]`, `py[15:8]` phát xung `point_valid` 1 chu kỳ. |
| `0x18` | `RESULT` | RO | `[1:0]` `cluster_id`, bit `2` `result_valid`, bit `3` `busy`. |
| `0x1C` | `MIN_DIST2` | RO | Bình phương khoảng cách nhỏ nhất `unsigned(17:0)`. |
| `0x20..0x4C` | `SUM_Xk`, `SUM_Yk`, `CNTk` | RO | Tổng `px`, `py` (`int32`) và số điểm (`uint32`) cho mỗi cụm `k = 0..3`. |
| `0x50` | `TOTAL_PTS` | RO | Tổng số điểm đã tích lũy hợp lệ qua cả 4 cụm. |
| `0x54..0x60` | `DIST2_0..3` | RO | Giá trị bình phương khoảng cách riêng tới từng trong 4 tâm. |

---

## Cấu trúc thư mục

```text
kmeans-ip-arty-a7/
├── constraints/arty_a7_35.xdc               # Ràng buộc chân cluster_led[0..3] -> LD4..LD7 (H5, J5, T9, T10)
├── docs/BaoCao_KMeans_IP_DT070111.pdf       # Báo cáo đồ án hoàn chỉnh 31 trang (PDF biên dịch từ LaTeX)
├── ip_repo/kmeans_ip_1_0/                   # IP đóng gói Vivado (VHDL core, AXI4-Lite wrapper, driver C)
├── prebuilt/                                # Tệp dựng sẵn: .bit, .xsa, kmeans_app.elf (chạy ngay không cần build lại)
├── python/                                  # Sinh dữ liệu tham chiếu (train_kmeans.py) và demo UART (pc_uart_demo.py)
├── report_latex/                            # Mã nguồn XeLaTeX báo cáo, sơ đồ Draw.io và hình ảnh thực nghiệm
├── reports/                                 # Báo cáo utilization, timing, power, DRC và methodology từ Vivado 2022.2
├── scripts/                                 # Bộ script Tcl tự động tái tạo mô phỏng, đóng gói IP, tổng hợp và build ELF
├── sw/                                      # Mã nguồn phần mềm MicroBlaze (main.c, kmeans_dataset.h)
└── tb/                                      # Testbench lõi VHDL (tb_kmeans_core.vhd) và AXI VIP (kmeans_ip_tb.sv)
```

---

## Hướng dẫn tái hiện và chạy thử

### 1. Sinh lại tập kiểm chứng Python và kiểm tra thực tế qua UART
Yêu cầu Python 3 với `numpy`, `pyserial` (tùy chọn `pymupdf` nếu muốn xuất lại file `.png` từ `.svg`):
```bash
python python/train_kmeans.py
python python/pc_uart_demo.py --port COM15 --send-batch
```
*(Đổi `COM15` sang cổng thực tế hiển thị trong Device Manager trên máy của bạn, ví dụ `COM12`.)*

### 2. Chạy nhanh trên bo mạch từ tệp `prebuilt/` (không cần tổng hợp lại)
Trong **Vitis 2022.2** hoặc **XSCT**, tạo nền tảng từ `prebuilt/design_1_wrapper.xsa`, nạp `prebuilt/design_1_wrapper.bit` và chạy `prebuilt/kmeans_app.elf` qua JTAG; mở Serial Terminal ở cổng USB-UART của Arty A7 với tốc độ `115200 bps (8N1)`.
* Bấm **`BTN0`** để chạy lại toàn bộ 3 bài tự kiểm tra (`Test 1..3`).
* Bấm **`BTN1`** để chuyển lần lượt 5 điểm mẫu hiển thị trực tiếp lên `LD4..LD7`.
* Nhập từ bàn phím UART cặp tọa độ `<x> <y>` (trong `[-128, 127]`) hoặc các lệnh `r` (chạy lại test), `u` (cập nhật tâm trên chip), `s` (xem thống kê thanh ghi tích lũy).

### 3. Dựng lại toàn bộ phần cứng và phần mềm bằng Tcl (Vivado / Vitis 2022.2)
Chạy tuần tự trong thư mục gốc repo bằng `vivado -mode batch -source <script>` (lưu sản phẩm dựng tạm vào `build/`):
1. `scripts/step1_core_sim.tcl`: Chạy mô phỏng hành vi lõi `kmeans_core.vhd`.
2. `scripts/step2a_gen_ip.tcl` và `scripts/step2b_package_ip.tcl`: Đóng gói lại `ip_repo/kmeans_ip_1_0`.
3. `scripts/step3_axi_vip_sim.tcl`: Chạy mô phỏng AXI Verification IP kiểm chứng bus.
4. `scripts/step4a_system_bd.tcl` và `scripts/step4b_system_build.tcl`: Tạo Block Design, tổng hợp, đặt/định tuyến, sinh `.bit` và xuất `.xsa`.
5. `xsct scripts/build_sw.tcl`: Biên dịch nền tảng BSP và tạo `kmeans_app.elf`.

### 4. Biên dịch lại báo cáo PDF
Yêu cầu bộ gõ **XeLaTeX** (`MiKTeX` hoặc `TeX Live`):
```bash
cd report_latex
build_pdf.bat
```
Tệp đầu ra được cập nhật tự động tại `docs/BaoCao_KMeans_IP_DT070111.pdf`.
