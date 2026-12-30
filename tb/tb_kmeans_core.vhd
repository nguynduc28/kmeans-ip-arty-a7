----------------------------------------------------------------------------------
-- Self-Checking Testbench for kmeans_core (VHDL-2008)
-- Tests reset, acc_en=0 inference, extreme int8 corner dist2=130050,
-- tie-break rules (0<1<2<3), 1-point/clock streaming acc_en=1, and clear_acc.
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_kmeans_core is
end tb_kmeans_core;

architecture sim of tb_kmeans_core is
    constant CLK_PERIOD : time := 10 ns; -- 100 MHz

    signal clk          : std_logic := '0';
    signal rst_n        : std_logic := '0';
    signal clear_acc    : std_logic := '0';
    signal acc_en       : std_logic := '0';
    signal point_valid  : std_logic := '0';
    signal px_in        : signed(7 downto 0) := (others => '0');
    signal py_in        : signed(7 downto 0) := (others => '0');
    signal cx0, cy0     : signed(7 downto 0) := (others => '0');
    signal cx1, cy1     : signed(7 downto 0) := (others => '0');
    signal cx2, cy2     : signed(7 downto 0) := (others => '0');
    signal cx3, cy3     : signed(7 downto 0) := (others => '0');
    signal busy         : std_logic;
    signal result_valid : std_logic;
    signal cluster_id   : unsigned(1 downto 0);
    signal min_dist2    : unsigned(17 downto 0);
    signal dist2_0      : unsigned(17 downto 0);
    signal dist2_1      : unsigned(17 downto 0);
    signal dist2_2      : unsigned(17 downto 0);
    signal dist2_3      : unsigned(17 downto 0);
    signal sum_x0, sum_y0, sum_x1, sum_y1 : signed(31 downto 0);
    signal sum_x2, sum_y2, sum_x3, sum_y3 : signed(31 downto 0);
    signal cnt0, cnt1, cnt2, cnt3, total_pts : unsigned(31 downto 0);
    signal cluster_led  : std_logic_vector(3 downto 0);
    signal sim_done     : boolean := false;
