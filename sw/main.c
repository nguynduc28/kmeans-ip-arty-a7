/*
 * K-Means 2D (int8, 4 Centroids) Hardware Accelerator Application
 * Student: Nguyen Trung Duc - DT070111 (Group J)
 * Platform: Arty A7-35 MicroBlaze @ 100 MHz, UARTLite @ 115200 baud
 */

#include <stdint.h>
#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#include "xgpio.h"
#include "xuartlite_l.h"
#include "sleep.h"
#include "kmeans_ip.h"
#include "kmeans_dataset.h"

#define KMEANS_BASE     XPAR_KMEANS_IP_0_S00_AXI_BASEADDR
#define UART_BASE       XPAR_AXI_UARTLITE_0_BASEADDR
#define GPIO_DEVICE_ID  XPAR_AXI_GPIO_0_DEVICE_ID

#define KMEANS_PACK_PT(x, y) \
    ((((u32)((u8)(int8_t)(y))) << 8) | ((u32)((u8)(int8_t)(x))))

static XGpio gpio_btn;

static void kmeans_load_centroids(const int8_t c[4][2])
{
    for (u32 k = 0; k < 4U; k++) {
        KMEANS_IP_mWriteReg(KMEANS_BASE, KMEANS_REG_CENTROID0 + 4U * k,
                            KMEANS_PACK_PT(c[k][0], c[k][1]));
    }
}

static void kmeans_clear_acc(u32 acc_en)
{
    u32 ctrl = KMEANS_CTRL_CLEAR_ACC | (acc_en ? KMEANS_CTRL_ACC_EN : 0U);
    KMEANS_IP_mWriteReg(KMEANS_BASE, KMEANS_REG_CTRL, ctrl);
}

static void kmeans_classify(int8_t x, int8_t y, u32 *cid, u32 *min_d2)
{
    u32 res;
    KMEANS_IP_mWriteReg(KMEANS_BASE, KMEANS_REG_POINT_IN, KMEANS_PACK_PT(x, y));
    do {
        res = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_RESULT);
    } while (res & 0x08U); /* bit 3 = busy */
    *cid    = res & 0x03U;
    *min_d2 = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_MIN_DIST2);
}

static int8_t c_round_div(int32_t sum, u32 cnt)
{
    int32_t q;
    if (cnt == 0U) return 0;
    if (sum >= 0)
        q = (sum + (int32_t)(cnt / 2U)) / (int32_t)cnt;
    else
        q = (sum - (int32_t)(cnt / 2U)) / (int32_t)cnt;
    if (q > 127)  q = 127;
    if (q < -128) q = -128;
    return (int8_t)q;
}

static void print_centroids_and_acc(const int8_t c[4][2])
{
    xil_printf("Centroids: ");
    for (u32 k = 0; k < 4U; k++) {
        xil_printf("C%u=(%d,%d) ", (unsigned int)k, (int)c[k][0], (int)c[k][1]);
    }
    xil_printf("\r\nAccumulators (total=%u):\r\n",
               (unsigned int)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_TOTAL_PTS));
    for (u32 k = 0; k < 4U; k++) {
        u32 off = 12U * k;
        int32_t sx = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_X0 + off);
        int32_t sy = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_Y0 + off);
        u32 cnt    = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_CNT0 + off);
        xil_printf("  Cluster %u: cnt=%2u, sum_x=%6d, sum_y=%6d\r\n",
                   (unsigned int)k, (unsigned int)cnt, (int)sx, (int)sy);
    }
}

static void run_test1_selftest(void)
{
    xil_printf("\r\n[Test 1] Register SelfTest...\r\n");
    if (KMEANS_IP_Reg_SelfTest((void *)KMEANS_BASE) == XST_SUCCESS)
        xil_printf("[Test 1] PASSED\r\n");
    else
        xil_printf("[Test 1] FAILED\r\n");
}

