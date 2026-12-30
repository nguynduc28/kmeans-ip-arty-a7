----------------------------------------------------------------------------------
-- Module Name: kmeans_core - Behavioral
-- Student: Nguyen Trung Duc (DT070111) - Group J Hardware ML Capstone
-- Description: 3-stage pipelined 2D K-Means int8 hardware accelerator
--              (4 centroids, squared Euclidean distance, lowest-index tie-break,
--               and per-cluster signed 32-bit sum_x/sum_y + count accumulators).
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity kmeans_core is
    port (
        clk          : in  std_logic;
        rst_n        : in  std_logic;
        clear_acc    : in  std_logic;
        acc_en       : in  std_logic;
        point_valid  : in  std_logic;
        px_in        : in  signed(7 downto 0);
        py_in        : in  signed(7 downto 0);
        cx0          : in  signed(7 downto 0);
        cy0          : in  signed(7 downto 0);
        cx1          : in  signed(7 downto 0);
        cy1          : in  signed(7 downto 0);
        cx2          : in  signed(7 downto 0);
        cy2          : in  signed(7 downto 0);
        cx3          : in  signed(7 downto 0);
        cy3          : in  signed(7 downto 0);
        busy         : out std_logic;
        result_valid : out std_logic;
        cluster_id   : out unsigned(1 downto 0);
        min_dist2    : out unsigned(17 downto 0);
        dist2_0      : out unsigned(17 downto 0);
        dist2_1      : out unsigned(17 downto 0);
        dist2_2      : out unsigned(17 downto 0);
        dist2_3      : out unsigned(17 downto 0);
        sum_x0       : out signed(31 downto 0);
        sum_y0       : out signed(31 downto 0);
        cnt0         : out unsigned(31 downto 0);
        sum_x1       : out signed(31 downto 0);
        sum_y1       : out signed(31 downto 0);
        cnt1         : out unsigned(31 downto 0);
        sum_x2       : out signed(31 downto 0);
        sum_y2       : out signed(31 downto 0);
        cnt2         : out unsigned(31 downto 0);
        sum_x3       : out signed(31 downto 0);
        sum_y3       : out signed(31 downto 0);
        cnt3         : out unsigned(31 downto 0);
        total_pts    : out unsigned(31 downto 0);
        cluster_led  : out std_logic_vector(3 downto 0)
    );
end kmeans_core;

architecture rtl of kmeans_core is
    type dist2_arr_t is array (0 to 3) of unsigned(17 downto 0);
    type coord_arr_t is array (0 to 3) of signed(7 downto 0);
    type acc32_arr_t is array (0 to 3) of signed(31 downto 0);
    type cnt32_arr_t is array (0 to 3) of unsigned(31 downto 0);

    signal cx_vec, cy_vec : coord_arr_t;

    -- Stage 1 pipeline registers
    signal valid_s1  : std_logic := '0';
    signal acc_en_s1 : std_logic := '0';
    signal px_s1     : signed(7 downto 0) := (others => '0');
    signal py_s1     : signed(7 downto 0) := (others => '0');
    signal dist2_s1  : dist2_arr_t := (others => (others => '0'));

    -- Stage 2 pipeline registers (argmin winner)
    signal valid_s2  : std_logic := '0';
    signal acc_en_s2 : std_logic := '0';
    signal px_s2     : signed(7 downto 0) := (others => '0');
    signal py_s2     : signed(7 downto 0) := (others => '0');
    signal win_id_s2 : unsigned(1 downto 0) := (others => '0');
    signal win_d_s2  : unsigned(17 downto 0) := (others => '0');
    signal dist2_s2  : dist2_arr_t := (others => (others => '0'));

    -- Stage 3 output & accumulator registers
    signal result_valid_r : std_logic := '0';
    signal cluster_id_r   : unsigned(1 downto 0) := (others => '0');
    signal min_dist2_r    : unsigned(17 downto 0) := (others => '0');
    signal dist2_r        : dist2_arr_t := (others => (others => '0'));
    signal cluster_led_r  : std_logic_vector(3 downto 0) := (others => '0');
    signal sum_x_r        : acc32_arr_t := (others => (others => '0'));
    signal sum_y_r        : acc32_arr_t := (others => (others => '0'));
    signal cnt_r          : cnt32_arr_t := (others => (others => '0'));
    signal total_pts_r    : unsigned(31 downto 0) := (others => '0');