begin
    clk <= not clk after CLK_PERIOD / 2 when not sim_done else '0';

    DUT: entity work.kmeans_core
        port map (
            clk          => clk,
            rst_n        => rst_n,
            clear_acc    => clear_acc,
            acc_en       => acc_en,
            point_valid  => point_valid,
            px_in        => px_in,
            py_in        => py_in,
            cx0 => cx0, cy0 => cy0,
            cx1 => cx1, cy1 => cy1,
            cx2 => cx2, cy2 => cy2,
            cx3 => cx3, cy3 => cy3,
            busy         => busy,
            result_valid => result_valid,
            cluster_id   => cluster_id,
            min_dist2    => min_dist2,
            dist2_0 => dist2_0, dist2_1 => dist2_1,
            dist2_2 => dist2_2, dist2_3 => dist2_3,
            sum_x0 => sum_x0, sum_y0 => sum_y0, cnt0 => cnt0,
            sum_x1 => sum_x1, sum_y1 => sum_y1, cnt1 => cnt1,
            sum_x2 => sum_x2, sum_y2 => sum_y2, cnt2 => cnt2,
            sum_x3 => sum_x3, sum_y3 => sum_y3, cnt3 => cnt3,
            total_pts    => total_pts,
            cluster_led  => cluster_led
        );

    stim_proc: process
        procedure send_one(
            x_val, y_val : integer;
            enable_acc   : std_logic;
            exp_id       : integer;
            exp_d2       : integer;
            exp_led      : std_logic_vector(3 downto 0)
        ) is
        begin
            px_in       <= to_signed(x_val, 8);
            py_in       <= to_signed(y_val, 8);
            acc_en      <= enable_acc;
            point_valid <= '1';
            wait until rising_edge(clk);
            point_valid <= '0';
            -- Stage 1 completes on edge 1, Stage 2 on edge 2, Stage 3 latches on edge 3
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait for 1 ns;
            assert result_valid = '1'
                report "FAIL: result_valid should be '1'" severity failure;
            assert busy = '0'
                report "FAIL: busy should be '0' after 3 clocks" severity failure;
            assert to_integer(cluster_id) = exp_id
                report "FAIL: expected cluster_id=" & integer'image(exp_id) &
                       " got=" & integer'image(to_integer(cluster_id)) severity failure;
            assert to_integer(min_dist2) = exp_d2
                report "FAIL: expected min_dist2=" & integer'image(exp_d2) &
                       " got=" & integer'image(to_integer(min_dist2)) severity failure;
            assert cluster_led = exp_led
                report "FAIL: cluster_led mismatch" severity failure;
        end procedure;

        type pt_arr_t is array (0 to 7) of integer;
        constant bx : pt_arr_t := (-68, -80,  64,  70, -64, -50,  65,  80);
        constant by : pt_arr_t := (-60, -70, -62, -50,  61,  70,  63,  50);
    begin
        -- 1. Reset verification
        rst_n <= '0';
        wait for 40 ns;
        wait until rising_edge(clk);
        wait for 1 ns;
        assert result_valid = '0' and cluster_led = "0000" and to_integer(total_pts) = 0
            report "FAIL: reset check" severity failure;
        report "PASS: Reset state verified";

        -- Release reset and load trained int8 centroids: (-68,-60), (64,-62), (-64,61), (65,63)
        rst_n <= '1';
        cx0 <= to_signed(-68, 8); cy0 <= to_signed(-60, 8);
        cx1 <= to_signed( 64, 8); cy1 <= to_signed(-62, 8);
        cx2 <= to_signed(-64, 8); cy2 <= to_signed( 61, 8);
        cx3 <= to_signed( 65, 8); cy3 <= to_signed( 63, 8);
        wait until rising_edge(clk);

        -- 2. Inference across all 4 clusters with acc_en='0'
        send_one(-70, -60, '0', 0,  4, "0001");
        send_one( 66, -60, '0', 1,  8, "0010");
        send_one(-64,  65, '0', 2, 16, "0100");
        send_one( 60,  60, '0', 3, 34, "1000");
        assert to_integer(total_pts) = 0
            report "FAIL: total_pts must stay 0 when acc_en='0'" severity failure;
        report "PASS: All 4 clusters inference with acc_en='0' verified";

        -- 3. Equidistant tie-break on C0 vs C1 using (-2, -61) => d0=d1=4357 => C0 wins
        send_one(-2, -61, '0', 0, 4357, "0001");
        assert to_integer(dist2_0) = 4357 and to_integer(dist2_1) = 4357
            report "FAIL: tie dist2 mismatch" severity failure;
        report "PASS: Equidistant tie C0==C1 => C0 wins (4357)";

        -- 4. Tie-break on C2 vs C3 => C2 wins
        cx0 <= to_signed(100, 8); cy0 <= to_signed(100, 8);
        cx1 <= to_signed(100, 8); cy1 <= to_signed(-100, 8);
        cx2 <= to_signed(-10, 8); cy2 <= to_signed(0, 8);
        cx3 <= to_signed( 10, 8); cy3 <= to_signed(0, 8);
        wait until rising_edge(clk);
        send_one(0, 0, '0', 2, 100, "0100");
        report "PASS: Equidistant tie C2==C3 => C2 wins (100)";

        -- 5. Extreme corner (-128,-128) vs centroid (127,127) => max 18-bit dist2 = 130050
        cx0 <= to_signed(127, 8); cy0 <= to_signed(127, 8);
        cx1 <= to_signed(127, 8); cy1 <= to_signed(126, 8);
        cx2 <= to_signed(126, 8); cy2 <= to_signed(127, 8);
        cx3 <= to_signed(126, 8); cy3 <= to_signed(126, 8);
        wait until rising_edge(clk);
        send_one(-128, -128, '0', 3, 129032, "1000");
        assert to_integer(dist2_0) = 130050
            report "FAIL: max corner dist2 expected 130050 got " & integer'image(to_integer(dist2_0))
            severity failure;
        report "PASS: Extreme int8 corner (-128,-128) vs (127,127) => dist2_0=130050 (no overflow)";

        -- 6. Restore trained centroids and stream 8 points back-to-back with acc_en='1'
        cx0 <= to_signed(-68, 8); cy0 <= to_signed(-60, 8);
        cx1 <= to_signed( 64, 8); cy1 <= to_signed(-62, 8);
        cx2 <= to_signed(-64, 8); cy2 <= to_signed( 61, 8);
        cx3 <= to_signed( 65, 8); cy3 <= to_signed( 63, 8);
        wait until rising_edge(clk);

        acc_en <= '1';
        for i in 0 to 7 loop
            px_in       <= to_signed(bx(i), 8);
            py_in       <= to_signed(by(i), 8);
            point_valid <= '1';
            wait until rising_edge(clk);
        end loop;
        point_valid <= '0';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;

        assert busy = '0'
            report "FAIL: busy should be '0' after streaming batch" severity failure;
        assert to_integer(total_pts) = 8 severity failure;
        assert to_integer(cnt0) = 2 and to_integer(sum_x0) = -148 and to_integer(sum_y0) = -130 severity failure;
        assert to_integer(cnt1) = 2 and to_integer(sum_x1) =  134 and to_integer(sum_y1) = -112 severity failure;
        assert to_integer(cnt2) = 2 and to_integer(sum_x2) = -114 and to_integer(sum_y2) =  131 severity failure;
        assert to_integer(cnt3) = 2 and to_integer(sum_x3) =  145 and to_integer(sum_y3) =  113 severity failure;
        report "PASS: Streaming batch (8 points, 1 pt/clk) accumulators verified";

        -- 7. clear_acc verification
        clear_acc <= '1';
        wait until rising_edge(clk);
        clear_acc <= '0';
        wait for 1 ns;
        assert result_valid = '0' and cluster_led = "0000" and to_integer(total_pts) = 0 and
               to_integer(cnt0) = 0 and to_integer(sum_x0) = 0 and to_integer(sum_y3) = 0
            report "FAIL: clear_acc did not zero accumulators" severity failure;
        report "PASS: clear_acc cleared all accumulators cleanly";

        report "KMEANS_CORE_TB_ALL_PASSED";
        sim_done <= true;
        wait for 20 ns;
        std.env.stop;
    end process;
end sim;