static void run_test2_golden_128(void)
{
    u32 pt_pass = 0U;
    u32 acc_pass = 1U;
    u32 cid = 0U, md2 = 0U, tot;

    xil_printf("\r\n[Test 2] Running 128-point hardware golden verification...\r\n");
    kmeans_load_centroids(TRAINED_CENTROIDS);
    kmeans_clear_acc(1U);

    for (u32 i = 0U; i < NUM_TEST_POINTS; i++) {
        int8_t px = TEST_POINTS[i][0];
        int8_t py = TEST_POINTS[i][1];
        kmeans_classify(px, py, &cid, &md2);
        if (cid == (u32)GOLDEN_LABELS[i] && md2 == GOLDEN_DIST2[i]) {
            pt_pass++;
        } else {
            xil_printf("  MISMATCH pt[%u]=(%d,%d): hw=(C%u,d2=%u) exp=(C%u,d2=%u)\r\n",
                       (unsigned int)i, (int)px, (int)py,
                       (unsigned int)cid, (unsigned int)md2,
                       (unsigned int)GOLDEN_LABELS[i], (unsigned int)GOLDEN_DIST2[i]);
        }
        if (i == TIE_POINT_INDEX) {
            xil_printf("  Tie-break pt (%d,%d): cid=C%u, dist2=%u (expected C%u)\r\n",
                       (int)px, (int)py, (unsigned int)cid,
                       (unsigned int)md2, (unsigned int)GOLDEN_LABELS[i]);
        }
    }

    tot = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_TOTAL_PTS);
    if (tot != GOLDEN_TOTAL_PTS) acc_pass = 0U;

    for (u32 k = 0U; k < 4U; k++) {
        u32 off = 12U * k;
        int32_t sx = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_X0 + off);
        int32_t sy = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_Y0 + off);
        u32 cnt    = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_CNT0 + off);
        if (sx != GOLDEN_SUM_X[k] || sy != GOLDEN_SUM_Y[k] || cnt != GOLDEN_CNT[k]) {
            acc_pass = 0U;
            xil_printf("  ACC MISMATCH C%u: sx=%d sy=%d cnt=%u\r\n",
                       (unsigned int)k, (int)sx, (int)sy, (unsigned int)cnt);
        }
    }

    print_centroids_and_acc(TRAINED_CENTROIDS);
    xil_printf("[Test 2] Points: %u/%u | Accumulators: %s\r\n",
               (unsigned int)pt_pass, (unsigned int)NUM_TEST_POINTS,
               acc_pass ? "PASSED" : "FAILED");
}

static void run_test3_onchip_update(void)
{
    int8_t curr[4][2];
    int8_t next[4][2];
    u32 cid = 0U, md2 = 0U;

    xil_printf("\r\n[Test 3] On-chip iterative centroid update from INIT_CENTROIDS...\r\n");
    for (u32 k = 0U; k < 4U; k++) {
        curr[k][0] = INIT_CENTROIDS[k][0];
        curr[k][1] = INIT_CENTROIDS[k][1];
    }

    for (u32 it = 1U; it <= 10U; it++) {
        int changed = 0;
        kmeans_load_centroids(curr);
        kmeans_clear_acc(1U);

        for (u32 i = 0U; i < NUM_TEST_POINTS; i++) {
            kmeans_classify(TEST_POINTS[i][0], TEST_POINTS[i][1], &cid, &md2);
        }

        for (u32 k = 0U; k < 4U; k++) {
            u32 off = 12U * k;
            int32_t sx = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_X0 + off);
            int32_t sy = (int32_t)KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_SUM_Y0 + off);
            u32 cnt    = KMEANS_IP_mReadReg(KMEANS_BASE, KMEANS_REG_CNT0 + off);
            if (cnt > 0U) {
                next[k][0] = c_round_div(sx, cnt);
                next[k][1] = c_round_div(sy, cnt);
            } else {
                next[k][0] = curr[k][0];
                next[k][1] = curr[k][1];
            }
            if (next[k][0] != curr[k][0] || next[k][1] != curr[k][1]) {
                changed = 1;
            }
        }

        xil_printf("  Iter %2u: C0=(%d,%d) C1=(%d,%d) C2=(%d,%d) C3=(%d,%d)\r\n",
                   (unsigned int)it,
                   (int)next[0][0], (int)next[0][1],
                   (int)next[1][0], (int)next[1][1],
                   (int)next[2][0], (int)next[2][1],
                   (int)next[3][0], (int)next[3][1]);

        for (u32 k = 0U; k < 4U; k++) {
            curr[k][0] = next[k][0];
            curr[k][1] = next[k][1];
        }
        if (!changed) {
            xil_printf("[Test 3] Converged cleanly at iteration %u!\r\n", (unsigned int)it);
            break;
        }
    }
}

static int parse_signed_pair(const char *s, int *x_out, int *y_out)
{
    int vals[2];
    int idx = 0;

    for (int n = 0; n < 2; n++) {
        int sign = 1;
        int acc = 0;
        int digits = 0;
        while (s[idx] == ' ' || s[idx] == '\t' || s[idx] == ',') idx++;
        if (s[idx] == '-') { sign = -1; idx++; }
        else if (s[idx] == '+') { idx++; }
        while (s[idx] >= '0' && s[idx] <= '9') {
            acc = acc * 10 + (s[idx] - '0');
            digits++;
            idx++;
        }
        if (digits == 0) return 0;
        vals[n] = sign * acc;
    }
    while (s[idx] == ' ' || s[idx] == '\t') idx++;
    if (s[idx] != '\0') return 0;
    *x_out = vals[0];
    *y_out = vals[1];
    return 1;
}