begin
    cx_vec(0) <= cx0; cy_vec(0) <= cy0;
    cx_vec(1) <= cx1; cy_vec(1) <= cy1;
    cx_vec(2) <= cx2; cy_vec(2) <= cy2;
    cx_vec(3) <= cx3; cy_vec(3) <= cy3;

    busy         <= point_valid or valid_s1 or valid_s2;
    result_valid <= result_valid_r;
    cluster_id   <= cluster_id_r;
    min_dist2    <= min_dist2_r;
    dist2_0      <= dist2_r(0);
    dist2_1      <= dist2_r(1);
    dist2_2      <= dist2_r(2);
    dist2_3      <= dist2_r(3);
    sum_x0       <= sum_x_r(0); sum_y0 <= sum_y_r(0); cnt0 <= cnt_r(0);
    sum_x1       <= sum_x_r(1); sum_y1 <= sum_y_r(1); cnt1 <= cnt_r(1);
    sum_x2       <= sum_x_r(2); sum_y2 <= sum_y_r(2); cnt2 <= cnt_r(2);
    sum_x3       <= sum_x_r(3); sum_y3 <= sum_y_r(3); cnt3 <= cnt_r(3);
    total_pts    <= total_pts_r;
    cluster_led  <= cluster_led_r;

    process(clk)
        variable dx, dy       : signed(8 downto 0);
        variable dx_sq, dy_sq : unsigned(17 downto 0);
        variable b01_id       : unsigned(1 downto 0);
        variable b01_d        : unsigned(17 downto 0);
        variable b23_id       : unsigned(1 downto 0);
        variable b23_d        : unsigned(17 downto 0);
        variable win_id       : unsigned(1 downto 0);
        variable win_d        : unsigned(17 downto 0);
        variable win_idx      : integer range 0 to 3;
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                valid_s1       <= '0';
                acc_en_s1      <= '0';
                px_s1          <= (others => '0');
                py_s1          <= (others => '0');
                dist2_s1       <= (others => (others => '0'));
                valid_s2       <= '0';
                acc_en_s2      <= '0';
                px_s2          <= (others => '0');
                py_s2          <= (others => '0');
                win_id_s2      <= (others => '0');
                win_d_s2       <= (others => '0');
                dist2_s2       <= (others => (others => '0'));
                result_valid_r <= '0';
                cluster_id_r   <= (others => '0');
                min_dist2_r    <= (others => '0');
                dist2_r        <= (others => (others => '0'));
                cluster_led_r  <= (others => '0');
                sum_x_r        <= (others => (others => '0'));
                sum_y_r        <= (others => (others => '0'));
                cnt_r          <= (others => (others => '0'));
                total_pts_r    <= (others => '0');
            else
                -- Stage 1: Parallel 9-bit delta & 18-bit squared distance
                if clear_acc = '1' then
                    valid_s1 <= '0';
                elsif point_valid = '1' then
                    for k in 0 to 3 loop
                        dx    := resize(px_in, 9) - resize(cx_vec(k), 9);
                        dy    := resize(py_in, 9) - resize(cy_vec(k), 9);
                        dx_sq := unsigned(dx * dx);
                        dy_sq := unsigned(dy * dy);
                        dist2_s1(k) <= dx_sq + dy_sq;
                    end loop;
                    px_s1     <= px_in;
                    py_s1     <= py_in;
                    acc_en_s1 <= acc_en;
                    valid_s1  <= '1';
                else
                    valid_s1 <= '0';
                end if;

                -- Stage 2: Argmin comparison tree (<= lowest-index tie-break)
                if clear_acc = '1' then
                    valid_s2 <= '0';
                elsif valid_s1 = '1' then
                    if dist2_s1(0) <= dist2_s1(1) then
                        b01_id := "00";
                        b01_d  := dist2_s1(0);
                    else
                        b01_id := "01";
                        b01_d  := dist2_s1(1);
                    end if;

                    if dist2_s1(2) <= dist2_s1(3) then
                        b23_id := "10";
                        b23_d  := dist2_s1(2);
                    else
                        b23_id := "11";
                        b23_d  := dist2_s1(3);
                    end if;

                    if b01_d <= b23_d then
                        win_id := b01_id;
                        win_d  := b01_d;
                    else
                        win_id := b23_id;
                        win_d  := b23_d;
                    end if;

                    win_id_s2 <= win_id;
                    win_d_s2  <= win_d;
                    dist2_s2  <= dist2_s1;
                    px_s2     <= px_s1;
                    py_s2     <= py_s1;
                    acc_en_s2 <= acc_en_s1;
                    valid_s2  <= '1';
                else
                    valid_s2 <= '0';
                end if;

                -- Stage 3: Output registers, LED decode & per-cluster 32-bit accumulators
                if clear_acc = '1' then
                    result_valid_r <= '0';
                    cluster_led_r  <= (others => '0');
                    sum_x_r        <= (others => (others => '0'));
                    sum_y_r        <= (others => (others => '0'));
                    cnt_r          <= (others => (others => '0'));
                    total_pts_r    <= (others => '0');
                elsif valid_s2 = '1' then
                    cluster_id_r   <= win_id_s2;
                    min_dist2_r    <= win_d_s2;
                    dist2_r        <= dist2_s2;
                    result_valid_r <= '1';

                    case win_id_s2 is
                        when "00"   => cluster_led_r <= "0001";
                        when "01"   => cluster_led_r <= "0010";
                        when "10"   => cluster_led_r <= "0100";
                        when others => cluster_led_r <= "1000";
                    end case;

                    if acc_en_s2 = '1' then
                        win_idx := to_integer(win_id_s2);
                        sum_x_r(win_idx) <= sum_x_r(win_idx) + resize(px_s2, 32);
                        sum_y_r(win_idx) <= sum_y_r(win_idx) + resize(py_s2, 32);
                        cnt_r(win_idx)   <= cnt_r(win_idx) + 1;
                        total_pts_r      <= total_pts_r + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;
end rtl;
