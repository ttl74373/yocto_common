library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Target-agnostic PL top level for the mpsoc_0_top image.
-- It instantiates the reusable my_module register block and exposes its
-- AXI4-Lite slave interface for the target-specific block diagram to connect.
entity mpsoc_0_top is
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

end entity mpsoc_0_top;

architecture rtl of mpsoc_0_top is
    component my_module is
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
    end component my_module;
begin
    my_module_inst : my_module
        port map (
            s_axi_aclk    => s_axi_aclk,
            s_axi_aresetn => s_axi_aresetn,
            s_axi_awaddr  => s_axi_awaddr,
            s_axi_awprot  => s_axi_awprot,
            s_axi_awvalid => s_axi_awvalid,
            s_axi_awready => s_axi_awready,
            s_axi_wdata   => s_axi_wdata,
            s_axi_wstrb   => s_axi_wstrb,
            s_axi_wvalid  => s_axi_wvalid,
            s_axi_wready  => s_axi_wready,
            s_axi_bresp   => s_axi_bresp,
            s_axi_bvalid  => s_axi_bvalid,
            s_axi_bready  => s_axi_bready,
            s_axi_araddr  => s_axi_araddr,
            s_axi_arprot  => s_axi_arprot,
            s_axi_arvalid => s_axi_arvalid,
            s_axi_arready => s_axi_arready,
            s_axi_rdata   => s_axi_rdata,
            s_axi_rresp   => s_axi_rresp,
            s_axi_rvalid  => s_axi_rvalid,
            s_axi_rready  => s_axi_rready
        );
end architecture rtl;
