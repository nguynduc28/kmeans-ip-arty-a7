library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity kmeans_ip_v1_0_S00_AXI is
	generic (
		-- Users to add parameters here

		-- User parameters ends
		-- Do not modify the parameters beyond this line

		-- Width of S_AXI data bus
		C_S_AXI_DATA_WIDTH	: integer	:= 32;
		-- Width of S_AXI address bus
		C_S_AXI_ADDR_WIDTH	: integer	:= 7
	);
	port (
		-- Users to add ports here
		cluster_led	: out std_logic_vector(3 downto 0);
		-- User ports ends
		-- Do not modify the ports beyond this line

		-- Global Clock Signal
		S_AXI_ACLK	: in std_logic;
		-- Global Reset Signal. This Signal is Active LOW
		S_AXI_ARESETN	: in std_logic;
		-- Write address (issued by master, acceped by Slave)
		S_AXI_AWADDR	: in std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		-- Write channel Protection type. This signal indicates the
		-- privilege and security level of the transaction, and whether
		-- the transaction is a data access or an instruction access.
		S_AXI_AWPROT	: in std_logic_vector(2 downto 0);
		-- Write address valid. This signal indicates that the master signaling
		-- valid write address and control information.
		S_AXI_AWVALID	: in std_logic;
		-- Write address ready. This signal indicates that the slave is ready
		-- to accept an address and associated control signals.
		S_AXI_AWREADY	: out std_logic;
		-- Write data (issued by master, acceped by Slave)
		S_AXI_WDATA	: in std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		-- Write strobes. This signal indicates which byte lanes hold
		-- valid data. There is one write strobe bit for each eight
		-- bits of the write data bus.
		S_AXI_WSTRB	: in std_logic_vector((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
		-- Write valid. This signal indicates that valid write
		-- data and strobes are available.
		S_AXI_WVALID	: in std_logic;
		-- Write ready. This signal indicates that the slave
		-- can accept the write data.
		S_AXI_WREADY	: out std_logic;
		-- Write response. This signal indicates the status
		-- of the write transaction.
		S_AXI_BRESP	: out std_logic_vector(1 downto 0);
		-- Write response valid. This signal indicates that the channel
		-- is signaling a valid write response.
		S_AXI_BVALID	: out std_logic;
		-- Response ready. This signal indicates that the master
		-- can accept a write response.
		S_AXI_BREADY	: in std_logic;
		-- Read address (issued by master, acceped by Slave)
		S_AXI_ARADDR	: in std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		-- Protection type. This signal indicates the privilege
		-- and security level of the transaction, and whether
		-- the transaction is a data access or an instruction access.
		S_AXI_ARPROT	: in std_logic_vector(2 downto 0);
		-- Read address valid. This signal indicates that the channel
		-- is signaling valid read address and control information.
		S_AXI_ARVALID	: in std_logic;
		-- Read address ready. This signal indicates that the slave is
		-- ready to accept an address and associated control signals.
		S_AXI_ARREADY	: out std_logic;
		-- Read data (issued by slave)
		S_AXI_RDATA	: out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		-- Read response. This signal indicates the status of the
		-- read transfer.
		S_AXI_RRESP	: out std_logic_vector(1 downto 0);
		-- Read valid. This signal indicates that the channel is
		-- signaling the required read data.
		S_AXI_RVALID	: out std_logic;
		-- Read ready. This signal indicates that the master can
		-- accept the read data and response information.
		S_AXI_RREADY	: in std_logic
	);
end kmeans_ip_v1_0_S00_AXI;

architecture arch_imp of kmeans_ip_v1_0_S00_AXI is

	-- AXI4LITE signals
	signal axi_awaddr	: std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
	signal axi_awready	: std_logic;
	signal axi_wready	: std_logic;
	signal axi_bresp	: std_logic_vector(1 downto 0);
	signal axi_bvalid	: std_logic;
	signal axi_araddr	: std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
	signal axi_arready	: std_logic;
	signal axi_rdata	: std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal axi_rresp	: std_logic_vector(1 downto 0);
	signal axi_rvalid	: std_logic;

	-- local parameter for addressing 32 bit / 64 bit C_S_AXI_DATA_WIDTH
	-- ADDR_LSB = 2 for 32 bits (n downto 2)
	-- OPT_MEM_ADDR_BITS = 4 => 5-bit word decode (6 downto 2) => 32 registers (0x00..0x7C)
	constant ADDR_LSB          : integer := (C_S_AXI_DATA_WIDTH/32) + 1;
	constant OPT_MEM_ADDR_BITS : integer := 4;

	-- Slave Registers (0x00..0x0C = CENTROID0..3, 0x14 = POINT_IN)
	signal slv_reg0     : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal slv_reg1     : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal slv_reg2     : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal slv_reg3     : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal slv_reg_pt   : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal slv_reg_rden : std_logic;
	signal slv_reg_wren : std_logic;
	signal reg_data_out : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
	signal byte_index   : integer;
	signal aw_en        : std_logic;

	-- K-Means hardware core control & status signals
	signal acc_en_r          : std_logic := '1';
	signal clear_acc_pulse   : std_logic := '0';
	signal point_valid_pulse : std_logic := '0';
	signal px_reg            : signed(7 downto 0) := (others => '0');
	signal py_reg            : signed(7 downto 0) := (others => '0');
	signal core_busy         : std_logic;
	signal core_result_valid : std_logic;
	signal core_cluster_id   : unsigned(1 downto 0);
	signal core_min_dist2    : unsigned(17 downto 0);
	signal core_dist2_0      : unsigned(17 downto 0);
	signal core_dist2_1      : unsigned(17 downto 0);
	signal core_dist2_2      : unsigned(17 downto 0);
	signal core_dist2_3      : unsigned(17 downto 0);
	signal core_sum_x0       : signed(31 downto 0);
	signal core_sum_y0       : signed(31 downto 0);
	signal core_cnt0         : unsigned(31 downto 0);
	signal core_sum_x1       : signed(31 downto 0);
	signal core_sum_y1       : signed(31 downto 0);
	signal core_cnt1         : unsigned(31 downto 0);
	signal core_sum_x2       : signed(31 downto 0);
	signal core_sum_y2       : signed(31 downto 0);
	signal core_cnt2         : unsigned(31 downto 0);
	signal core_sum_x3       : signed(31 downto 0);
	signal core_sum_y3       : signed(31 downto 0);
	signal core_cnt3         : unsigned(31 downto 0);
	signal core_total_pts    : unsigned(31 downto 0);

begin
	-- I/O Connections assignments
	S_AXI_AWREADY	<= axi_awready;
	S_AXI_WREADY	<= axi_wready;
	S_AXI_BRESP	<= axi_bresp;
	S_AXI_BVALID	<= axi_bvalid;
	S_AXI_ARREADY	<= axi_arready;
	S_AXI_RDATA	<= axi_rdata;
	S_AXI_RRESP	<= axi_rresp;
	S_AXI_RVALID	<= axi_rvalid;

	-- Implement axi_awready generation
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_awready <= '0';
	      aw_en <= '1';
	    else
	      if (axi_awready = '0' and S_AXI_AWVALID = '1' and S_AXI_WVALID = '1' and aw_en = '1') then
	        axi_awready <= '1';
	        aw_en <= '0';
	      elsif (S_AXI_BREADY = '1' and axi_bvalid = '1') then
	        aw_en <= '1';
	        axi_awready <= '0';
	      else
	        axi_awready <= '0';
	      end if;
	    end if;
	  end if;
	end process;

	-- Implement axi_awaddr latching
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_awaddr <= (others => '0');
	    else
	      if (axi_awready = '0' and S_AXI_AWVALID = '1' and S_AXI_WVALID = '1' and aw_en = '1') then
	        axi_awaddr <= S_AXI_AWADDR;
	      end if;
	    end if;
	  end if;
	end process;

	-- Implement axi_wready generation
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_wready <= '0';
	    else
	      if (axi_wready = '0' and S_AXI_WVALID = '1' and S_AXI_AWVALID = '1' and aw_en = '1') then
	        axi_wready <= '1';
	      else
	        axi_wready <= '0';
	      end if;
	    end if;
	  end if;
	end process;

	-- Memory mapped register select and write logic generation
	slv_reg_wren <= axi_wready and S_AXI_WVALID and axi_awready and S_AXI_AWVALID;

	process (S_AXI_ACLK)
	variable loc_addr : std_logic_vector(OPT_MEM_ADDR_BITS downto 0);
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      slv_reg0          <= (others => '0');
	      slv_reg1          <= (others => '0');
	      slv_reg2          <= (others => '0');
	      slv_reg3          <= (others => '0');
	      slv_reg_pt        <= (others => '0');
	      acc_en_r          <= '1';
	      clear_acc_pulse   <= '0';
	      point_valid_pulse <= '0';
	      px_reg            <= (others => '0');
	      py_reg            <= (others => '0');
	    else
	      clear_acc_pulse   <= '0';
	      point_valid_pulse <= '0';
	      loc_addr := axi_awaddr(ADDR_LSB + OPT_MEM_ADDR_BITS downto ADDR_LSB);
	      if (slv_reg_wren = '1') then
	        case loc_addr is
	          when b"00000" => -- 0x00 CENTROID0
	            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8-1) loop
	              if ( S_AXI_WSTRB(byte_index) = '1' ) then
	                slv_reg0(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
	              end if;
	            end loop;
	          when b"00001" => -- 0x04 CENTROID1
	            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8-1) loop
	              if ( S_AXI_WSTRB(byte_index) = '1' ) then
	                slv_reg1(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
	              end if;
	            end loop;
	          when b"00010" => -- 0x08 CENTROID2
	            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8-1) loop
	              if ( S_AXI_WSTRB(byte_index) = '1' ) then
	                slv_reg2(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
	              end if;
	            end loop;
	          when b"00011" => -- 0x0C CENTROID3
	            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8-1) loop
	              if ( S_AXI_WSTRB(byte_index) = '1' ) then
	                slv_reg3(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
	              end if;
	            end loop;
	          when b"00100" => -- 0x10 CTRL (bit 0 = acc_en R/W, bit 1 = clear_acc W1P)
	            if ( S_AXI_WSTRB(0) = '1' ) then
	              acc_en_r <= S_AXI_WDATA(0);
	              if ( S_AXI_WDATA(1) = '1' ) then
	                clear_acc_pulse <= '1';
	              end if;
	            end if;
	          when b"00101" => -- 0x14 POINT_IN (any write triggers 1-cycle point_valid)
	            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8-1) loop
	              if ( S_AXI_WSTRB(byte_index) = '1' ) then
	                slv_reg_pt(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
	              end if;
	            end loop;
	            if ( S_AXI_WSTRB(0) = '1' ) then
	              px_reg <= signed(S_AXI_WDATA(7 downto 0));
	            else
	              px_reg <= signed(slv_reg_pt(7 downto 0));
	            end if;
	            if ( S_AXI_WSTRB(1) = '1' ) then
	              py_reg <= signed(S_AXI_WDATA(15 downto 8));
	            else
	              py_reg <= signed(slv_reg_pt(15 downto 8));
	            end if;
	            point_valid_pulse <= '1';
	          when others =>
	            null;
	        end case;
	      end if;
	    end if;
	  end if;
	end process;

	-- Implement write response logic generation
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_bvalid  <= '0';
	      axi_bresp   <= "00";
	    else
	      if (axi_awready = '1' and S_AXI_AWVALID = '1' and axi_wready = '1' and S_AXI_WVALID = '1' and axi_bvalid = '0') then
	        axi_bvalid <= '1';
	        axi_bresp  <= "00";
	      elsif (S_AXI_BREADY = '1' and axi_bvalid = '1') then
	        axi_bvalid <= '0';
	      end if;
	    end if;
	  end if;
	end process;

	-- Implement axi_arready generation
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_arready <= '0';
	      axi_araddr  <= (others => '1');
	    else
	      if (axi_arready = '0' and S_AXI_ARVALID = '1') then
	        axi_arready <= '1';
	        axi_araddr  <= S_AXI_ARADDR;
	      else
	        axi_arready <= '0';
	      end if;
	    end if;
	  end if;
	end process;

	-- Implement axi_rvalid generation
	process (S_AXI_ACLK)
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if S_AXI_ARESETN = '0' then
	      axi_rvalid <= '0';
	      axi_rresp  <= "00";
	    else
	      if (axi_arready = '1' and S_AXI_ARVALID = '1' and axi_rvalid = '0') then
	        axi_rvalid <= '1';
	        axi_rresp  <= "00";
	      elsif (axi_rvalid = '1' and S_AXI_RREADY = '1') then
	        axi_rvalid <= '0';
	      end if;
	    end if;
	  end if;
	end process;

	-- Memory mapped register select and read logic generation
	slv_reg_rden <= axi_arready and S_AXI_ARVALID and (not axi_rvalid);

	process (slv_reg0, slv_reg1, slv_reg2, slv_reg3, slv_reg_pt, acc_en_r,
	         core_busy, core_result_valid, core_cluster_id, core_min_dist2,
	         core_dist2_0, core_dist2_1, core_dist2_2, core_dist2_3,
	         core_sum_x0, core_sum_y0, core_cnt0,
	         core_sum_x1, core_sum_y1, core_cnt1,
	         core_sum_x2, core_sum_y2, core_cnt2,
	         core_sum_x3, core_sum_y3, core_cnt3,
	         core_total_pts, axi_araddr, S_AXI_ARESETN, slv_reg_rden)
	variable loc_addr : std_logic_vector(OPT_MEM_ADDR_BITS downto 0);
	begin
	    loc_addr := axi_araddr(ADDR_LSB + OPT_MEM_ADDR_BITS downto ADDR_LSB);
	    case loc_addr is
	      when b"00000" => reg_data_out <= slv_reg0;
	      when b"00001" => reg_data_out <= slv_reg1;
	      when b"00010" => reg_data_out <= slv_reg2;
	      when b"00011" => reg_data_out <= slv_reg3;
	      when b"00100" => reg_data_out <= (31 downto 1 => '0') & acc_en_r;
	      when b"00101" => reg_data_out <= slv_reg_pt;
	      when b"00110" => reg_data_out <= (31 downto 4 => '0') & core_busy & core_result_valid & std_logic_vector(core_cluster_id);
	      when b"00111" => reg_data_out <= std_logic_vector(resize(core_min_dist2, 32));
	      when b"01000" => reg_data_out <= std_logic_vector(core_sum_x0);
	      when b"01001" => reg_data_out <= std_logic_vector(core_sum_y0);
	      when b"01010" => reg_data_out <= std_logic_vector(core_cnt0);
	      when b"01011" => reg_data_out <= std_logic_vector(core_sum_x1);
	      when b"01100" => reg_data_out <= std_logic_vector(core_sum_y1);
	      when b"01101" => reg_data_out <= std_logic_vector(core_cnt1);
	      when b"01110" => reg_data_out <= std_logic_vector(core_sum_x2);
	      when b"01111" => reg_data_out <= std_logic_vector(core_sum_y2);
	      when b"10000" => reg_data_out <= std_logic_vector(core_cnt2);
	      when b"10001" => reg_data_out <= std_logic_vector(core_sum_x3);
	      when b"10010" => reg_data_out <= std_logic_vector(core_sum_y3);
	      when b"10011" => reg_data_out <= std_logic_vector(core_cnt3);
	      when b"10100" => reg_data_out <= std_logic_vector(core_total_pts);
	      when b"10101" => reg_data_out <= std_logic_vector(resize(core_dist2_0, 32));
	      when b"10110" => reg_data_out <= std_logic_vector(resize(core_dist2_1, 32));
	      when b"10111" => reg_data_out <= std_logic_vector(resize(core_dist2_2, 32));
	      when b"11000" => reg_data_out <= std_logic_vector(resize(core_dist2_3, 32));
	      when others   => reg_data_out <= (others => '0');
	    end case;
	end process;

	-- Output register or memory read data
	process (S_AXI_ACLK) is
	begin
	  if rising_edge(S_AXI_ACLK) then
	    if (S_AXI_ARESETN = '0') then
	      axi_rdata <= (others => '0');
	    else
	      if (slv_reg_rden = '1') then
	        axi_rdata <= reg_data_out;
	      end if;
	    end if;
	  end if;
	end process;

	-- Add user logic here
	kmeans_core_inst : entity work.kmeans_core
		port map (
			clk          => S_AXI_ACLK,
			rst_n        => S_AXI_ARESETN,
			clear_acc    => clear_acc_pulse,
			acc_en       => acc_en_r,
			point_valid  => point_valid_pulse,
			px_in        => px_reg,
			py_in        => py_reg,
			cx0          => signed(slv_reg0(7 downto 0)),
			cy0          => signed(slv_reg0(15 downto 8)),
			cx1          => signed(slv_reg1(7 downto 0)),
			cy1          => signed(slv_reg1(15 downto 8)),
			cx2          => signed(slv_reg2(7 downto 0)),
			cy2          => signed(slv_reg2(15 downto 8)),
			cx3          => signed(slv_reg3(7 downto 0)),
			cy3          => signed(slv_reg3(15 downto 8)),
			busy         => core_busy,
			result_valid => core_result_valid,
			cluster_id   => core_cluster_id,
			min_dist2    => core_min_dist2,
			dist2_0      => core_dist2_0,
			dist2_1      => core_dist2_1,
			dist2_2      => core_dist2_2,
			dist2_3      => core_dist2_3,
			sum_x0       => core_sum_x0,
			sum_y0       => core_sum_y0,
			cnt0         => core_cnt0,
			sum_x1       => core_sum_x1,
			sum_y1       => core_sum_y1,
			cnt1         => core_cnt1,
			sum_x2       => core_sum_x2,
			sum_y2       => core_sum_y2,
			cnt2         => core_cnt2,
			sum_x3       => core_sum_x3,
			sum_y3       => core_sum_y3,
			cnt3         => core_cnt3,
			total_pts    => core_total_pts,
			cluster_led  => cluster_led
		);
	-- User logic ends

end arch_imp;