static void print_menu(void)
{
    xil_printf("\r\nCommands: '<x> <y>' in [-128..127] | 'r': rerun tests | 'u': on-chip update | 's': stats\r\n");
    xil_printf("Buttons : BTN0 = rerun tests | BTN1 = cycle demo points on LD4..LD7\r\n> ");
}

int main(void)
{
    static const int8_t demo_pts[5][2] = {
        {-70, -60}, {70, -55}, {-60, 65}, {65, 65}, {-2, -61}
    };
    char line[64];
    int line_len = 0;
    u32 btn_old = 0U;
    int demo_idx = 0;

    xil_printf("\r\n====================================================\r\n");
    xil_printf(" Nguyen Trung Duc - DT070111 - K-Means IP int8\r\n");
    xil_printf(" KMEANS_BASE = 0x%08x\r\n", (unsigned int)KMEANS_BASE);
    xil_printf("====================================================\r\n");

    if (XGpio_Initialize(&gpio_btn, GPIO_DEVICE_ID) == XST_SUCCESS)
        XGpio_SetDataDirection(&gpio_btn, 1U, 0x0FU);
    else
        xil_printf("WARN: GPIO init failed\r\n");

    run_test1_selftest();
    run_test2_golden_128();
    run_test3_onchip_update();

    /* Restore TRAINED_CENTROIDS for interactive live classification */
    kmeans_load_centroids(TRAINED_CENTROIDS);
    kmeans_clear_acc(1U);
    print_menu();

    while (1) {
        /* 1. Check UART non-blocking */
        while (!XUartLite_IsReceiveEmpty(UART_BASE)) {
            char c = (char)XUartLite_RecvByte(UART_BASE);
            if (c == '\r' || c == '\n') {
                XUartLite_SendByte(UART_BASE, '\r');
                XUartLite_SendByte(UART_BASE, '\n');
                line[line_len] = '\0';

                if (line_len == 1 && (line[0] == 'r' || line[0] == 'R')) {
                    run_test1_selftest();
                    run_test2_golden_128();
                    run_test3_onchip_update();
                    kmeans_load_centroids(TRAINED_CENTROIDS);
                    kmeans_clear_acc(1U);
                } else if (line_len == 1 && (line[0] == 'u' || line[0] == 'U')) {
                    run_test3_onchip_update();
                    kmeans_load_centroids(TRAINED_CENTROIDS);
                    kmeans_clear_acc(1U);
                } else if (line_len == 1 && (line[0] == 's' || line[0] == 'S')) {
                    print_centroids_and_acc(TRAINED_CENTROIDS);
                } else if (line_len > 0) {
                    int x = 0, y = 0;
                    if (!parse_signed_pair(line, &x, &y) ||
                        x < -128 || x > 127 || y < -128 || y > 127) {
                        xil_printf("ERR: Nhap '<x> <y>' trong [-128..127] hoac r/u/s\r\n");
                    } else {
                        u32 cid = 0U, md2 = 0U;
                        kmeans_classify((int8_t)x, (int8_t)y, &cid, &md2);
                        xil_printf("Point (%d, %d) -> Cluster %u (LD%u ON), dist2=%u\r\n",
                                   x, y, (unsigned int)cid, (unsigned int)(4U + cid),
                                   (unsigned int)md2);
                    }
                }
                line_len = 0;
                xil_printf("> ");
            } else if ((c == '\b' || c == 127) && line_len > 0) {
                line_len--;
                xil_printf("\b \b");
            } else if (c >= ' ' && c <= '~' && line_len < (int)sizeof(line) - 1) {
                line[line_len++] = c;
                XUartLite_SendByte(UART_BASE, (u8)c);
            }
        }

        /* 2. Check Push Buttons (polling rising edge) */
        u32 btn = XGpio_DiscreteRead(&gpio_btn, 1U) & 0x0FU;
        u32 press = btn & (~btn_old);
        btn_old = btn;
        if (press & 0x01U) {
            run_test1_selftest();
            run_test2_golden_128();
            run_test3_onchip_update();
            kmeans_load_centroids(TRAINED_CENTROIDS);
            kmeans_clear_acc(1U);
            print_menu();
        } else if (press & 0x02U) {
            int8_t px = demo_pts[demo_idx][0];
            int8_t py = demo_pts[demo_idx][1];
            u32 cid = 0U, md2 = 0U;
            kmeans_classify(px, py, &cid, &md2);
            xil_printf("\r\n[BTN1 Demo] (%d, %d) -> Cluster %u (LD%u ON), dist2=%u\r\n> ",
                       (int)px, (int)py, (unsigned int)cid,
                       (unsigned int)(4U + cid), (unsigned int)md2);
            demo_idx = (demo_idx + 1) % 5;
        }
        usleep(10000); /* 10 ms debounce/poll */
    }
}
