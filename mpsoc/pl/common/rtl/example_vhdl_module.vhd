library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity example_vhdl_module is
    port (
        s_axi_aclk    : in  std_logic;
        s_axi_aresetn : in  std_logic;

        s_axi_awaddr  : in  std_logic_vector(11 downto 0);
        s_axi_awprot  : in  std_logic_vector(2 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic;

        s_axi_wdata   : in  std_logic_vector(31 downto 0);
        s_axi_wstrb   : in  std_logic_vector(3 downto 0);
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic;

        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;

        s_axi_araddr  : in  std_logic_vector(11 downto 0);
        s_axi_arprot  : in  std_logic_vector(2 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;

        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic
    );

    attribute X_INTERFACE_INFO      : string;
    attribute X_INTERFACE_PARAMETER : string;

    attribute X_INTERFACE_INFO of s_axi_aclk : signal is
        "xilinx.com:signal:clock_rtl:1.0 s_axi_aclk CLK";
    attribute X_INTERFACE_PARAMETER of s_axi_aclk : signal is
        "XIL_INTERFACENAME s_axi_aclk, ASSOCIATED_BUSIF s_axi, ASSOCIATED_RESET s_axi_aresetn, FREQ_HZ 99999000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN design_1_clk_wiz_0_0_clk_out1, INSERT_VIP 0";

    attribute X_INTERFACE_INFO of s_axi_aresetn : signal is
        "xilinx.com:signal:reset_rtl:1.0 s_axi_aresetn RST";
    attribute X_INTERFACE_PARAMETER of s_axi_aresetn : signal is
        "XIL_INTERFACENAME s_axi_aresetn, POLARITY ACTIVE_LOW, INSERT_VIP 0";

    attribute X_INTERFACE_INFO of s_axi_awaddr : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi AWADDR";
    attribute X_INTERFACE_PARAMETER of s_axi_awaddr : signal is
        "XIL_INTERFACENAME s_axi, ADDR_WIDTH 12, DATA_WIDTH 32, PROTOCOL AXI4LITE, READ_WRITE_MODE READ_WRITE, FREQ_HZ 99999000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN design_1_clk_wiz_0_0_clk_out1, HAS_BURST 0, HAS_LOCK 0, HAS_PROT 1, HAS_CACHE 0, HAS_QOS 0, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 0, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1, MAX_BURST_LENGTH 1, NUM_READ_THREADS 1, NUM_WRITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0";
    attribute X_INTERFACE_INFO of s_axi_awprot : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi AWPROT";
    attribute X_INTERFACE_INFO of s_axi_awvalid : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi AWVALID";
    attribute X_INTERFACE_INFO of s_axi_awready : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi AWREADY";

    attribute X_INTERFACE_INFO of s_axi_wdata : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi WDATA";
    attribute X_INTERFACE_INFO of s_axi_wstrb : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi WSTRB";
    attribute X_INTERFACE_INFO of s_axi_wvalid : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi WVALID";
    attribute X_INTERFACE_INFO of s_axi_wready : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi WREADY";

    attribute X_INTERFACE_INFO of s_axi_bresp : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi BRESP";
    attribute X_INTERFACE_INFO of s_axi_bvalid : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi BVALID";
    attribute X_INTERFACE_INFO of s_axi_bready : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi BREADY";

    attribute X_INTERFACE_INFO of s_axi_araddr : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi ARADDR";
    attribute X_INTERFACE_INFO of s_axi_arprot : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi ARPROT";
    attribute X_INTERFACE_INFO of s_axi_arvalid : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi ARVALID";
    attribute X_INTERFACE_INFO of s_axi_arready : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi ARREADY";

    attribute X_INTERFACE_INFO of s_axi_rdata : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi RDATA";
    attribute X_INTERFACE_INFO of s_axi_rresp : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi RRESP";
    attribute X_INTERFACE_INFO of s_axi_rvalid : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi RVALID";
    attribute X_INTERFACE_INFO of s_axi_rready : signal is
        "xilinx.com:interface:aximm_rtl:1.0 s_axi RREADY";

end entity example_vhdl_module;

architecture rtl of example_vhdl_module is

    -- Number of 32-bit registers. Address 0 is the read-only block
    -- identifier; addresses 1 .. 7 are scratch registers that read back what
    -- was written; address 8 is a free-running counter that can be loaded by
    -- writing a new value.
    constant NUM_REGS : integer := 9;
    constant REG_COUNTER_INDEX : integer := 8;

    constant REG_MAGIC : std_logic_vector(31 downto 0) := x"4D50534F";

    type reg_array_t is array (0 to NUM_REGS - 1) of std_logic_vector(31 downto 0);
    signal regs : reg_array_t := (others => (others => '0'));
    signal counter : unsigned(31 downto 0) := (others => '0');

    signal aw_done  : std_logic := '0';
    signal w_done   : std_logic := '0';
    signal awaddr_q : std_logic_vector(11 downto 0) := (others => '0');
    signal wdata_q  : std_logic_vector(31 downto 0) := (others => '0');
    signal wstrb_q  : std_logic_vector(3 downto 0) := (others => '0');
    signal bvalid_q : std_logic := '0';
    signal rvalid_q : std_logic := '0';
    signal rdata_q  : std_logic_vector(31 downto 0) := (others => '0');

begin

    s_axi_awready <= s_axi_aresetn and (not aw_done) and (not bvalid_q);
    s_axi_wready  <= s_axi_aresetn and (not w_done)  and (not bvalid_q);
    s_axi_bvalid  <= bvalid_q;
    s_axi_bresp   <= "00";

    s_axi_arready <= s_axi_aresetn and (not rvalid_q);
    s_axi_rvalid  <= rvalid_q;
    s_axi_rdata   <= rdata_q;
    s_axi_rresp   <= "00";

    p_axi_lite : process (s_axi_aclk)
        variable aw_index_v : integer;
        variable ar_index_v : integer;
    begin
        if rising_edge(s_axi_aclk) then
            if s_axi_aresetn = '0' then
                aw_done  <= '0';
                w_done   <= '0';
                awaddr_q <= (others => '0');
                wdata_q  <= (others => '0');
                wstrb_q  <= (others => '0');
                bvalid_q <= '0';
                rvalid_q <= '0';
                rdata_q  <= (others => '0');
                counter  <= (others => '0');
                for i in 0 to NUM_REGS - 1 loop
                    if i = 0 then
                        regs(i) <= REG_MAGIC;
                    else
                        regs(i) <= (others => '0');
                    end if;
                end loop;
            else
                counter <= counter + 1;
                if s_axi_awvalid = '1' and aw_done = '0' and bvalid_q = '0' then
                    awaddr_q <= s_axi_awaddr;
                    aw_done  <= '1';
                end if;
                if s_axi_wvalid = '1' and w_done = '0' and bvalid_q = '0' then
                    wdata_q <= s_axi_wdata;
                    wstrb_q <= s_axi_wstrb;
                    w_done  <= '1';
                end if;

                if aw_done = '1' and w_done = '1' and bvalid_q = '0' then
                    aw_index_v := to_integer(unsigned(awaddr_q(11 downto 2)));
                    if aw_index_v > 0 and aw_index_v < NUM_REGS then
                        if aw_index_v = REG_COUNTER_INDEX then
                            if wstrb_q(0) = '1' then
                                counter(7 downto 0) <= unsigned(wdata_q(7 downto 0));
                            end if;
                            if wstrb_q(1) = '1' then
                                counter(15 downto 8) <= unsigned(wdata_q(15 downto 8));
                            end if;
                            if wstrb_q(2) = '1' then
                                counter(23 downto 16) <= unsigned(wdata_q(23 downto 16));
                            end if;
                            if wstrb_q(3) = '1' then
                                counter(31 downto 24) <= unsigned(wdata_q(31 downto 24));
                            end if;
                        else
                            if wstrb_q(0) = '1' then
                                regs(aw_index_v)(7 downto 0) <= wdata_q(7 downto 0);
                            end if;
                            if wstrb_q(1) = '1' then
                                regs(aw_index_v)(15 downto 8) <= wdata_q(15 downto 8);
                            end if;
                            if wstrb_q(2) = '1' then
                                regs(aw_index_v)(23 downto 16) <= wdata_q(23 downto 16);
                            end if;
                            if wstrb_q(3) = '1' then
                                regs(aw_index_v)(31 downto 24) <= wdata_q(31 downto 24);
                            end if;
                        end if;
                    end if;
                    aw_done  <= '0';
                    w_done   <= '0';
                    bvalid_q <= '1';
                elsif bvalid_q = '1' and s_axi_bready = '1' then
                    bvalid_q <= '0';
                end if;

                if s_axi_arvalid = '1' and rvalid_q = '0' then
                    ar_index_v := to_integer(unsigned(s_axi_araddr(11 downto 2)));
                    if ar_index_v = REG_COUNTER_INDEX then
                        rdata_q <= std_logic_vector(counter);
                    elsif ar_index_v < NUM_REGS then
                        rdata_q <= regs(ar_index_v);
                    else
                        rdata_q <= x"DEADBEEF";
                    end if;
                    rvalid_q <= '1';
                elsif rvalid_q = '1' and s_axi_rready = '1' then
                    rvalid_q <= '0';
                end if;
            end if;
        end if;
    end process;

end architecture rtl;
