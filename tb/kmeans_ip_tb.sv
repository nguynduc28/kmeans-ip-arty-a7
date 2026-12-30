`timescale 1ns / 1ps

import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module kmeans_ip_tb();
    localparam xil_axi_ulong BASE       = 32'hC0000000;
    localparam xil_axi_ulong REG_C0     = 32'h00;
    localparam xil_axi_ulong REG_C1     = 32'h04;
    localparam xil_axi_ulong REG_C2     = 32'h08;
    localparam xil_axi_ulong REG_C3     = 32'h0C;
    localparam xil_axi_ulong REG_CTRL   = 32'h10;
    localparam xil_axi_ulong REG_PT     = 32'h14;
    localparam xil_axi_ulong REG_RESULT = 32'h18;
    localparam xil_axi_ulong REG_MIND2  = 32'h1C;
    localparam xil_axi_ulong REG_SUMX0  = 32'h20;
    localparam xil_axi_ulong REG_SUMY0  = 32'h24;
    localparam xil_axi_ulong REG_CNT0   = 32'h28;
    localparam xil_axi_ulong REG_SUMX1  = 32'h2C;
    localparam xil_axi_ulong REG_SUMY1  = 32'h30;
    localparam xil_axi_ulong REG_CNT1   = 32'h34;
    localparam xil_axi_ulong REG_SUMX2  = 32'h38;
    localparam xil_axi_ulong REG_SUMY2  = 32'h3C;
    localparam xil_axi_ulong REG_CNT2   = 32'h40;
    localparam xil_axi_ulong REG_SUMX3  = 32'h44;
    localparam xil_axi_ulong REG_SUMY3  = 32'h48;
    localparam xil_axi_ulong REG_CNT3   = 32'h4C;
    localparam xil_axi_ulong REG_TOTAL  = 32'h50;
    localparam xil_axi_ulong REG_D2_0   = 32'h54;
    localparam xil_axi_ulong REG_D2_1   = 32'h58;
    localparam xil_axi_ulong REG_D2_2   = 32'h5C;
    localparam xil_axi_ulong REG_D2_3   = 32'h60;

    bit aclk = 0;
    bit aresetn = 0;
    wire [3:0] cluster_led;
    xil_axi_prot_t prot = 0;
    xil_axi_resp_t resp;
    bit [31:0] rd;
    int errors = 0;

    always #5ns aclk = ~aclk; // 100 MHz

    design_1_wrapper DUT (
        .aclk_0(aclk),
        .aresetn_0(aresetn),
        .cluster_led_0(cluster_led)
    );

    design_1_axi_vip_0_0_mst_t master_agent;

    function automatic bit [31:0] pack_xy(input int x, input int y);
        return (((y & 32'hFF) << 8) | (x & 32'hFF));
    endfunction

    task wr_reg(input xil_axi_ulong off, input bit [31:0] val);
        master_agent.AXI4LITE_WRITE_BURST(BASE + off, prot, val, resp);
    endtask

    task rd_reg(input xil_axi_ulong off, output bit [31:0] val);
        master_agent.AXI4LITE_READ_BURST(BASE + off, prot, val, resp);
    endtask

    task check_eq(input string name, input bit [31:0] got, input bit [31:0] exp);
        if (got !== exp) begin
            errors++;
            $display("FAIL [%s]: got=0x%08h (%0d), exp=0x%08h (%0d)",
                     name, got, $signed(got), exp, $signed(exp));
        end
    endtask

    task send_and_check_point(
        input int x,
        input int y,
        input int exp_id,
        input bit [31:0] exp_d2
    );
        bit [31:0] res, md2;
        int polls;
        wr_reg(REG_PT, pack_xy(x, y));
        polls = 0;
        do begin
            rd_reg(REG_RESULT, res);
            polls++;
        end while ((res[3] == 1'b1) && (polls < 20));
        rd_reg(REG_MIND2, md2);
        if (res[3] !== 1'b0 || res[2] !== 1'b1 || res[1:0] !== exp_id[1:0] || md2 !== exp_d2) begin
            errors++;
            $display("FAIL PT(%0d,%0d): RES=0x%08h (exp id=%0d), MD2=%0d (exp %0d)",
                     x, y, res, exp_id, md2, exp_d2);
        end
    endtask

    // Batch of 8 points (2 per cluster including corner (-128,-128))
    int bx [0:7] = '{-128, -68,  64,  70, -64, -50,  65,  80};
    int by [0:7] = '{-128, -60, -62, -50,  61,  70,  63,  50};
    int bid[0:7] = '{   0,   0,   1,   1,   2,   2,   3,   3};
    int bd2[0:7] = '{8224,   0,   0, 180,   0, 277,   0, 394};

    initial begin
        bit [31:0] d0, d1, d2, d3, res;
        master_agent = new("master vip agent", DUT.design_1_i.axi_vip_0.inst.IF);
        master_agent.start_master();
        #200ns aresetn = 1;
        #50ns;

        // 1. Load & verify CENTROID0..3 R/W
        wr_reg(REG_C0, pack_xy(-68, -60));
        wr_reg(REG_C1, pack_xy( 64, -62));
        wr_reg(REG_C2, pack_xy(-64,  61));
        wr_reg(REG_C3, pack_xy( 65,  63));
        rd_reg(REG_C0, rd); check_eq("C0_RW", rd, pack_xy(-68, -60));
        rd_reg(REG_C1, rd); check_eq("C1_RW", rd, pack_xy( 64, -62));
        rd_reg(REG_C2, rd); check_eq("C2_RW", rd, pack_xy(-64,  61));
        rd_reg(REG_C3, rd); check_eq("C3_RW", rd, pack_xy( 65,  63));

        // 2. CLEAR_ACC + ACC_EN=0 inference check
        wr_reg(REG_CTRL, 32'h0000_0002); // pulse clear_acc, acc_en=0
        rd_reg(REG_CTRL, rd); check_eq("CTRL_ACC0", rd, 32'h0);
        send_and_check_point(-70, -60, 0, 32'd4);
        check_eq("LED_C0", {28'd0, cluster_led}, 32'h1);
        rd_reg(REG_D2_0, d0); rd_reg(REG_D2_1, d1);
        rd_reg(REG_D2_2, d2); rd_reg(REG_D2_3, d3);
        check_eq("DIST2_0", d0, 32'd4);
        check_eq("DIST2_1", d1, 32'd17960);
        check_eq("DIST2_2", d2, 32'd14677);
        check_eq("DIST2_3", d3, 32'd33354);
        rd_reg(REG_TOTAL, rd); check_eq("TOTAL_ACC_OFF", rd, 32'd0);
        $display("PASS: Inference with ACC_EN=0 & DIST2 readback verified");

        // 3. Enable ACC_EN=1, stream 8 points, verify all accumulators
        wr_reg(REG_CTRL, 32'h0000_0003); // clear_acc + acc_en=1
        for (int i = 0; i < 8; i++) begin
            send_and_check_point(bx[i], by[i], bid[i], bd2[i]);
        end
        check_eq("LED_C3", {28'd0, cluster_led}, 32'h8);

        rd_reg(REG_TOTAL, rd); check_eq("TOTAL_PTS", rd, 32'd8);
        rd_reg(REG_SUMX0, rd); check_eq("SUM_X0", rd, 32'(-196));
        rd_reg(REG_SUMY0, rd); check_eq("SUM_Y0", rd, 32'(-188));
        rd_reg(REG_CNT0,  rd); check_eq("CNT0",   rd, 32'd2);

        rd_reg(REG_SUMX1, rd); check_eq("SUM_X1", rd, 32'(134));
        rd_reg(REG_SUMY1, rd); check_eq("SUM_Y1", rd, 32'(-112));
        rd_reg(REG_CNT1,  rd); check_eq("CNT1",   rd, 32'd2);

        rd_reg(REG_SUMX2, rd); check_eq("SUM_X2", rd, 32'(-114));
        rd_reg(REG_SUMY2, rd); check_eq("SUM_Y2", rd, 32'(131));
        rd_reg(REG_CNT2,  rd); check_eq("CNT2",   rd, 32'd2);

        rd_reg(REG_SUMX3, rd); check_eq("SUM_X3", rd, 32'(145));
        rd_reg(REG_SUMY3, rd); check_eq("SUM_Y3", rd, 32'(113));
        rd_reg(REG_CNT3,  rd); check_eq("CNT3",   rd, 32'd2);

        // 4. Re-verify CLEAR_ACC
        wr_reg(REG_CTRL, 32'h0000_0003);
        rd_reg(REG_RESULT, res); check_eq("RES_CLR_VALID", {30'd0, res[3:2]}, 32'd0);
        rd_reg(REG_CNT0,   rd);  check_eq("CNT0_CLR", rd, 32'd0);
        rd_reg(REG_TOTAL,  rd);  check_eq("TOT_CLR",  rd, 32'd0);
        check_eq("LED_CLR", {28'd0, cluster_led}, 32'h0);

        if (errors == 0)
            $display("KMEANS_IP_AXI_VIP_ALL_PASSED");
        else
            $display("KMEANS_IP_AXI_VIP_FAILED errors=%0d", errors);

        $finish;
    end
endmodule
